import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../contacts/contact_name.dart';
import '../encryption/key_manager.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    DailyJournals,
    TasksReminders,
    Contacts,
    LedgerEntries,
    VaultDocuments,
    Decisions,
    SyncQueue,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) => m.createAll(),
    onUpgrade: (m, from, to) async {
      if (from < 2) {
        await m.createTable(contacts);
        await m.addColumn(ledgerEntries, ledgerEntries.contactId);
        await _backfillContacts();
      }
    },
  );

  /// Gives every existing ledger entry a contact row, one row per name.
  Future<void> _backfillContacts() async {
    final rows = await customSelect(
      'SELECT id, contact_name FROM ledger_entries',
    ).get();
    final byKey = <String, String>{};
    for (final row in rows) {
      final raw = row.read<String>('contact_name');
      final name = cleanContactName(raw);
      final key = contactKey(name);
      if (key.isEmpty) continue;
      var contactId = byKey[key];
      if (contactId == null) {
        contactId = const Uuid().v4();
        byKey[key] = contactId;
        await into(contacts).insert(
          ContactsCompanion.insert(
            id: contactId,
            name: name,
            normalizedName: key,
          ),
        );
      }
      await customStatement(
        'UPDATE ledger_entries SET contact_id = ? WHERE id = ?',
        [contactId, row.read<String>('id')],
      );
    }
  }
}

QueryExecutor _open() => LazyDatabase(() async {
  final dir = await getApplicationSupportDirectory();
  final key = await KeyManager().hexKey('db_key');
  return _encrypted(File(p.join(dir.path, 'plm.db')), key);
});

QueryExecutor _encrypted(File file, String hexKey) =>
    NativeDatabase.createInBackground(
      file,
      setup: (db) {
        // Fail loudly rather than silently writing an unencrypted file.
        if (db.select('PRAGMA cipher_version;').isEmpty) {
          throw StateError('SQLCipher missing: check hooks in pubspec.yaml');
        }
        db.execute('''PRAGMA key = "x'$hexKey'";''');
        db.select('SELECT count(*) FROM sqlite_master;');
      },
    );

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});
