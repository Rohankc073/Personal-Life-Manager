import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/intent_fallback.dart';
import '../data/journal_service.dart';
import '../domain/journal_models.dart';

/// Opens a structured journal editor to add/merge a reflection for [entryDate],
/// or edit an [existing] merged day card (`replaceExisting: true`).
Future<void> showJournalEntrySheet(
  BuildContext context, {
  DateTime? entryDate,
  TimelineItem? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (_) => JournalEntrySheet(entryDate: entryDate, existing: existing),
  );
}

class JournalEntrySheet extends ConsumerStatefulWidget {
  const JournalEntrySheet({super.key, this.entryDate, this.existing});

  final DateTime? entryDate;
  final TimelineItem? existing;

  @override
  ConsumerState<JournalEntrySheet> createState() => _JournalEntrySheetState();
}

class _JournalEntrySheetState extends ConsumerState<JournalEntrySheet> {
  final _transcriptController = TextEditingController();
  final _eventsController = TextEditingController();
  final _winsController = TextEditingController();
  final _planController = TextEditingController();

  JournalMood? _mood;
  int _energy = 3;
  bool _hasEnergy = false;
  bool _usedLlm = false;
  bool _morningNotification = true;
  TimeOfDay _morningTime = const TimeOfDay(hour: 8, minute: 0);
  bool _isExtracting = false;
  bool _isSaving = false;
  String? _statusMessage;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _transcriptController.text = existing.title;
      _eventsController.text = existing.events.join('\n');
      _winsController.text = existing.goodDeeds.join('\n');
      _planController.text = existing.nextDayPlan.join('\n');
      _mood = existing.mood;
      if (existing.energyScore != null) {
        _energy = existing.energyScore!;
        _hasEnergy = true;
      }
    }
  }

  @override
  void dispose() {
    _transcriptController.dispose();
    _eventsController.dispose();
    _winsController.dispose();
    _planController.dispose();
    super.dispose();
  }

  void _applyExtraction(JournalExtraction extraction) {
    _eventsController.text = extraction.events.join('\n');
    _winsController.text = extraction.goodDeeds.join('\n');
    _planController.text = extraction.nextDayPlan.join('\n');
    setState(() {
      _mood = extraction.mood;
      if (extraction.energyScore != null) {
        _energy = extraction.energyScore!;
        _hasEnergy = true;
      }
      _usedLlm = extraction.usedLlm;
    });
  }

  Future<void> _extract({required bool useLlm}) async {
    final text = _transcriptController.text.trim();
    if (text.isEmpty || _isExtracting) return;
    setState(() {
      _isExtracting = true;
      _statusMessage = null;
    });
    Object? llmError;
    try {
      final extractor = ref.read(journalExtractorProvider);
      final result = await extractor.extractWithFallback(
        text,
        useLlm: useLlm,
        onLlmError: (error) => llmError = error,
      );
      if (!mounted) return;
      // Ignore stale extraction if the user edited the transcript while waiting.
      if (_transcriptController.text.trim() != text) {
        setState(() {
          _isExtracting = false;
          _statusMessage = 'Text changed while parsing — tap Parse again.';
        });
        return;
      }
      _applyExtraction(result);
      final String message;
      if (useLlm && !result.usedLlm) {
        message = llmError is OfflineModelMissingException
            ? '${(llmError as OfflineModelMissingException).message} Used offline rules.'
            : 'Qwen unavailable — used offline rules.';
      } else if (result.usedLlm) {
        message = 'Extracted with Qwen (offline, romanized input).';
      } else {
        message = 'Extracted with offline rules.';
      }
      setState(() {
        _isExtracting = false;
        _statusMessage = message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isExtracting = false;
        _statusMessage = 'Could not extract fields. You can edit them manually.';
      });
    }
  }

  Future<void> _pickMorningTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _morningTime,
    );
    if (picked != null && mounted) {
      setState(() => _morningTime = picked);
    }
  }

  static List<String> _lines(TextEditingController controller) => controller
      .text
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .toList();

  Future<void> _save() async {
    final text = _transcriptController.text.trim();
    if (text.isEmpty || _isSaving) return;
    setState(() => _isSaving = true);
    try {
      final extraction = JournalExtraction(
        rawTranscript: text,
        events: _lines(_eventsController),
        goodDeeds: _lines(_winsController),
        mood: _mood,
        energyScore: _hasEnergy ? _energy : null,
        nextDayPlan: _lines(_planController),
        usedLlm: _usedLlm,
      );
      final saved = await ref.read(journalServiceProvider).saveWithNextDayPlans(
            extraction: extraction,
            entryDate: widget.entryDate,
            scheduleMorningNotification: _morningNotification,
            morningTime: _morningTime,
            replaceExisting: _isEditing,
          );
      if (!mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      Navigator.of(context).pop();
      final msg = _isEditing
          ? 'Updated journal (added ${saved.addedTodos}, removed ${saved.removedTodos} to-do'
                '${saved.removedTodos == 1 ? '' : 's'}).'
          : (saved.wasMerged
                ? 'Merged into today\'s card (+${saved.addedTodos} new to-do'
                      '${saved.addedTodos == 1 ? '' : 's'}).'
                : (saved.addedTodos > 0
                      ? 'Saved journal + ${saved.addedTodos} next-day to-do'
                            '${saved.addedTodos == 1 ? '' : 's'}.'
                      : 'Saved journal reflection.'));
      messenger?.showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _statusMessage = 'Could not save journal. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _isEditing ? 'Edit Day Reflection' : 'Add Reflection for Day',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (!_isEditing) ...[
            const SizedBox(height: 2),
            Text(
              'If this day already has a card, this merges into it automatically.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            controller: _transcriptController,
            maxLines: 4,
            minLines: 3,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: 'How was your day?',
              hintText:
                  'Aaj maine Ramesh ki madad ki, office ka kaam khatam hua, '
                  'mood happy tha. Kal subah gym jana hai aur bill bharna hai.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              OutlinedButton.icon(
                onPressed: _isExtracting || _isSaving
                    ? null
                    : () => _extract(useLlm: false),
                icon: const Icon(Icons.bolt_outlined),
                label: const Text('Parse (rules)'),
              ),
              OutlinedButton.icon(
                onPressed: _isExtracting || _isSaving
                    ? null
                    : () => _extract(useLlm: true),
                icon: _isExtracting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.smart_toy_outlined),
                label: const Text('Parse (Qwen AI)'),
              ),
            ],
          ),
          if (_statusMessage != null) ...[
            const SizedBox(height: 6),
            Text(
              _statusMessage!,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ],
          const SizedBox(height: 12),
          Text('Mood', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final mood in JournalMood.values)
                ChoiceChip(
                  avatar: Icon(mood.icon, size: 16),
                  label: Text(mood.label),
                  selected: _mood == mood,
                  onSelected: _isSaving
                      ? null
                      : (_) => setState(() => _mood = _mood == mood ? null : mood),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Tooltip(
                message: 'Include energy rating (1 to 5)',
                child: Checkbox(
                  value: _hasEnergy,
                  onChanged: _isSaving
                      ? null
                      : (v) => setState(() => _hasEnergy = v ?? false),
                ),
              ),
              Text('Energy: ${_hasEnergy ? '$_energy / 5' : 'Off'}'),
              Expanded(
                child: Slider(
                  value: _energy.toDouble(),
                  min: 1,
                  max: 5,
                  divisions: 4,
                  label: '$_energy',
                  onChanged: !_hasEnergy || _isSaving
                      ? null
                      : (v) => setState(() => _energy = v.round()),
                ),
              ),
            ],
          ),
          TextField(
            controller: _eventsController,
            maxLines: 3,
            minLines: 2,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: 'Events & activities (one per line)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _winsController,
            maxLines: 2,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: 'Good deeds & wins (one per line)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _planController,
            maxLines: 3,
            minLines: 2,
            enabled: !_isSaving,
            decoration: const InputDecoration(
              labelText: 'Tomorrow\'s action items (one per line)',
              helperText:
                  'Removing a line when editing also removes its linked to-do.',
              border: OutlineInputBorder(),
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Morning notification for new plans'),
            subtitle: Text('Notification time: ${_morningTime.format(context)}'),
            secondary: IconButton(
              tooltip: 'Change morning notification time',
              icon: const Icon(Icons.notifications_outlined),
              onPressed: _isSaving ? null : _pickMorningTime,
            ),
            value: _morningNotification,
            onChanged: _isSaving
                ? null
                : (v) => setState(() => _morningNotification = v),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: Text(
              _isSaving
                  ? 'Saving...'
                  : (_isEditing ? 'Update day card' : 'Save reflection'),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
