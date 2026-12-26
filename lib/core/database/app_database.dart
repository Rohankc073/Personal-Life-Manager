import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../encryption/key_manager.dart';
import 'tables.dart';

part 'app_database.g.dart';

@DriftDatabase(
  tables: [
    DailyJournals,
    TasksReminders,
    LedgerEntries,
    VaultDocuments,
    Decisions,
    SyncQueue,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase([QueryExecutor? executor]) : super(executor ?? _open());

  @override
  int get schemaVersion => 1;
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
