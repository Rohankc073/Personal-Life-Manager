import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/ai/intent_router.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../shared/theme/app_theme.dart';
import '../data/ledger_repository.dart';
import '../udhaar_card/udhaar_card_models.dart';
import '../udhaar_card/udhaar_card_screen.dart';

class _EntryDraft {
  const _EntryDraft(this.amountPaise, this.type, this.note);
  final int amountPaise;
  final EntryType type;
  final String? note;
}

class _BalanceDraft {
  const _BalanceDraft(this.targetBalancePaise, this.note);
  final int targetBalancePaise;
  final String? note;
}

String _rupeeInput(int paise) {
  final rupees = paise ~/ 100;
  final rest = paise % 100;
  return rest == 0 ? '$rupees' : '$rupees.${rest.toString().padLeft(2, '0')}';
}

class ContactDetailScreen extends ConsumerWidget {
  const ContactDetailScreen({
    super.key,
    required this.contactId,
    required this.initialName,
  });

  final String contactId;
  final String initialName;

  Future<void> _addOrEditEntry(
    BuildContext context,
    WidgetRef ref,
    String contactName, {
    LedgerEntry? entry,
  }) async {
    final draft = await showDialog<_EntryDraft>(
      context: context,
      builder: (_) => _EntryDialog(entry: entry),
    );
    if (draft == null) return;
    final repo = ref.read(ledgerRepositoryProvider);
    if (entry == null) {
      await repo.add(
        contactName: contactName,
        type: draft.type,
        amountPaise: draft.amountPaise,
        note: draft.note,
      );
    } else {
      await repo.updateEntry(
        id: entry.id,
        amountPaise: draft.amountPaise,
        type: draft.type,
        note: draft.note,
      );
    }
  }

  Future<void> _setBalance(
    BuildContext context,
    WidgetRef ref,
    String contactName,
    int currentBalance,
  ) async {
    final draft = await showDialog<_BalanceDraft>(
      context: context,
      builder: (_) => _BalanceDialog(currentBalance: currentBalance),
    );
    if (draft == null) return;
    await ref
        .read(ledgerRepositoryProvider)
        .setContactBalance(
          contactId: contactId,
          targetBalancePaise: draft.targetBalancePaise,
          note: draft.note,
        );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contact = ref.watch(contactProvider(contactId)).value;
    final name = contact?.name ?? initialName;
    final entries =
        ref.watch(contactEntriesProvider(contactId)).value ??
        const <LedgerEntry>[];

    var lena = 0;
    var dena = 0;
    for (final e in entries) {
      if (e.entryType == EntryType.lena.name) lena += e.amount;
      if (e.entryType == EntryType.dena.name) dena += e.amount;
    }
    final balance = lena - dena;

    return Scaffold(
      appBar: AppBar(
        title: Text(name),
        actions: [
          IconButton(
            tooltip: 'Share Udhaar card',
            icon: const Icon(Icons.share_outlined),
            onPressed: () {
              final defaultPreset = balance == 0
                  ? UdhaarCardPreset.settledReceipt
                  : UdhaarCardPreset.politeReminder;
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => UdhaarCardScreen(
                    initialData: UdhaarCardData(
                      borrowerName: name,
                      amountPaise: balance.abs(),
                      preset: defaultPreset,
                    ),
                  ),
                ),
              );
            },
          ),
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'balance') {
                _setBalance(context, ref, name, balance);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'balance',
                child: Text('Set balance manually'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditEntry(context, ref, name),
        icon: const Icon(Icons.add),
        label: const Text('Add entry'),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 96),
        children: [
          Card(
            margin: const EdgeInsets.all(12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    balance >= 0 ? 'Lena (they owe you)' : 'Dena (you owe them)',
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatPaise(balance.abs()),
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                      color: balance >= 0
                          ? AppTheme.receivable
                          : AppTheme.payable,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Lena total: ${formatPaise(lena)}',
                          style: const TextStyle(color: AppTheme.receivable),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          'Dena total: ${formatPaise(dena)}',
                          style: const TextStyle(color: AppTheme.payable),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (entries.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No entries yet. Add one by hand.')),
            ),
          for (final e in entries)
            ListTile(
              title: Text(_typeLabel(e.entryType)),
              subtitle: Text(
                [
                  if (e.note != null && e.note!.trim().isNotEmpty)
                    e.note!.trim(),
                  DateFormat('dd MMM yyyy, hh:mm a').format(e.txnDate.toLocal()),
                ].join('\n'),
              ),
              isThreeLine: e.note != null && e.note!.trim().isNotEmpty,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    formatPaise(e.amount),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: e.entryType == EntryType.lena.name
                          ? AppTheme.receivable
                          : AppTheme.payable,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_outlined),
                    tooltip: 'Edit entry',
                    onPressed: () =>
                        _addOrEditEntry(context, ref, name, entry: e),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete entry',
                    onPressed: () =>
                        ref.read(ledgerRepositoryProvider).deleteEntry(e.id),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _typeLabel(String entryType) {
    if (entryType == EntryType.lena.name) return 'Lena (you gave)';
    if (entryType == EntryType.dena.name) return 'Dena (you took)';
    return 'Expense';
  }
}

class _EntryDialog extends StatefulWidget {
  const _EntryDialog({this.entry});
  final LedgerEntry? entry;

  @override
  State<_EntryDialog> createState() => _EntryDialogState();
}

class _EntryDialogState extends State<_EntryDialog> {
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late EntryType _type;
  String? _error;

  @override
  void initState() {
    super.initState();
    final entry = widget.entry;
    _amount = TextEditingController(
      text: entry == null ? '' : _rupeeInput(entry.amount),
    );
    _note = TextEditingController(text: entry?.note ?? '');
    _type = entry == null
        ? EntryType.lena
        : (EntryType.values.firstWhere(
            (t) => t.name == entry.entryType,
            orElse: () => EntryType.lena,
          ));
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final paise = parsePaise(_amount.text.trim());
    if (paise == null || paise <= 0) {
      setState(() => _error = 'Enter a valid amount, e.g. 500 or 1500.50');
      return;
    }
    final note = _note.text.trim();
    Navigator.of(
      context,
    ).pop(_EntryDraft(paise, _type, note.isEmpty ? null : note));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.entry == null ? 'Add entry' : 'Edit entry'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Amount (₹)',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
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
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Save')),
      ],
    );
  }
}

class _BalanceDialog extends StatefulWidget {
  const _BalanceDialog({required this.currentBalance});
  final int currentBalance;

  @override
  State<_BalanceDialog> createState() => _BalanceDialogState();
}

class _BalanceDialogState extends State<_BalanceDialog> {
  final _amount = TextEditingController();
  final _note = TextEditingController();
  bool _theyOweMe = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _theyOweMe = widget.currentBalance >= 0;
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _submit() {
    final paise = parsePaise(_amount.text.trim());
    if (paise == null || paise < 0) {
      setState(() => _error = 'Enter a valid amount, e.g. 0 or 500');
      return;
    }
    final note = _note.text.trim();
    Navigator.of(context).pop(
      _BalanceDraft(
        _theyOweMe ? paise : -paise,
        note.isEmpty ? 'Manual balance update' : note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set balance manually'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Current net: ${formatPaise(widget.currentBalance.abs())} '
            '(${widget.currentBalance >= 0 ? 'lena' : 'dena'})',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('They owe me (lena)'),
                selected: _theyOweMe,
                onSelected: (_) => setState(() => _theyOweMe = true),
              ),
              ChoiceChip(
                label: const Text('I owe them (dena)'),
                selected: !_theyOweMe,
                onSelected: (_) => setState(() => _theyOweMe = false),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'New net amount (₹)',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            decoration: const InputDecoration(labelText: 'Note (optional)'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: const Text('Update')),
      ],
    );
  }
}
