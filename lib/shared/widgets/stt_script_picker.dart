import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/voice/stt_preferences.dart';

/// Prompts the user to pick their preferred STT output script on first launch
/// (or whenever they tap to change it).
Future<void> showSttScriptPickerDialog(
  BuildContext context, {
  bool barrierDismissible = true,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: barrierDismissible,
    builder: (_) => const SttScriptPickerDialog(),
  );
}

class SttScriptPickerDialog extends ConsumerStatefulWidget {
  const SttScriptPickerDialog({super.key});

  @override
  ConsumerState<SttScriptPickerDialog> createState() =>
      _SttScriptPickerDialogState();
}

class _SttScriptPickerDialogState extends ConsumerState<SttScriptPickerDialog> {
  late SttOutputScript _selected;

  @override
  void initState() {
    super.initState();
    _selected =
        ref.read(sttPreferencesProvider).value?.outputScript ??
        SttOutputScript.roman;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Choose voice text style'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Pick how spoken Hindi and Hinglish should be written. '
            'You can change this anytime from the mic sheet.',
          ),
          const SizedBox(height: 16),
          for (final script in const [
            SttOutputScript.roman,
            SttOutputScript.mixed,
          ]) ...[
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => setState(() => _selected = script),
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _selected == script
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outlineVariant,
                    width: _selected == script ? 2 : 1,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      _selected == script
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      color: _selected == script
                          ? theme.colorScheme.primary
                          : theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(script.label, style: theme.textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(
                            script.example,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () async {
            await ref
                .read(sttPreferencesProvider.notifier)
                .setOutputScript(_selected);
            if (context.mounted) Navigator.of(context).pop();
          },
          child: const Text('Save preference'),
        ),
      ],
    );
  }
}
