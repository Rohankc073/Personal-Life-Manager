import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class JournalRepository {
  JournalRepository(this._db);

  final AppDatabase _db;

  Future<String> add({
    required String transcript,
    String? audioPath,
    DateTime? entryDate,
  }) async {
    final id = const Uuid().v4();
    final now = DateTime.now().toUtc();
    final date = entryDate ?? DateTime.now();
    final day =
        '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
    await _db.transaction(() async {
      await _db
          .into(_db.dailyJournals)
          .insert(
            DailyJournalsCompanion.insert(
              id: id,
              entryDate: day,
              audioPath: Value(audioPath),
              rawTranscript: Value(transcript.trim()),
            ),
          );
      await _db
          .into(_db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              targetTable: 'daily_journals',
              recordId: id,
              operation: 'UPSERT',
              payloadJson: jsonEncode({
                'id': id,
                'entry_date': day,
                'audio_path': audioPath,
                'raw_transcript': transcript.trim(),
                'created_at': now.toIso8601String(),
              }),
            ),
          );
    });
    return id;
  }

  Future<void> updateTranscript(String id, String transcript) async {
    final now = DateTime.now().toUtc();
    await (_db.update(_db.dailyJournals)..where((j) => j.id.equals(id))).write(
      DailyJournalsCompanion(
        rawTranscript: Value(transcript.trim()),
        updatedAt: Value(now),
        syncStatus: const Value('pending'),
      ),
    );
  }

  Stream<List<DailyJournal>> watchRecent({int limit = 100}) =>
      (_db.select(_db.dailyJournals)
            ..where((j) => j.isDeleted.equals(false))
            ..orderBy([(j) => OrderingTerm.desc(j.createdAt)])
            ..limit(limit))
          .watch();
}

final journalRepositoryProvider = Provider(
  (ref) => JournalRepository(ref.watch(databaseProvider)),
);

final journalEntriesProvider = StreamProvider(
  (ref) => ref.watch(journalRepositoryProvider).watchRecent(),
);
