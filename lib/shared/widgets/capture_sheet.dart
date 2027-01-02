import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/intent_router.dart';
import '../../core/voice/stt_preferences.dart';
import '../../features/daily_journal/domain/journal_models.dart';
import '../../features/decision_engine/data/decision_service.dart';
import '../../features/decision_engine/domain/decision_models.dart';
import '../../features/decision_engine/presentation/decision_flow_screen.dart';
import '../theme/app_theme.dart';
import 'app_components.dart';
import 'capture_controller.dart';

Future<void> showCaptureSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => const CaptureSheet(),
    );

/// Universal voice-first capture sheet. Accepts any kind of speech or text and
/// detects Journal, Khata, Reminder, or Decision intent dynamically.
class CaptureSheet extends ConsumerStatefulWidget {
  const CaptureSheet({super.key});

  @override
  ConsumerState<CaptureSheet> createState() => _CaptureSheetState();
}

class _CaptureSheetState extends ConsumerState<CaptureSheet> {
  final _input = TextEditingController();
  final _contact = TextEditingController();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  final _reminderTitle = TextEditingController();
  bool _showTyping = false;

  @override
  void dispose() {
    _input.dispose();
    _contact.dispose();
    _amount.dispose();
    _note.dispose();
    _reminderTitle.dispose();
    super.dispose();
  }

  void _sync(TextEditingController controller, String value) {
    if (controller.text == value) return;
    controller.value = TextEditingValue(
      text: value,
      selection: TextSelection.collapsed(offset: value.length),
    );
  }

  Future<void> _save() async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final saved = await ref.read(captureControllerProvider.notifier).save();
    if (!saved || !mounted) return;
    final info = ref.read(captureControllerProvider).infoMessage;
    Navigator.of(context).pop();
    if (info != null && info.isNotEmpty) {
      messenger?.showSnackBar(SnackBar(content: Text(info)));
    }
  }

  Future<void> _pickDate(CaptureState state) async {
    final now = DateTime.now();
    final initial = state.reminderDueAt ?? now.add(const Duration(hours: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime(initial.year, initial.month, initial.day),
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 5),
    );
    if (date == null || !mounted) return;
    final due = state.reminderDueAt ?? initial;
    ref
        .read(captureControllerProvider.notifier)
        .updateReminderDueAt(
          DateTime(date.year, date.month, date.day, due.hour, due.minute),
        );
  }

  Future<void> _pickTime(CaptureState state) async {
    final now = DateTime.now();
    final initial = state.reminderDueAt ?? now.add(const Duration(hours: 1));
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    var due = DateTime(
      initial.year,
      initial.month,
      initial.day,
      time.hour,
      time.minute,
    );
    if (state.reminderDueAt == null && !due.isAfter(now)) {
      due = due.add(const Duration(days: 1));
    }
    ref.read(captureControllerProvider.notifier).updateReminderDueAt(due);
  }

  void _openInFaisla(CaptureState state) {
    final text = state.inputText.trim();
    if (text.isEmpty) return;
    final parsed = ref.read(decisionParserProvider).parseOffline(text);
    final weights = DecisionDraft.defaultWeights();
    for (final criterion in parsed.criteria) {
      weights.putIfAbsent(criterion, () => 5.0);
    }
    final draft = DecisionDraft(
      title: parsed.title,
      dilemmaText: text,
      options: parsed.options,
      weights: weights,
    );
    final navigator = Navigator.of(context, rootNavigator: true);
    Navigator.of(context).pop();
    navigator.push(
      MaterialPageRoute<void>(
        builder: (_) => DecisionFlowScreen(initialDraft: draft),
      ),
    );
  }

  static String _formatDue(DateTime? due) {
    if (due == null) return 'Choose date & time';
    final local = due.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  static (String label, IconData icon, Color color, Color bg) _intentMeta(
    IntentType intent,
  ) =>
      switch (intent) {
        IntentType.journal => (
          'Journal Reflection',
          Icons.menu_book_rounded,
          AppTheme.slate,
          AppTheme.goldContainer,
        ),
        IntentType.ledger => (
          'Khata Entry',
          Icons.account_balance_wallet_rounded,
          AppTheme.receivable,
          AppTheme.receivableBg,
        ),
        IntentType.reminder => (
          'Reminder & Alarm',
          Icons.alarm_rounded,
          AppTheme.accentBlue,
          AppTheme.accentBlueBg,
        ),
        IntentType.decision => (
          'Faisla (Decision)',
          Icons.balance_rounded,
          AppTheme.accentPurple,
          AppTheme.accentPurpleBg,
        ),
      };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(captureControllerProvider);
    final notifier = ref.read(captureControllerProvider.notifier);
    final sttPrefs = ref.watch(sttPreferencesProvider).value;
    final script = sttPrefs?.outputScript ?? SttOutputScript.roman;
    final theme = Theme.of(context);

    ref.listen<CaptureState>(captureControllerProvider, (_, next) {
      _sync(_input, next.inputText);
      _sync(_contact, next.contactName);
      _sync(_amount, next.amountText);
      _sync(_note, next.note);
      _sync(_reminderTitle, next.reminderTitle);
    });

    final canUseAi =
        (state.intent == IntentType.ledger ||
            state.intent == IntentType.reminder ||
            state.intent == IntentType.journal) &&
        state.inputText.trim().isNotEmpty &&
        !state.isBusy &&
        !state.isRecording;
    final showInput =
        _showTyping || state.inputText.trim().isNotEmpty || state.error != null;
    final voiceEnabled = !state.isBusy;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          18,
          4,
          18,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Speak anything',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              state.isRecording
                  ? 'Listening… tap stop when you finish.'
                  : 'Journal, Khata, or Reminder — detected automatically.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(fontSize: 13),
            ),
            const SizedBox(height: 18),

            // Central big mic trigger
            Center(
              child: Semantics(
                button: true,
                label: state.isRecording
                    ? 'Stop and transcribe'
                    : 'Start voice recording',
                child: Material(
                  color: state.isRecording ? AppTheme.payable : AppTheme.slate,
                  shape: CircleBorder(
                    side: BorderSide(
                      color: state.isRecording
                          ? AppTheme.payableBg
                          : AppTheme.gold,
                      width: 3,
                    ),
                  ),
                  elevation: 4,
                  shadowColor: (state.isRecording
                          ? AppTheme.payable
                          : AppTheme.slate)
                      .withValues(alpha: 0.3),
                  child: InkWell(
                    onTap: voiceEnabled
                        ? (state.isRecording
                              ? notifier.stopRecording
                              : notifier.startRecording)
                        : null,
                    customBorder: const CircleBorder(),
                    child: SizedBox(
                      width: 82,
                      height: 82,
                      child: state.isTranscribing
                          ? const Padding(
                              padding: EdgeInsets.all(24),
                              child: CircularProgressIndicator(
                                strokeWidth: 3,
                                color: AppTheme.gold,
                              ),
                            )
                          : Icon(
                              state.isRecording
                                  ? Icons.stop_rounded
                                  : Icons.mic_rounded,
                              size: 38,
                              color: state.isRecording
                                  ? Colors.white
                                  : AppTheme.gold,
                            ),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              state.isRecording
                  ? 'Tap to stop'
                  : state.isTranscribing
                  ? 'Transcribing offline…'
                  : state.audioQueued
                  ? 'Tap to speak again'
                  : 'Tap to record',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelLarge?.copyWith(
                color: state.isRecording
                    ? AppTheme.payable
                    : AppTheme.mutedText,
              ),
            ),
            const SizedBox(height: 12),

            // Roman / Mixed script picker
            Center(
              child: SegmentedButton<SttOutputScript>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: SttOutputScript.roman,
                    label: Text('Roman'),
                  ),
                  ButtonSegment(
                    value: SttOutputScript.mixed,
                    label: Text('Mixed हिंदी'),
                  ),
                ],
                selected: {script},
                onSelectionChanged: state.isBusy || state.isRecording
                    ? null
                    : (selection) => ref
                          .read(sttPreferencesProvider.notifier)
                          .setOutputScript(selection.first),
              ),
            ),

            if (state.infoMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.goldContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  state.infoMessage!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.slate,
                  ),
                ),
              ),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.payableBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  state.error!,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.payable,
                  ),
                ),
              ),
            ],

            const SizedBox(height: 6),
            Center(
              child: TextButton.icon(
                onPressed: state.isBusy || state.isRecording
                    ? null
                    : () => setState(() => _showTyping = !_showTyping),
                icon: Icon(
                  _showTyping ? Icons.keyboard_hide_outlined : Icons.edit_outlined,
                  size: 17,
                ),
                label: Text(_showTyping ? 'Hide typing' : 'Type instead'),
              ),
            ),

            if (showInput) ...[
              TextField(
                controller: _input,
                autofocus: _showTyping,
                enabled: !state.isBusy && !state.isRecording,
                maxLines: state.intent == IntentType.journal ? 4 : null,
                decoration: InputDecoration(
                  hintText: state.intent == IntentType.journal
                      ? 'Your journal reflection…'
                      : 'e.g. Ramesh ko 500 diya · Kal 8 baje gym',
                ),
                onChanged: notifier.onInputChanged,
              ),
            ],

            if (state.intent != null) ...[
              const SizedBox(height: 12),
              Builder(
                builder: (context) {
                  final (label, icon, color, bg) = _intentMeta(state.intent!);
                  return Row(
                    children: [
                      const Text(
                        'Detected:',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      const SizedBox(width: 8),
                      StatusPill(
                        label: label,
                        icon: icon,
                        color: color,
                        backgroundColor: bg,
                      ),
                    ],
                  );
                },
              ),
            ],

            if (state.intent == IntentType.journal) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final mood in JournalMood.values)
                            ChoiceChip(
                              avatar: Icon(mood.icon, size: 16),
                              label: Text(mood.label),
                              selected: state.journalExtraction?.mood == mood,
                              onSelected: state.isBusy || state.isRecording
                                  ? null
                                  : (_) => notifier.setJournalMood(mood),
                            ),
                        ],
                      ),
                      if (state.journalExtraction != null &&
                          state.journalExtraction!.goodDeeds.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          'Wins: ${state.journalExtraction!.goodDeeds.join(' · ')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppTheme.receivable,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                      if (state.journalExtraction != null &&
                          state.journalExtraction!.nextDayPlan.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Tomorrow (${state.journalExtraction!.nextDayPlan.length}): '
                          '${state.journalExtraction!.nextDayPlan.join(' · ')}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Morning notification for tomorrow\'s plans',
                          ),
                          subtitle: const Text(
                            'Push notification at 08:00 AM (no alarm).',
                          ),
                          value: state.scheduleMorningNotification,
                          onChanged: state.isBusy || state.isRecording
                              ? null
                              : notifier.setScheduleMorningNotification,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],

            if (state.intent == IntentType.ledger) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _contact,
                        enabled: !state.isBusy && !state.isRecording,
                        decoration: const InputDecoration(
                          labelText: 'Person / shop',
                          hintText: 'Ramesh or General',
                        ),
                        onChanged: notifier.updateContactName,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _amount,
                        enabled: !state.isBusy && !state.isRecording,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Amount (₹)',
                          hintText: '1500 or 1500.50',
                          errorText: state.amountInvalid
                              ? 'Enter an amount like 500 or 1500.50'
                              : null,
                        ),
                        onChanged: notifier.updateAmountText,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final type in EntryType.values)
                            ChoiceChip(
                              label: Text(
                                type == EntryType.lena
                                    ? 'Lena'
                                    : (type == EntryType.dena
                                          ? 'Dena'
                                          : 'Expense'),
                              ),
                              selected: state.entryType == type,
                              selectedColor: type == EntryType.lena
                                  ? AppTheme.receivableBg
                                  : (type == EntryType.dena
                                        ? AppTheme.payableBg
                                        : AppTheme.goldContainer),
                              onSelected: state.isBusy || state.isRecording
                                  ? null
                                  : (_) => notifier.setEntryType(type),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _note,
                        enabled: !state.isBusy && !state.isRecording,
                        decoration: const InputDecoration(
                          labelText: 'Note (optional)',
                        ),
                        onChanged: notifier.updateNote,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (state.intent == IntentType.reminder) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _reminderTitle,
                        enabled: !state.isBusy && !state.isRecording,
                        decoration: const InputDecoration(
                          labelText: 'Reminder title',
                          hintText: 'Doodh lana',
                        ),
                        onChanged: notifier.updateReminderTitle,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OutlinedButton.icon(
                            onPressed: state.isBusy || state.isRecording
                                ? null
                                : () => _pickDate(state),
                            icon: const Icon(Icons.calendar_today, size: 16),
                            label: const Text('Date'),
                          ),
                          OutlinedButton.icon(
                            onPressed: state.isBusy || state.isRecording
                                ? null
                                : () => _pickTime(state),
                            icon: const Icon(Icons.access_time, size: 16),
                            label: const Text('Time'),
                          ),
                          Text(
                            _formatDue(state.reminderDueAt),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final rule in const [
                            'none',
                            'daily',
                            'weekly',
                            'monthly',
                            'yearly',
                          ])
                            ChoiceChip(
                              label: Text(rule),
                              selected: state.reminderRepeat == rule,
                              onSelected: state.isBusy || state.isRecording
                                  ? null
                                  : (_) => notifier.updateReminderRepeat(rule),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Sets a ringing alarm automatically on this phone '
                        '(synced when edited or deleted).',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ],

            if (state.intent == IntentType.decision) ...[
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Opens the guided Faisla flow with clarifying questions, '
                    'weighted scorecard, 10-10-10 horizon, and blind-spot radar.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ),
            ],

            if (canUseAi) ...[
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: notifier.askAi,
                icon: state.isAskingAi
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.auto_awesome_outlined, size: 18),
                label: Text(
                  state.isAskingAi
                      ? 'Qwen is thinking…'
                      : 'Refine with Qwen AI (offline)',
                ),
              ),
            ],

            const SizedBox(height: 14),
            FilledButton(
              onPressed: state.intent == IntentType.decision
                  ? (state.inputText.trim().isNotEmpty &&
                            !state.isBusy &&
                            !state.isRecording
                        ? () => _openInFaisla(state)
                        : null)
                  : (state.canSave ? _save : null),
              child: state.isSaving
                  ? const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        ),
                        SizedBox(width: 8),
                        Text('Saving…'),
                      ],
                    )
                  : Text(switch (state.intent) {
                      IntentType.journal => 'Save to journal',
                      IntentType.reminder => 'Set alarm & save',
                      IntentType.decision => 'Open in Faisla',
                      _ => 'Save to khata',
                    }),
            ),
          ],
        ),
      ),
    );
  }
}
