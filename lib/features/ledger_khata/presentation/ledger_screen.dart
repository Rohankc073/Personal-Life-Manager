import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/capture_sheet.dart';
import '../data/ledger_repository.dart';
import 'contact_detail_screen.dart';

class LedgerScreen extends ConsumerWidget {
  const LedgerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Khata')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Say a khata entry',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Example: Ramesh ko 500 diya. Speak or type in Hindi, '
                      'Hinglish or English.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => showCaptureSheet(context),
                      icon: const Icon(Icons.mic),
                      label: const Text('Speak an entry'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: ref
                .watch(contactSummariesProvider)
                .when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (e, _) => Center(child: Text('Database error: $e')),
                  data: (contacts) => contacts.isEmpty
                      ? const Center(child: Text('No entries yet. Tap the mic.'))
                      : ListView.separated(
                          itemCount: contacts.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final c = contacts[index];
                            final balance = c.balancePaise;
                            return ListTile(
                              title: Text(c.name),
                              subtitle: Text(
                                '${c.entryCount} '
                                '${c.entryCount == 1 ? 'entry' : 'entries'}',
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    formatPaise(balance.abs()),
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: balance >= 0
                                          ? AppTheme.receivable
                                          : AppTheme.payable,
                                    ),
                                  ),
                                  Text(
                                    balance > 0
                                        ? 'Lena'
                                        : balance < 0
                                        ? 'Dena'
                                        : 'Settled',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: balance >= 0
                                          ? AppTheme.receivable
                                          : AppTheme.payable,
                                    ),
                                  ),
                                ],
                              ),
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => ContactDetailScreen(
                                    contactId: c.id,
                                    initialName: c.name,
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                ),
          ),
        ],
      ),
    );
  }
}
