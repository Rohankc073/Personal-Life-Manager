import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/ai/intent_fallback.dart';
import '../../core/ai/intent_router.dart';
import '../../core/money/money.dart';
import '../../features/ledger_khata/data/ledger_repository.dart';

/// Stand-in for voice capture until ASR is wired: type the sentence, see the
/// parsed intent, confirm before anything is saved.
class CaptureSheet extends ConsumerStatefulWidget {
  const CaptureSheet({super.key});

  @override
  ConsumerState<CaptureSheet> createState() => _CaptureSheetState();
}

class _CaptureSheetState extends ConsumerState<CaptureSheet> {
  final _controller = TextEditingController();
  ParsedIntent? _parsed;
  EntryType? _type;
  bool _aiBusy = false;
  double? _downloadProgress;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final parsed = _parsed!;
    await ref
        .read(ledgerRepositoryProvider)
        .add(
          contactName:
              parsed.contactName ??
              (_type == EntryType.expense ? 'General' : 'Unknown'),
          type: _type!,
          amountPaise: parsed.amountPaise!,
          note: _controller.text.trim(),
        );
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _askAi() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _aiBusy) return;
    setState(() {
      _aiBusy = true;
      _downloadProgress = null;
    });
    final fallback = ref.read(qwenIntentFallbackProvider);
    fallback.onDownloadProgress = (value) {
      if (mounted) setState(() => _downloadProgress = value);
    };
    final parser = SmartIntentParser(
      fallback: fallback,
      timeout: const Duration(minutes: 10),
    );
    final result = await parser.parse(text, forceFallback: true);
    if (!mounted) return;
    setState(() {
      _parsed = result;
      _type = result.entryType;
      _aiBusy = false;
      _downloadProgress = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _parsed;
    final canSave =
        parsed?.intent == IntentType.ledger &&
        parsed?.amountPaise != null &&
        _type != null;

    return Padding(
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
            controller: _controller,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Try: Ramesh ko 1500 diye',
            ),
            onChanged: (text) => setState(() {
              _parsed = text.trim().isEmpty ? null : IntentRouter.parse(text);
              _type = _parsed?.entryType;
            }),
          ),
          if (parsed != null) ...[
            const SizedBox(height: 12),
            Text('Intent: ${parsed.intent.name}'),
            if (parsed.amountPaise != null)
              Text('Amount: ${formatPaise(parsed.amountPaise!)}'),
            if (parsed.contactName != null) Text('Name: ${parsed.contactName}'),
            if (parsed.intent == IntentType.ledger)
              Wrap(
                spacing: 8,
                children: [
                  for (final type in EntryType.values)
                    ChoiceChip(
                      label: Text(type.name),
                      selected: _type == type,
                      onSelected: (_) => setState(() => _type = type),
                    ),
                ],
              ),
            if (parsed.needsHelp || parsed.intent != IntentType.ledger)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: OutlinedButton.icon(
                  onPressed: _aiBusy ? null : _askAi,
                  icon: _aiBusy
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.smart_toy_outlined),
                  label: Text(
                    _aiBusy
                        ? (_downloadProgress != null
                              ? 'Downloading model ${(_downloadProgress! * 100).round()}%'
                              : 'Qwen soch raha hai...')
                        : 'Ask Qwen AI (offline)',
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          FilledButton(
            onPressed: canSave ? _save : null,
            child: const Text('Save to ledger'),
          ),
        ],
      ),
    );
  }
}
