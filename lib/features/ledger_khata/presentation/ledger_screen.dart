import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/money/money.dart';
import '../../../shared/theme/app_theme.dart';
import '../data/ledger_repository.dart';

class LedgerScreen extends ConsumerWidget {
  const LedgerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Khata')),
      body: ref
          .watch(ledgerEntriesProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Database error: $e')),
            data: (entries) => entries.isEmpty
                ? const Center(child: Text('No entries. Tap the mic.'))
                : ListView(
                    children: [
                      for (final e in entries)
                        ListTile(
                          title: Text(e.contactName),
                          subtitle: Text('${e.entryType} · ${e.note ?? ''}'),
                          trailing: Text(
                            formatPaise(e.amount),
                            style: TextStyle(
                              fontSize: 16,
                              color: e.entryType == 'lena'
                                  ? AppTheme.receivable
                                  : AppTheme.payable,
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
    );
  }
}
