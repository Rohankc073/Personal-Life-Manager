import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/intent_router.dart';
import 'capture_controller.dart';

/// Type a sentence, review/edit the fields, then save. All capture state lives
/// in Riverpod so double taps cannot record the same entry twice.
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

  @override
  void dispose() {
    _input.dispose();
    _contact.dispose();
    _amount.dispose();
    _note.dispose();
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
    final saved = await ref.read(captureControllerProvider.notifier).save();
    if (saved && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(captureControllerProvider);
    final notifier = ref.read(captureControllerProvider.notifier);

    ref.listen<CaptureState>(captureControllerProvider, (_, next) {
      _sync(_contact, next.contactName);
      _sync(_amount, next.amountText);
      _sync(_note, next.note);
    });

    final canUseAi = state.inputText.trim().isNotEmpty && !state.isBusy;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _input,
            autofocus: true,
            enabled: !state.isBusy,
            decoration: const InputDecoration(
              hintText: 'Try: Ramesh ko 1500 diye',
            ),
            onChanged: notifier.onInputChanged,
          ),
          if (state.intent != null) ...[
            const SizedBox(height: 12),
            Text('Intent: ${state.intent!.name}'),
          ],
          if (state.intent == IntentType.ledger) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _contact,
              enabled: !state.isBusy,
              decoration: const InputDecoration(
                labelText: 'Person / shop',
                hintText: 'Ramesh or General',
              ),
              onChanged: notifier.updateContactName,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _amount,
              enabled: !state.isBusy,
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
                    onSelected: state.isBusy
                        ? null
                        : (_) => notifier.setEntryType(type),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _note,
              enabled: !state.isBusy,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
              onChanged: notifier.updateNote,
            ),
          ],
          if (state.error != null) ...[
            const SizedBox(height: 8),
            Text(
              state.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ],
          if (state.inputText.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: canUseAi ? notifier.askAi : null,
                  icon: state.isAskingAi
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.smart_toy_outlined),
                  label: Text(_aiLabel(state)),
                ),
                if (state.isDownloading)
                  TextButton(
                    onPressed: notifier.cancelDownload,
                    child: const Text('Cancel download'),
                  ),
              ],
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
                : const Text('Save to ledger'),
          ),
        ],
      ),
    );
  }

  static String _aiLabel(CaptureState state) {
    if (!state.isAskingAi) return 'Ask Qwen AI (offline)';
    if (state.isDownloading) {
      final pct = state.downloadProgress == null
          ? ''
          : ' ${(state.downloadProgress! * 100).round()}%';
      final total = state.downloadTotalBytes;
      final bytes = total != null
          ? ' (${_mb(state.downloadReceivedBytes)} / ${_mb(total)})'
          : (state.downloadReceivedBytes > 0
                ? ' (${_mb(state.downloadReceivedBytes)})'
                : '');
      return 'Downloading model$pct$bytes';
    }
    return 'Qwen soch raha hai...';
  }

  static String _mb(int bytes) {
    final value = bytes / (1024 * 1024);
    return '${value.toStringAsFixed(value >= 100 ? 0 : 1)} MB';
  }
}
