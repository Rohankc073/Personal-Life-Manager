import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
import '../data/ledger_repository.dart';
import 'contact_detail_screen.dart';

class LedgerScreen extends ConsumerWidget {
  const LedgerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summariesAsync = ref.watch(contactSummariesProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Khata'),
        actions: [
          IconButton(
            tooltip: 'Delete all Khata',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: (summariesAsync.value?.isEmpty ?? true)
                ? null
                : () async {
                    final confirmed = await showDeleteConfirmDialog(
                      context,
                      title: 'Delete all Khata?',
                      message:
                          'This deletes every contact and all Lena, Dena, and '
                          'expense entries.',
                      confirmLabel: 'Delete all',
                    );
                    if (!confirmed || !context.mounted) return;
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    try {
                      await ref.read(ledgerRepositoryProvider).deleteAll();
                      messenger?.showSnackBar(
                        const SnackBar(content: Text('All Khata cleared.')),
                      );
                    } catch (_) {
                      messenger?.showSnackBar(
                        const SnackBar(
                          content: Text('Could not delete all Khata.'),
                        ),
                      );
                    }
                  },
          ),
        ],
      ),
      body: summariesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Database error: $e')),
        data: (contacts) {
          var totalLena = 0;
          var totalDena = 0;
          var totalExpense = 0;
          for (final c in contacts) {
            if (c.balancePaise > 0) {
              totalLena += c.balancePaise;
            } else if (c.balancePaise < 0) {
              totalDena += c.balancePaise.abs();
            }
            totalExpense += c.expensePaise;
          }
          final net = totalLena - totalDena;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              // Overall GREEN (Lena) & RED (Dena) summary cards
              Row(
                children: [
                  Expanded(
                    child: _OverallBalanceCard(
                      label: 'Lena',
                      caption: 'You will receive',
                      amountPaise: totalLena,
                      icon: Icons.arrow_downward_rounded,
                      background: AppTheme.receivable,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _OverallBalanceCard(
                      label: 'Dena',
                      caption: 'You need to pay',
                      amountPaise: totalDena,
                      icon: Icons.arrow_upward_rounded,
                      background: AppTheme.payable,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Text(
                        'Net balance',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        net == 0
                            ? 'All settled'
                            : '${formatPaise(net.abs())} ${net > 0 ? 'Lena' : 'Dena'}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: net > 0
                              ? AppTheme.receivable
                              : (net < 0 ? AppTheme.payable : AppTheme.slate),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (totalExpense > 0) ...[
                const SizedBox(height: 6),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: Text(
                    'Total expenses logged: ${formatPaise(totalExpense)}',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              const SizedBox(height: 18),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'People (${contacts.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: AppTheme.mutedText,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (contacts.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.symmetric(horizontal: 20, vertical: 32),
                    child: Column(
                      children: [
                        Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 36,
                          color: AppTheme.mutedText,
                        ),
                        SizedBox(height: 10),
                        Text(
                          'No khata entries yet',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Tap "Speak anything" and say '
                          '"Ramesh ko 500 diya".',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppTheme.mutedText,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              else
                // Individual full-color card per contact:
                // GREEN when I have to take (Lena), RED when I have to give (Dena).
                for (var i = 0; i < contacts.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _ContactCard(contact: contacts[i]),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _OverallBalanceCard extends StatelessWidget {
  const _OverallBalanceCard({
    required this.label,
    required this.caption,
    required this.amountPaise,
    required this.icon,
    required this.background,
  });

  final String label;
  final String caption;
  final int amountPaise;
  final IconData icon;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: '$label: ${formatPaise(amountPaise)}, $caption',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 17, color: Colors.white),
                ),
                const SizedBox(width: 8),
                Text(
                  label.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                formatPaise(amountPaise),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                  letterSpacing: -0.4,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              caption,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: Colors.white.withValues(alpha: 0.88),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Full solid GREEN (Lena = take) or RED (Dena = give) contact card.
class _ContactCard extends ConsumerWidget {
  const _ContactCard({required this.contact});

  final ContactSummary contact;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balance = contact.balancePaise;
    final isLena = balance > 0;
    final isDena = balance < 0;
    final isSettled = !isLena && !isDena;
    final cardBg = isLena
        ? AppTheme.receivable
        : (isDena ? AppTheme.payable : AppTheme.cardWhite);
    final fg = isSettled ? AppTheme.slate : Colors.white;
    final mutedFg = isSettled
        ? AppTheme.mutedText
        : Colors.white.withValues(alpha: 0.85);
    final avatarBg = isSettled
        ? AppTheme.offWhite
        : Colors.white.withValues(alpha: 0.2);
    final pillBg = isSettled
        ? AppTheme.offWhite
        : Colors.white.withValues(alpha: 0.2);
    final initial = contact.name.trim().isNotEmpty
        ? contact.name.trim()[0].toUpperCase()
        : '?';

    return Material(
      color: cardBg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        side: isSettled
            ? const BorderSide(color: AppTheme.border)
            : BorderSide.none,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute<void>(
            builder: (_) => ContactDetailScreen(
              contactId: contact.id,
              initialName: contact.name,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: avatarBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      contact.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${contact.entryCount} '
                      '${contact.entryCount == 1 ? 'entry' : 'entries'}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: mutedFg,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    formatPaise(balance.abs()),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: fg,
                    ),
                  ),
                  const SizedBox(height: 4),
                  StatusPill(
                    label: isLena
                        ? 'Lena'
                        : (isDena ? 'Dena' : 'Settled'),
                    icon: isLena
                        ? Icons.arrow_downward_rounded
                        : (isDena ? Icons.arrow_upward_rounded : null),
                    color: fg,
                    backgroundColor: pillBg,
                  ),
                ],
              ),
              IconButton(
                tooltip: 'Delete ${contact.name}',
                visualDensity: VisualDensity.compact,
                icon: Icon(Icons.delete_outline, size: 19, color: mutedFg),
                onPressed: () async {
                  final confirmed = await showDeleteConfirmDialog(
                    context,
                    title: 'Delete ${contact.name}?',
                    message:
                        'This deletes ${contact.name} and all linked Khata '
                        'entries.',
                    confirmLabel: 'Delete',
                  );
                  if (!confirmed || !context.mounted) return;
                  final messenger = ScaffoldMessenger.maybeOf(context);
                  try {
                    await ref
                        .read(ledgerRepositoryProvider)
                        .deleteContact(contact.id);
                    messenger?.showSnackBar(
                      SnackBar(content: Text('Deleted ${contact.name}.')),
                    );
                  } catch (_) {
                    messenger?.showSnackBar(
                      const SnackBar(
                        content: Text('Could not delete contact.'),
                      ),
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
