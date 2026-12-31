import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/intent_router.dart';
import '../../core/voice/stt_preferences.dart';
import '../../features/daily_journal/domain/journal_models.dart';
import 'capture_controller.dart';

Future<void> showCaptureSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => const CaptureSheet(),
    );

/// Speak first, review the transcript, then save. Typing stays optional.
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

  static String _formatDue(DateTime? due) {
    if (due == null) return 'Choose date and time';
    final local = due.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(captureControllerProvider);
    final notifier = ref.read(captureControllerProvider.notifier);
    final sttPrefs = ref.watch(sttPreferencesProvider).value;
    final script = sttPrefs?.outputScript ?? SttOutputScript.roman;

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

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'What do you want to say?',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            state.isRecording
                ? 'Listening... Tap stop when you finish.'
                : 'Tap the mic and speak. Typing is optional.',
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: voiceEnabled
                ? (state.isRecording
                      ? notifier.stopRecording
                      : notifier.startRecording)
                : null,
            icon: Icon(state.isRecording ? Icons.stop : Icons.mic),
            label: Text(
              state.isRecording
                  ? 'Stop and transcribe'
                  : state.isTranscribing
                  ? 'Transcribing...'
                  : state.audioQueued
                  ? 'Speak again'
                  : 'Tap to speak',
            ),
          ),
          if (state.isTranscribing) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Voice text:'),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Roman'),
                selected: script == SttOutputScript.roman,
                onSelected: state.isBusy || state.isRecording
                    ? null
                    : (_) => ref
                          .read(sttPreferencesProvider.notifier)
                          .setOutputScript(SttOutputScript.roman),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: const Text('Mixed'),
                selected: script == SttOutputScript.mixed,
                onSelected: state.isBusy || state.isRecording
                    ? null
                    : (_) => ref
                          .read(sttPreferencesProvider.notifier)
                          .setOutputScript(SttOutputScript.mixed),
              ),
            ],
          ),
          if (state.infoMessage != null) ...[
            const SizedBox(height: 8),
            Text(
              state.infoMessage!,
              style: TextStyle(color: Theme.of(context).colorScheme.primary),
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: 8),
            Text(
              state.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          const SizedBox(height: 4),
          TextButton(
            onPressed: state.isBusy || state.isRecording
                ? null
                : () => setState(() => _showTyping = !_showTyping),
            child: Text(_showTyping ? 'Hide typing' : 'Type instead'),
          ),
          if (showInput) ...[
            const SizedBox(height: 4),
            TextField(
              controller: _input,
              autofocus: _showTyping,
              enabled: !state.isBusy && !state.isRecording,
              maxLines: state.intent == IntentType.journal ? 4 : null,
              decoration: InputDecoration(
                hintText: state.intent == IntentType.journal
                    ? 'Your journal entry'
                    : 'Try: Ramesh ko 1500 diye',
              ),
              onChanged: notifier.onInputChanged,
            ),
          ],
          if (state.intent != null) ...[
            const SizedBox(height: 12),
            Text('Intent: ${state.intent!.name}'),
          ],
          if (state.intent == IntentType.journal) ...[
            const SizedBox(height: 8),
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
              const SizedBox(height: 6),
              Text(
                'Wins: ${state.journalExtraction!.goodDeeds.join(' · ')}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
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
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Morning alarm for tomorrow\'s plans'),
                subtitle: const Text('Schedules a local alarm at 08:00 AM.'),
                value: state.scheduleMorningAlarm,
                onChanged: state.isBusy || state.isRecording
                    ? null
                    : notifier.setScheduleMorningAlarm,
              ),
            ],
          ],
          if (state.intent == IntentType.ledger) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _contact,
              enabled: !state.isBusy && !state.isRecording,
              decoration: const InputDecoration(
                labelText: 'Person / shop',
                hintText: 'Ramesh or General',
              ),
              onChanged: notifier.updateContactName,
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final type in EntryType.values)
                  ChoiceChip(
                    label: Text(type.name),
                    selected: state.entryType == type,
                    onSelected: state.isBusy || state.isRecording
                        ? null
                        : (_) => notifier.setEntryType(type),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              enabled: !state.isBusy && !state.isRecording,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
              onChanged: notifier.updateNote,
            ),
          ],
          if (state.intent == IntentType.reminder) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _reminderTitle,
              enabled: !state.isBusy && !state.isRecording,
              decoration: const InputDecoration(
                labelText: 'Reminder title',
                hintText: 'Doodh lana',
              ),
              onChanged: notifier.updateReminderTitle,
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: state.isBusy || state.isRecording
                      ? null
                      : () => _pickDate(state),
                  icon: const Icon(Icons.calendar_today),
                  label: const Text('Date'),
                ),
                OutlinedButton.icon(
                  onPressed: state.isBusy || state.isRecording
                      ? null
                      : () => _pickTime(state),
                  icon: const Icon(Icons.access_time),
                  label: const Text('Time'),
                ),
                Text(_formatDue(state.reminderDueAt)),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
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
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Set as real Clock alarm'),
              subtitle: const Text(
                'Adds it to your phone Clock app (Android) and rings as an alarm.',
              ),
              value: state.setInClockApp,
              onChanged: state.isBusy || state.isRecording
                  ? null
                  : notifier.setInClockApp,
            ),
          ],
          if (state.intent == IntentType.decision) ...[
            const SizedBox(height: 8),
            const Text('Decision capture is next. Your text is ready to use.'),
          ],
          if (canUseAi) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: notifier.askAi,
              icon: state.isAskingAi
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.smart_toy_outlined),
              label: Text(
                state.isAskingAi
                    ? 'Qwen soch raha hai...'
                    : 'Ask Qwen AI (offline)',
              ),
            ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: state.canSave ? _save : null,
            child: state.isSaving
                ? const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 8),
                      Text('Saving...'),
                    ],
                  )
                : Text(switch (state.intent) {
                    IntentType.journal => 'Save to journal',
                    IntentType.reminder => 'Save reminder',
                    _ => 'Save to ledger',
                  }),
          ),
        ],
      ),
    );
  }
}
