import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/intent_router.dart';
import '../../../core/database/app_database.dart';

class LedgerRepository {
  LedgerRepository(this._db);

  final AppDatabase _db;

  /// Writes the entry and its sync_queue record in one transaction.
  Future<void> add({
    required String contactName,
    required EntryType type,
    required int amountPaise,
    String? note,
  }) {
    final id = const Uuid().v4();
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      await _db
          .into(_db.ledgerEntries)
          .insert(
            LedgerEntriesCompanion.insert(
              id: id,
              contactName: contactName,
              entryType: type.name,
              amount: amountPaise,
              note: Value(note),
              txnDate: now,
            ),
          );
      await _db
          .into(_db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              targetTable: 'ledger_entries',
              recordId: id,
              operation: 'UPSERT',
              payloadJson: jsonEncode({
                'id': id,
                'contact_name': contactName,
                'entry_type': type.name,
                'amount': amountPaise,
                'note': note,
                'txn_date': now.toIso8601String(),
              }),
            ),
          );
    });
  }

  Stream<List<LedgerEntry>> watchAll() =>
      (_db.select(_db.ledgerEntries)
            ..where((e) => e.isDeleted.equals(false))
            ..orderBy([(e) => OrderingTerm.desc(e.txnDate)]))
          .watch();
}

final ledgerRepositoryProvider = Provider(
  (ref) => LedgerRepository(ref.watch(databaseProvider)),
);

final ledgerEntriesProvider = StreamProvider(
  (ref) => ref.watch(ledgerRepositoryProvider).watchAll(),
);
