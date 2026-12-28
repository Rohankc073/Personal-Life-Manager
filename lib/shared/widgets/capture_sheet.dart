import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
