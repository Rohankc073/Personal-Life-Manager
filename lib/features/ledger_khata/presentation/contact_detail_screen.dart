import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/ai/intent_router.dart';
import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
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
    final isLena = balance > 0;
    final isDena = balance < 0;
    final isSettled = !isLena && !isDena;
    final netBg = isLena
        ? AppTheme.receivable
        : (isDena ? AppTheme.payable : AppTheme.cardWhite);
    final netFg = isSettled ? AppTheme.slate : Colors.white;
    final tileBg = isSettled
        ? AppTheme.offWhite
        : Colors.white.withValues(alpha: 0.18);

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
            onSelected: (value) async {
              if (value == 'balance') {
                await _setBalance(context, ref, name, balance);
              } else if (value == 'delete_contact') {
                final confirmed = await showDeleteConfirmDialog(
                  context,
                  title: 'Delete $name?',
                  message: 'This deletes $name and all linked Khata entries.',
                  confirmLabel: 'Delete',
                );
                if (!confirmed || !context.mounted) return;
                final messenger = ScaffoldMessenger.maybeOf(context);
                try {
                  await ref
                      .read(ledgerRepositoryProvider)
                      .deleteContact(contactId);
                  if (context.mounted) Navigator.of(context).pop();
                  messenger?.showSnackBar(
                    SnackBar(content: Text('Deleted $name.')),
                  );
                } catch (_) {
                  messenger?.showSnackBar(
                    const SnackBar(content: Text('Could not delete contact.')),
                  );
                }
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'balance',
                child: Text('Set balance manually'),
              ),
              PopupMenuItem(
                value: 'delete_contact',
                child: Text(
                  'Delete person & all entries',
                  style: TextStyle(color: AppTheme.payable),
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _addOrEditEntry(context, ref, name),
        backgroundColor: AppTheme.slate,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add entry'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: netBg,
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              border: isSettled ? Border.all(color: AppTheme.border) : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StatusPill(
                  label: isLena
                      ? 'Lena · they owe you'
                      : (isDena ? 'Dena · you owe them' : 'All settled'),
                  color: netFg,
                  backgroundColor: tileBg,
                ),
                const SizedBox(height: 8),
                Text(
                  formatPaise(balance.abs()),
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    color: netFg,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: tileBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Lena total',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isSettled
                                    ? AppTheme.receivable
                                    : Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatPaise(lena),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: isSettled
                                    ? AppTheme.receivable
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: tileBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Dena total',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: isSettled
                                    ? AppTheme.payable
                                    : Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              formatPaise(dena),
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: isSettled
                                    ? AppTheme.payable
                                    : Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              'History (${entries.length})',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: AppTheme.mutedText,
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: Text('No entries yet. Add one by hand.')),
              ),
            )
          else
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < entries.length; i++) ...[
                    if (i > 0) const Divider(indent: 58),
                    _EntryRow(
                      entry: entries[i],
                      onEdit: () => _addOrEditEntry(
                        context,
                        ref,
                        name,
                        entry: entries[i],
                      ),
                      onDelete: () => ref
                          .read(ledgerRepositoryProvider)
                          .deleteEntry(entries[i].id),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _EntryRow extends StatelessWidget {
  const _EntryRow({
    required this.entry,
    required this.onEdit,
    required this.onDelete,
  });

  final LedgerEntry entry;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final isLena = entry.entryType == EntryType.lena.name;
    final isDena = entry.entryType == EntryType.dena.name;
    final color = isLena
        ? AppTheme.receivable
        : (isDena ? AppTheme.payable : AppTheme.slate);
    final bg = isLena
        ? AppTheme.receivableBg
        : (isDena ? AppTheme.payableBg : AppTheme.offWhite);
    final icon = isLena
        ? Icons.arrow_downward_rounded
        : (isDena ? Icons.arrow_upward_rounded : Icons.receipt_outlined);
    final label = isLena
        ? 'Lena (you gave)'
        : (isDena ? 'Dena (you took)' : 'Expense');

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
                if (entry.note != null && entry.note!.trim().isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    entry.note!.trim(),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: AppTheme.slate,
                    ),
                  ),
                ],
                const SizedBox(height: 2),
                Text(
                  DateFormat('dd MMM yyyy, hh:mm a')
                      .format(entry.txnDate.toLocal()),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  formatPaise(entry.amount),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    tooltip: 'Edit entry',
                    onPressed: onEdit,
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.delete_outline, size: 18),
                    tooltip: 'Delete entry',
                    onPressed: onDelete,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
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
