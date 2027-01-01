import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/intent_router.dart';
import '../../../core/contacts/contact_name.dart';
import '../../../core/database/app_database.dart';

/// One contact with all of their ledger entries added together.
class ContactSummary {
  const ContactSummary({
    required this.id,
    required this.name,
    required this.lenaPaise,
    required this.denaPaise,
    required this.expensePaise,
    required this.entryCount,
  });

  final String id;
  final String name;

  /// Money the contact should give me.
  final int lenaPaise;

  /// Money I should give the contact.
  final int denaPaise;
  final int expensePaise;
  final int entryCount;

  /// Positive = lena (receivable), negative = dena (payable).
  int get balancePaise => lenaPaise - denaPaise;
  bool get isReceivable => balancePaise >= 0;
  int get netPaise => balancePaise.abs();
}

class LedgerRepository {
  LedgerRepository(this._db);

  final AppDatabase _db;

  /// Writes the entry and its sync_queue record in one transaction.
  Future<void> add({
    required String contactName,
    required EntryType type,
    required int amountPaise,
    String? note,
    DateTime? txnDate,
  }) {
    return _db.transaction(() async {
      final now = (txnDate ?? DateTime.now()).toUtc();
      final contact = await ensureContact(contactName);
      await _insertEntry(
        contact: contact,
        type: type,
        amountPaise: amountPaise,
        note: note,
        now: now,
      );
    });
  }

  /// Finds a contact by normalized name or creates one. Same spelling with
  /// different case/spaces gets the same ID.
  Future<Contact> ensureContact(String name) async {
    final display = cleanContactName(name).isEmpty
        ? 'Unknown'
        : cleanContactName(name);
    final key = contactKey(display);
    final existing = await (_db.select(_db.contacts)
          ..where(
            (c) => c.normalizedName.equals(key) & c.isDeleted.equals(false),
          )
          ..limit(1))
        .getSingleOrNull();
    if (existing != null) return existing;

    final deleted = await (_db.select(_db.contacts)
          ..where((c) => c.normalizedName.equals(key))
          ..limit(1))
        .getSingleOrNull();
    if (deleted != null) {
      final now = DateTime.now().toUtc();
      await (_db.update(_db.contacts)..where((c) => c.id.equals(deleted.id)))
          .write(
            ContactsCompanion(
              isDeleted: const Value(false),
              name: Value(display),
              updatedAt: Value(now),
              syncStatus: const Value('pending'),
            ),
          );
      return deleted.copyWith(
        isDeleted: false,
        name: display,
        updatedAt: now,
      );
    }

    final id = const Uuid().v4();
    await _db
        .into(_db.contacts)
        .insert(
          ContactsCompanion.insert(
            id: id,
            name: display,
            normalizedName: key,
          ),
        );
    return Contact(
      id: id,
      createdAt: DateTime.now().toUtc(),
      updatedAt: DateTime.now().toUtc(),
      isDeleted: false,
      syncStatus: 'pending',
      name: display,
      normalizedName: key,
    );
  }

  Future<void> _insertEntry({
    required Contact contact,
    required EntryType type,
    required int amountPaise,
    required DateTime now,
    String? note,
  }) async {
    final id = const Uuid().v4();
    await _db
        .into(_db.ledgerEntries)
        .insert(
          LedgerEntriesCompanion.insert(
            id: id,
            contactName: contact.name,
            contactId: Value(contact.id),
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
              'contact_name': contact.name,
              'contact_id': contact.id,
              'entry_type': type.name,
              'amount': amountPaise,
              'note': note,
              'txn_date': now.toIso8601String(),
            }),
          ),
        );
    await (_db.update(_db.contacts)..where((c) => c.id.equals(contact.id)))
        .write(ContactsCompanion(updatedAt: Value(now)));
  }

  /// Changes an entry's amount, type or note by hand.
  Future<void> updateEntry({
    required String id,
    required int amountPaise,
    required EntryType type,
    String? note,
  }) async {
    final existing = await (_db.select(_db.ledgerEntries)
          ..where((e) => e.id.equals(id)))
        .getSingleOrNull();
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await (_db.update(_db.ledgerEntries)..where((e) => e.id.equals(id)))
          .write(
            LedgerEntriesCompanion(
              amount: Value(amountPaise),
              entryType: Value(type.name),
              note: Value(note),
              updatedAt: Value(now),
              syncStatus: const Value('pending'),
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
                'contact_name': existing.contactName,
                'contact_id': existing.contactId,
                'entry_type': type.name,
                'amount': amountPaise,
                'note': note,
                'txn_date': existing.txnDate.toIso8601String(),
              }),
            ),
          );
    });
  }

  /// Soft-deletes a contact and all of its ledger entries in one transaction.
  Future<void> deleteContact(String contactId) async {
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      final entries = await (_db.select(_db.ledgerEntries)
            ..where(
              (e) =>
                  e.contactId.equals(contactId) & e.isDeleted.equals(false),
            ))
          .get();
      for (final entry in entries) {
        await (_db.update(_db.ledgerEntries)
              ..where((e) => e.id.equals(entry.id)))
            .write(
              LedgerEntriesCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(now),
                syncStatus: const Value('pending'),
              ),
            );
        await _db.into(_db.syncQueue).insert(
              SyncQueueCompanion.insert(
                targetTable: 'ledger_entries',
                recordId: entry.id,
                operation: 'DELETE',
                payloadJson: jsonEncode({'id': entry.id}),
              ),
            );
      }
      await (_db.update(_db.contacts)..where((c) => c.id.equals(contactId)))
          .write(
            ContactsCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(now),
              syncStatus: const Value('pending'),
            ),
          );
      await _db.into(_db.syncQueue).insert(
            SyncQueueCompanion.insert(
              targetTable: 'contacts',
              recordId: contactId,
              operation: 'DELETE',
              payloadJson: jsonEncode({'id': contactId}),
            ),
          );
    });
  }

  /// Soft-deletes every active contact and ledger entry in one transaction.
  Future<int> deleteAll() async {
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      final entries = await (_db.select(_db.ledgerEntries)
            ..where((e) => e.isDeleted.equals(false)))
          .get();
      for (final entry in entries) {
        await (_db.update(_db.ledgerEntries)
              ..where((e) => e.id.equals(entry.id)))
            .write(
              LedgerEntriesCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(now),
                syncStatus: const Value('pending'),
              ),
            );
        await _db.into(_db.syncQueue).insert(
              SyncQueueCompanion.insert(
                targetTable: 'ledger_entries',
                recordId: entry.id,
                operation: 'DELETE',
                payloadJson: jsonEncode({'id': entry.id}),
              ),
            );
      }
      final allContacts = await (_db.select(_db.contacts)
            ..where((c) => c.isDeleted.equals(false)))
          .get();
      for (final contact in allContacts) {
        await (_db.update(_db.contacts)..where((c) => c.id.equals(contact.id)))
            .write(
              ContactsCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(now),
                syncStatus: const Value('pending'),
              ),
            );
        await _db.into(_db.syncQueue).insert(
              SyncQueueCompanion.insert(
                targetTable: 'contacts',
                recordId: contact.id,
                operation: 'DELETE',
                payloadJson: jsonEncode({'id': contact.id}),
              ),
            );
      }
      return entries.length;
    });
  }

  /// Soft-deletes an entry and queues the delete for sync.
  Future<void> deleteEntry(String id) async {
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await (_db.update(_db.ledgerEntries)..where((e) => e.id.equals(id)))
          .write(
            LedgerEntriesCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(now),
              syncStatus: const Value('pending'),
            ),
          );
      await _db
          .into(_db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              targetTable: 'ledger_entries',
              recordId: id,
              operation: 'DELETE',
              payloadJson: jsonEncode({'id': id}),
            ),
          );
    });
  }

  /// Sets a contact's net balance directly by adding one adjustment entry.
  /// Positive target = they owe me (lena), negative = I owe them (dena).
  Future<void> setContactBalance({
    required String contactId,
    required int targetBalancePaise,
    String? note,
  }) async {
    await _db.transaction(() async {
      final contact = await (_db.select(_db.contacts)
            ..where((c) => c.id.equals(contactId)))
          .getSingleOrNull();
      if (contact == null) return;

      final entries = await (_db.select(_db.ledgerEntries)
            ..where(
              (e) =>
                  e.contactId.equals(contactId) & e.isDeleted.equals(false),
            ))
          .get();
      var current = 0;
      for (final e in entries) {
        if (e.entryType == EntryType.lena.name) current += e.amount;
        if (e.entryType == EntryType.dena.name) current -= e.amount;
      }
      final delta = targetBalancePaise - current;
      if (delta == 0) return;

      final type = delta > 0 ? EntryType.lena : EntryType.dena;
      final amount = delta.abs();
      await _insertEntry(
        contact: contact,
        type: type,
        amountPaise: amount,
        note: note ?? 'Manual adjustment',
        now: DateTime.now().toUtc(),
      );
    });
  }

  Stream<List<LedgerEntry>> watchAll() =>
      (_db.select(_db.ledgerEntries)
            ..where((e) => e.isDeleted.equals(false))
            ..orderBy([(e) => OrderingTerm.desc(e.txnDate)]))
          .watch();

  Stream<List<LedgerEntry>> watchForContact(String contactId) =>
      (_db.select(_db.ledgerEntries)
            ..where(
              (e) =>
                  e.contactId.equals(contactId) & e.isDeleted.equals(false),
            )
            ..orderBy([(e) => OrderingTerm.desc(e.txnDate)]))
          .watch();

  /// One row per contact with lena/dena/expense totals, so two entries for
  /// "Ramesh" show under one contact.
  Stream<List<ContactSummary>> watchSummaries() => _db
      .customSelect(
        '''
        SELECT c.id AS id, c.name AS name,
          COALESCE(SUM(CASE WHEN e.entry_type = 'lena' THEN e.amount ELSE 0 END), 0) AS lena,
          COALESCE(SUM(CASE WHEN e.entry_type = 'dena' THEN e.amount ELSE 0 END), 0) AS dena,
          COALESCE(SUM(CASE WHEN e.entry_type = 'expense' THEN e.amount ELSE 0 END), 0) AS expense,
          COUNT(e.id) AS entry_count
        FROM contacts c
        LEFT JOIN ledger_entries e
          ON e.contact_id = c.id AND e.is_deleted = 0
        WHERE c.is_deleted = 0
        GROUP BY c.id
        ORDER BY c.updated_at DESC
        ''',
        readsFrom: {_db.contacts, _db.ledgerEntries},
      )
      .watch()
      .map(
        (rows) => [
          for (final row in rows)
            ContactSummary(
              id: row.read<String>('id'),
              name: row.read<String>('name'),
              lenaPaise: row.read<int>('lena'),
              denaPaise: row.read<int>('dena'),
              expensePaise: row.read<int>('expense'),
              entryCount: row.read<int>('entry_count'),
            ),
        ],
      );

  Stream<Contact?> watchContact(String contactId) => (_db.select(
    _db.contacts,
  )..where((c) => c.id.equals(contactId))).watchSingleOrNull();
}

final ledgerRepositoryProvider = Provider(
  (ref) => LedgerRepository(ref.watch(databaseProvider)),
);

final ledgerEntriesProvider = StreamProvider(
  (ref) => ref.watch(ledgerRepositoryProvider).watchAll(),
);

final contactSummariesProvider = StreamProvider(
  (ref) => ref.watch(ledgerRepositoryProvider).watchSummaries(),
);

final contactEntriesProvider = StreamProvider.family(
  (ref, String contactId) =>
      ref.watch(ledgerRepositoryProvider).watchForContact(contactId),
);

final contactProvider = StreamProvider.family(
  (ref, String contactId) =>
      ref.watch(ledgerRepositoryProvider).watchContact(contactId),
);
