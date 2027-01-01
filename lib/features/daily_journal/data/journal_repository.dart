import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../../core/money/money.dart';
import '../../reminders/data/reminder_repository.dart';
import '../domain/journal_insights_calculator.dart';
import '../domain/journal_models.dart';

/// Result of an atomic same-day journal upsert and To-Do reconciliation.
class JournalUpsertResult {
  const JournalUpsertResult({
    required this.journalId,
    required this.wasMerged,
    required this.addedTasks,
    required this.removedTasks,
    required this.keptTasks,
  });

  final String journalId;
  final bool wasMerged;
  final List<TasksReminder> addedTasks;
  final List<TasksReminder> removedTasks;
  final List<TasksReminder> keptTasks;
}

class JournalRepository {
  JournalRepository(this._db);

  final AppDatabase _db;

  Future<String> add({
    required String transcript,
    String? audioPath,
    DateTime? entryDate,
  }) async {
    final res = await upsertDayWithPlans(
      JournalExtraction(rawTranscript: transcript.trim()),
      audioPath: audioPath,
      entryDate: entryDate,
    );
    return res.journalId;
  }

  /// Atomically creates or merges a single journal card for [entryDate] and
  /// reconciles its linked `tasks_reminders` rows (`sourceType == 'journal'`).
  ///
  /// - When [replaceExisting] is `false` (adding another reflection the same
  ///   day), transcripts are appended, events/wins/plans are merged and
  ///   deduplicated, and mood/energy update to the latest non-null values.
  /// - When [replaceExisting] is `true` (editing the day's card), the edited
  ///   values replace the stored fields and removed plans are soft-deleted.
  Future<JournalUpsertResult> upsertDayWithPlans(
    JournalExtraction extraction, {
    String? audioPath,
    DateTime? entryDate,
    DateTime? planDueAt,
    bool replaceExisting = false,
  }) async {
    final baseDate = (entryDate ?? DateTime.now()).toLocal();
    final dayKey = formatJournalDate(baseDate);
    final now = DateTime.now().toUtc();
    final dueUtc = (planDueAt ??
            DateTime(baseDate.year, baseDate.month, baseDate.day, 8).add(
              const Duration(days: 1),
            ))
        .toUtc();

    return _db.transaction(() async {
      final existingRows = await (_db.select(_db.dailyJournals)
            ..where(
              (j) => j.isDeleted.equals(false) & j.entryDate.equals(dayKey),
            )
            ..orderBy([(j) => OrderingTerm.asc(j.createdAt)]))
          .get();

      final addedTasks = <TasksReminder>[];
      final removedTasks = <TasksReminder>[];
      final keptTasks = <TasksReminder>[];

      String journalId;
      JournalExtraction finalExtraction;
      final wasMerged = existingRows.isNotEmpty;

      if (!wasMerged) {
        journalId = const Uuid().v4();
        finalExtraction = JournalExtraction(
          rawTranscript: extraction.rawTranscript.trim(),
          events: _dedupe(extraction.events),
          goodDeeds: _dedupe(extraction.goodDeeds),
          mood: extraction.mood,
          energyScore: extraction.energyScore,
          nextDayPlan: _dedupe(extraction.nextDayPlan),
          usedLlm: extraction.usedLlm,
        );

        final eventsJson = JournalExtraction.encodeStringList(
          finalExtraction.events,
        );
        final deedsJson = JournalExtraction.encodeStringList(
          finalExtraction.goodDeeds,
        );
        final planJson = JournalExtraction.encodeStringList(
          finalExtraction.nextDayPlan,
        );

        await _db.into(_db.dailyJournals).insert(
              DailyJournalsCompanion.insert(
                id: journalId,
                entryDate: dayKey,
                audioPath: Value(audioPath),
                rawTranscript: Value(finalExtraction.rawTranscript),
                summaryEvents: Value(eventsJson),
                goodDeedsJson: Value(deedsJson),
                moodTag: Value(finalExtraction.mood?.name),
                energyScore: Value(finalExtraction.energyScore),
                nextDayPlanJson: Value(planJson),
              ),
            );
        await _enqueueJournal(
          id: journalId,
          dayKey: dayKey,
          audioPath: audioPath,
          extraction: finalExtraction,
          now: now,
          operation: 'UPSERT',
        );
      } else {
        final canonical = existingRows.first;
        journalId = canonical.id;

        if (replaceExisting) {
          finalExtraction = JournalExtraction(
            rawTranscript: extraction.rawTranscript.trim(),
            events: _dedupe(extraction.events),
            goodDeeds: _dedupe(extraction.goodDeeds),
            mood: extraction.mood,
            energyScore: extraction.energyScore,
            nextDayPlan: _dedupe(extraction.nextDayPlan),
            usedLlm: extraction.usedLlm,
          );
        } else {
          // Fold any duplicate same-day rows (from older app versions) too.
          final combinedTranscripts = <String>[];
          final combinedEvents = <String>[];
          final combinedDeeds = <String>[];
          final combinedPlans = <String>[];
          JournalMood? mergedMood;
          int? mergedEnergy;

          for (final row in existingRows) {
            final t = row.rawTranscript?.trim() ?? '';
            if (t.isNotEmpty) combinedTranscripts.add(t);
            combinedEvents.addAll(
              JournalExtraction.decodeStringList(row.summaryEvents),
            );
            combinedDeeds.addAll(
              JournalExtraction.decodeStringList(row.goodDeedsJson),
            );
            combinedPlans.addAll(
              JournalExtraction.decodeStringList(row.nextDayPlanJson),
            );
            mergedMood = JournalMoodX.fromRaw(row.moodTag) ?? mergedMood;
            mergedEnergy = row.energyScore ?? mergedEnergy;
          }

          final incoming = extraction.rawTranscript.trim();
          if (incoming.isNotEmpty &&
              !combinedTranscripts.any(
                (t) => normalizeJournalItemKey(t) == normalizeJournalItemKey(incoming),
              )) {
            combinedTranscripts.add(incoming);
          }
          combinedEvents.addAll(extraction.events);
          combinedDeeds.addAll(extraction.goodDeeds);
          combinedPlans.addAll(extraction.nextDayPlan);

          finalExtraction = JournalExtraction(
            rawTranscript: combinedTranscripts.join('\n\n'),
            events: _dedupe(combinedEvents),
            goodDeeds: _dedupe(combinedDeeds),
            mood: extraction.mood ?? mergedMood,
            energyScore: extraction.energyScore ?? mergedEnergy,
            nextDayPlan: _dedupe(combinedPlans),
            usedLlm: extraction.usedLlm,
          );
        }

        final eventsJson = JournalExtraction.encodeStringList(
          finalExtraction.events,
        );
        final deedsJson = JournalExtraction.encodeStringList(
          finalExtraction.goodDeeds,
        );
        final planJson = JournalExtraction.encodeStringList(
          finalExtraction.nextDayPlan,
        );

        await (_db.update(_db.dailyJournals)
              ..where((j) => j.id.equals(journalId)))
            .write(
              DailyJournalsCompanion(
                audioPath: audioPath != null
                    ? Value(audioPath)
                    : const Value.absent(),
                rawTranscript: Value(finalExtraction.rawTranscript),
                summaryEvents: Value(eventsJson),
                goodDeedsJson: Value(deedsJson),
                moodTag: Value(finalExtraction.mood?.name),
                energyScore: Value(finalExtraction.energyScore),
                nextDayPlanJson: Value(planJson),
                updatedAt: Value(now),
                syncStatus: const Value('pending'),
              ),
            );
        await _enqueueJournal(
          id: journalId,
          dayKey: dayKey,
          audioPath: audioPath ?? canonical.audioPath,
          extraction: finalExtraction,
          now: now,
          operation: 'UPSERT',
        );

        // Re-link and soft-delete any legacy extra rows for the same day.
        for (final extra in existingRows.skip(1)) {
          await (_db.update(_db.tasksReminders)
                ..where((t) => t.sourceId.equals(extra.id)))
              .write(TasksRemindersCompanion(sourceId: Value(journalId)));
          await (_db.update(_db.dailyJournals)
                ..where((j) => j.id.equals(extra.id)))
              .write(
                DailyJournalsCompanion(
                  isDeleted: const Value(true),
                  updatedAt: Value(now),
                  syncStatus: const Value('pending'),
                ),
              );
          await _db.into(_db.syncQueue).insert(
                SyncQueueCompanion.insert(
                  targetTable: 'daily_journals',
                  recordId: extra.id,
                  operation: 'DELETE',
                  payloadJson: jsonEncode({'id': extra.id}),
                ),
              );
        }
      }

      // Reconcile linked next-day To-Do cards atomically.
      final existingTasks = await (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) &
                  t.sourceType.equals('journal') &
                  t.sourceId.equals(journalId),
            ))
          .get();

      final existingByKey = <String, TasksReminder>{};
      for (final task in existingTasks) {
        final key = normalizeJournalItemKey(task.title);
        if (key.isEmpty || existingByKey.containsKey(key)) {
          // Soft-delete duplicate legacy task rows.
          await _softDeleteTask(task, now);
          removedTasks.add(task);
        } else {
          existingByKey[key] = task;
        }
      }

      final desiredKeys = <String>{};
      for (final item in finalExtraction.nextDayPlan) {
        final title = item.trim();
        final key = normalizeJournalItemKey(title);
        if (title.isEmpty || key.isEmpty || !desiredKeys.add(key)) continue;

        final existingTask = existingByKey[key];
        if (existingTask != null) {
          keptTasks.add(existingTask);
          continue;
        }

        final taskId = const Uuid().v4();
        final alarmId = reminderAlarmId(taskId);
        final task = TasksReminder(
          id: taskId,
          createdAt: now,
          updatedAt: now,
          isDeleted: false,
          syncStatus: 'pending',
          title: title,
          sourceType: 'journal',
          sourceId: journalId,
          dueAt: dueUtc,
          repeatRule: null,
          isCompleted: false,
          alarmId: alarmId,
        );
        await _db.into(_db.tasksReminders).insert(
              TasksRemindersCompanion.insert(
                id: taskId,
                title: title,
                sourceType: 'journal',
                sourceId: Value(journalId),
                dueAt: dueUtc,
                alarmId: Value(alarmId),
              ),
            );
        await _db.into(_db.syncQueue).insert(
              SyncQueueCompanion.insert(
                targetTable: 'tasks_reminders',
                recordId: taskId,
                operation: 'UPSERT',
                payloadJson: jsonEncode({
                  'id': taskId,
                  'title': title,
                  'source_type': 'journal',
                  'source_id': journalId,
                  'due_at': dueUtc.toIso8601String(),
                  'repeat_rule': null,
                  'is_completed': false,
                  'alarm_id': alarmId,
                }),
              ),
            );
        addedTasks.add(task);
      }

      // Soft-delete any previously linked task removed during edit.
      if (replaceExisting) {
        for (final entry in existingByKey.entries) {
          if (!desiredKeys.contains(entry.key)) {
            await _softDeleteTask(entry.value, now);
            removedTasks.add(entry.value);
          }
        }
      }

      return JournalUpsertResult(
        journalId: journalId,
        wasMerged: wasMerged,
        addedTasks: addedTasks,
        removedTasks: removedTasks,
        keptTasks: keptTasks,
      );
    });
  }

  /// Soft-deletes a journal entry and all linked `sourceType: 'journal'` tasks
  /// in one transaction. Returns deleted tasks so alarms can be cancelled.
  Future<List<TasksReminder>> deleteWithLinkedTasks(String id) async {
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      final tasks = await (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) &
                  t.sourceType.equals('journal') &
                  t.sourceId.equals(id),
            ))
          .get();
      for (final task in tasks) {
        await _softDeleteTask(task, now);
      }
      await (_db.update(_db.dailyJournals)..where((j) => j.id.equals(id)))
          .write(
            DailyJournalsCompanion(
              isDeleted: const Value(true),
              updatedAt: Value(now),
              syncStatus: const Value('pending'),
            ),
          );
      await _db.into(_db.syncQueue).insert(
            SyncQueueCompanion.insert(
              targetTable: 'daily_journals',
              recordId: id,
              operation: 'DELETE',
              payloadJson: jsonEncode({'id': id}),
            ),
          );
      return tasks;
    });
  }

  /// Soft-deletes all active journals and all linked `sourceType: 'journal'`
  /// tasks in one transaction. Returns deleted tasks for notification cleanup.
  Future<List<TasksReminder>> deleteAllWithLinkedTasks() async {
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      final tasks = await (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) & t.sourceType.equals('journal'),
            ))
          .get();
      for (final task in tasks) {
        await _softDeleteTask(task, now);
      }
      final journals = await (_db.select(_db.dailyJournals)
            ..where((j) => j.isDeleted.equals(false)))
          .get();
      for (final journal in journals) {
        await (_db.update(_db.dailyJournals)
              ..where((j) => j.id.equals(journal.id)))
            .write(
              DailyJournalsCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(now),
                syncStatus: const Value('pending'),
              ),
            );
        await _db.into(_db.syncQueue).insert(
              SyncQueueCompanion.insert(
                targetTable: 'daily_journals',
                recordId: journal.id,
                operation: 'DELETE',
                payloadJson: jsonEncode({'id': journal.id}),
              ),
            );
      }
      return tasks;
    });
  }

  Future<DailyJournal?> getById(String id) => (_db.select(_db.dailyJournals)
        ..where((j) => j.id.equals(id) & j.isDeleted.equals(false)))
      .getSingleOrNull();

  Future<void> updateTranscript(String id, String transcript) async {
    final existing = await getById(id);
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await (_db.update(_db.dailyJournals)..where((j) => j.id.equals(id)))
          .write(
            DailyJournalsCompanion(
              rawTranscript: Value(transcript.trim()),
              updatedAt: Value(now),
              syncStatus: const Value('pending'),
            ),
          );
      await _enqueueJournal(
        id: id,
        dayKey: existing.entryDate,
        audioPath: existing.audioPath,
        extraction: JournalExtraction(
          rawTranscript: transcript.trim(),
          events: JournalExtraction.decodeStringList(existing.summaryEvents),
          goodDeeds: JournalExtraction.decodeStringList(existing.goodDeedsJson),
          mood: JournalMoodX.fromRaw(existing.moodTag),
          energyScore: existing.energyScore,
          nextDayPlan: JournalExtraction.decodeStringList(
            existing.nextDayPlanJson,
          ),
        ),
        now: now,
        operation: 'UPSERT',
      );
    });
  }

  // ---- Date-scoped SQL streams (no full-table scans in Dart) ----

  Stream<List<DailyJournal>> watchAllActive() => (_db.select(_db.dailyJournals)
        ..where((j) => j.isDeleted.equals(false))
        ..orderBy([
          (j) => OrderingTerm.desc(j.entryDate),
          (j) => OrderingTerm.desc(j.updatedAt),
        ]))
      .watch();

  Stream<List<DailyJournal>> watchJournalsForDay(DateTime day) {
    final dayKey = formatJournalDate(day);
    return (_db.select(_db.dailyJournals)
          ..where(
            (j) => j.isDeleted.equals(false) & j.entryDate.equals(dayKey),
          )
          ..orderBy([(j) => OrderingTerm.asc(j.createdAt)]))
        .watch();
  }

  Stream<List<TasksReminder>> watchJournalTasks() =>
      (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) & t.sourceType.equals('journal'),
            )
            ..orderBy([
              (t) => OrderingTerm.asc(t.isCompleted),
              (t) => OrderingTerm.asc(t.dueAt),
            ]))
          .watch();

  Stream<List<TasksReminder>> watchJournalTasksForDay(DateTime day) {
    final (:startUtc, :endUtc) = _dayBoundsUtc(day);
    return (_db.select(_db.tasksReminders)
          ..where(
            (t) =>
                t.isDeleted.equals(false) &
                t.sourceType.equals('journal') &
                t.dueAt.isBiggerOrEqualValue(startUtc) &
                t.dueAt.isSmallerThanValue(endUtc),
          ))
        .watch();
  }

  Stream<List<LedgerEntry>> watchLedgerForDay(DateTime day) {
    final (:startUtc, :endUtc) = _dayBoundsUtc(day);
    return (_db.select(_db.ledgerEntries)
          ..where(
            (e) =>
                e.isDeleted.equals(false) &
                e.txnDate.isBiggerOrEqualValue(startUtc) &
                e.txnDate.isSmallerThanValue(endUtc),
          ))
        .watch();
  }

  Stream<List<VaultDocument>> watchVaultDocsForDay(DateTime day) {
    final (:startUtc, :endUtc) = _dayBoundsUtc(day);
    return (_db.select(_db.vaultDocuments)
          ..where(
            (d) =>
                d.isDeleted.equals(false) &
                d.createdAt.isBiggerOrEqualValue(startUtc) &
                d.createdAt.isSmallerThanValue(endUtc),
          ))
        .watch();
  }

  Stream<List<Decision>> watchDecisionsForDay(DateTime day) {
    final (:startUtc, :endUtc) = _dayBoundsUtc(day);
    return (_db.select(_db.decisions)
          ..where(
            (d) =>
                d.isDeleted.equals(false) &
                d.createdAt.isBiggerOrEqualValue(startUtc) &
                d.createdAt.isSmallerThanValue(endUtc),
          ))
        .watch();
  }

  static ({DateTime startUtc, DateTime endUtc}) _dayBoundsUtc(DateTime day) {
    final local = day.toLocal();
    final startLocal = DateTime(local.year, local.month, local.day);
    final endLocal = startLocal.add(const Duration(days: 1));
    return (startUtc: startLocal.toUtc(), endUtc: endLocal.toUtc());
  }

  /// Builds the unified chronological feed for a single local calendar day.
  static List<TimelineItem> buildTimelineForDay({
    required DateTime day,
    required List<DailyJournal> journals,
    required List<LedgerEntry> ledgerEntries,
    required List<VaultDocument> vaultDocs,
    required List<Decision> decisions,
    required List<TasksReminder> journalTasks,
  }) {
    final targetKey = formatJournalDate(day);
    final items = <TimelineItem>[];

    for (final j in journals) {
      if (j.isDeleted || j.entryDate != targetKey) continue;
      items.add(
        TimelineItem(
          id: 'journal_${j.id}',
          rawId: j.id,
          type: TimelineItemType.journal,
          timestamp: j.updatedAt.toLocal(),
          title: j.rawTranscript?.trim().isNotEmpty == true
              ? j.rawTranscript!.trim()
              : 'Voice note waiting for transcription',
          mood: JournalMoodX.fromRaw(j.moodTag),
          energyScore: j.energyScore,
          events: JournalExtraction.decodeStringList(j.summaryEvents),
          goodDeeds: JournalExtraction.decodeStringList(j.goodDeedsJson),
          nextDayPlan: JournalExtraction.decodeStringList(j.nextDayPlanJson),
        ),
      );
    }

    for (final e in ledgerEntries) {
      if (e.isDeleted || formatJournalDate(e.txnDate) != targetKey) continue;
      final dirLabel = switch (e.entryType) {
        'lena' => 'Lena',
        'dena' => 'Dena',
        _ => 'Expense',
      };
      items.add(
        TimelineItem(
          id: 'ledger_${e.id}',
          rawId: e.id,
          type: TimelineItemType.expense,
          timestamp: e.txnDate.toLocal(),
          title: '$dirLabel · ${e.contactName}',
          subtitle: [
            formatPaise(e.amount),
            if (e.note != null && e.note!.trim().isNotEmpty) e.note!.trim(),
          ].join(' — '),
          amountPaise: e.amount,
        ),
      );
    }

    for (final d in vaultDocs) {
      if (d.isDeleted || formatJournalDate(d.createdAt) != targetKey) continue;
      items.add(
        TimelineItem(
          id: 'vault_${d.id}',
          rawId: d.id,
          type: TimelineItemType.bill,
          timestamp: d.createdAt.toLocal(),
          title: d.title,
          subtitle: d.docType,
        ),
      );
    }

    for (final dec in decisions) {
      if (dec.isDeleted || formatJournalDate(dec.createdAt) != targetKey) {
        continue;
      }
      items.add(
        TimelineItem(
          id: 'decision_${dec.id}',
          rawId: dec.id,
          type: TimelineItemType.decision,
          timestamp: dec.createdAt.toLocal(),
          title: dec.title,
          subtitle: dec.dilemmaText,
        ),
      );
    }

    for (final t in journalTasks) {
      if (t.isDeleted ||
          t.sourceType != 'journal' ||
          formatJournalDate(t.dueAt) != targetKey) {
        continue;
      }
      items.add(
        TimelineItem(
          id: 'todo_${t.id}',
          rawId: t.id,
          type: TimelineItemType.todo,
          timestamp: t.dueAt.toLocal(),
          title: t.title,
          subtitle: t.isCompleted ? 'Completed' : 'Next-day plan',
          isCompleted: t.isCompleted,
        ),
      );
    }

    items.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    return items;
  }

  Future<void> _softDeleteTask(TasksReminder task, DateTime now) async {
    await (_db.update(_db.tasksReminders)..where((t) => t.id.equals(task.id)))
        .write(
          TasksRemindersCompanion(
            isDeleted: const Value(true),
            updatedAt: Value(now),
            syncStatus: const Value('pending'),
          ),
        );
    await _db.into(_db.syncQueue).insert(
          SyncQueueCompanion.insert(
            targetTable: 'tasks_reminders',
            recordId: task.id,
            operation: 'DELETE',
            payloadJson: jsonEncode({'id': task.id}),
          ),
        );
  }

  Future<void> _enqueueJournal({
    required String id,
    required String dayKey,
    required String? audioPath,
    required JournalExtraction extraction,
    required DateTime now,
    required String operation,
  }) async {
    await _db.into(_db.syncQueue).insert(
          SyncQueueCompanion.insert(
            targetTable: 'daily_journals',
            recordId: id,
            operation: operation,
            payloadJson: jsonEncode({
              'id': id,
              'entry_date': dayKey,
              'audio_path': audioPath,
              'raw_transcript': extraction.rawTranscript,
              'summary_events': JournalExtraction.encodeStringList(
                extraction.events,
              ),
              'good_deeds_json': JournalExtraction.encodeStringList(
                extraction.goodDeeds,
              ),
              'mood_tag': extraction.mood?.name,
              'energy_score': extraction.energyScore,
              'next_day_plan_json': JournalExtraction.encodeStringList(
                extraction.nextDayPlan,
              ),
              'updated_at': now.toIso8601String(),
            }),
          ),
        );
  }

  static List<String> _dedupe(List<String> items) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in items) {
      final clean = item.trim();
      final key = normalizeJournalItemKey(clean);
      if (clean.isEmpty || key.isEmpty || !seen.add(key)) continue;
      out.add(clean);
    }
    return out;
  }
}

final journalRepositoryProvider = Provider(
  (ref) => JournalRepository(ref.watch(databaseProvider)),
);

final journalEntriesProvider = StreamProvider(
  (ref) => ref.watch(journalRepositoryProvider).watchAllActive(),
);

final journalTasksProvider = StreamProvider(
  (ref) => ref.watch(journalRepositoryProvider).watchJournalTasks(),
);

final _dayJournalsProvider = StreamProvider.family<List<DailyJournal>, DateTime>(
  (ref, day) => ref.watch(journalRepositoryProvider).watchJournalsForDay(day),
);

final _dayLedgerProvider = StreamProvider.family<List<LedgerEntry>, DateTime>(
  (ref, day) => ref.watch(journalRepositoryProvider).watchLedgerForDay(day),
);

final _dayVaultProvider = StreamProvider.family<List<VaultDocument>, DateTime>(
  (ref, day) => ref.watch(journalRepositoryProvider).watchVaultDocsForDay(day),
);

final _dayDecisionsProvider = StreamProvider.family<List<Decision>, DateTime>(
  (ref, day) => ref.watch(journalRepositoryProvider).watchDecisionsForDay(day),
);

final _dayTasksProvider = StreamProvider.family<List<TasksReminder>, DateTime>(
  (ref, day) =>
      ref.watch(journalRepositoryProvider).watchJournalTasksForDay(day),
);

final selectedJournalDayProvider =
    NotifierProvider<_SelectedJournalDayNotifier, DateTime>(
      _SelectedJournalDayNotifier.new,
    );

class _SelectedJournalDayNotifier extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  void setDay(DateTime day) => state = DateTime(day.year, day.month, day.day);
  void previousDay() => state = state.subtract(const Duration(days: 1));
  void nextDay() => state = state.add(const Duration(days: 1));
}

/// Explicitly surfaces loading, error, and data states across all day queries.
final unifiedTimelineProvider = Provider<AsyncValue<List<TimelineItem>>>((ref) {
  final day = ref.watch(selectedJournalDayProvider);
  final journals = ref.watch(_dayJournalsProvider(day));
  final ledger = ref.watch(_dayLedgerProvider(day));
  final vault = ref.watch(_dayVaultProvider(day));
  final decisions = ref.watch(_dayDecisionsProvider(day));
  final tasks = ref.watch(_dayTasksProvider(day));

  for (final a in [journals, ledger, vault, decisions, tasks]) {
    if (a.hasError) {
      return AsyncError(a.error!, a.stackTrace ?? StackTrace.current);
    }
  }
  if (journals.isLoading ||
      ledger.isLoading ||
      vault.isLoading ||
      decisions.isLoading ||
      tasks.isLoading) {
    return const AsyncLoading();
  }

  return AsyncData(
    JournalRepository.buildTimelineForDay(
      day: day,
      journals: journals.value ?? const [],
      ledgerEntries: ledger.value ?? const [],
      vaultDocs: vault.value ?? const [],
      decisions: decisions.value ?? const [],
      journalTasks: tasks.value ?? const [],
    ),
  );
});

final journalInsightsProvider = Provider.family<AsyncValue<JournalInsights>, int>((
  ref,
  periodDays,
) {
  final journals = ref.watch(journalEntriesProvider);
  final tasks = ref.watch(journalTasksProvider);

  if (journals.hasError) {
    return AsyncError(
      journals.error!,
      journals.stackTrace ?? StackTrace.current,
    );
  }
  if (tasks.hasError) {
    return AsyncError(tasks.error!, tasks.stackTrace ?? StackTrace.current);
  }
  if (journals.isLoading || tasks.isLoading) return const AsyncLoading();

  return AsyncData(
    JournalInsightsCalculator.compute(
      journals: journals.value ?? const [],
      journalTasks: tasks.value ?? const [],
      periodDays: periodDays,
    ),
  );
});
