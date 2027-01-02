import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';
import '../../reminders/data/reminder_repository.dart';
import '../domain/decision_models.dart';

/// Result of saving a decision alongside its optional review check-in task.
class DecisionSaveResult {
  const DecisionSaveResult({
    required this.decisionId,
    required this.savedDraft,
    this.scheduledTask,
    this.removedTasks = const [],
  });

  final String decisionId;
  final DecisionDraft savedDraft;
  final TasksReminder? scheduledTask;
  final List<TasksReminder> removedTasks;
}

class DecisionRepository {
  DecisionRepository(this._db);

  final AppDatabase _db;

  /// Converts a persisted Drift [Decision] row into a [DecisionDraft].
  static DecisionDraft toDraft(Decision row) {
    final meta = DecisionMetadata.fromJsonString(row.blindSpotsJson);
    final options = DecisionDraft.decodeOptions(row.optionsJson);
    final weights = DecisionDraft.decodeWeights(row.criteriaWeightsJson);
    final scores = DecisionDraft.decodeScores(row.scoresMatrixJson);
    return DecisionDraft(
      id: row.id,
      title: row.title,
      dilemmaText: row.dilemmaText,
      options: options,
      weights: weights.isEmpty ? DecisionDraft.defaultWeights() : weights,
      scores: scores,
      horizon: DecisionHorizon(
        todayNote: meta.todayNote,
        tenMinNote: meta.tenMinNote,
        tenMonthNote: meta.tenMonthNote,
        tenYearNote: meta.tenYearNote,
        oneYearNote: row.horizon1yrNote ?? '',
        fiveYearNote: row.horizon5yrNote ?? '',
      ),
      blindSpots: meta.flags,
      mitigationPlan: meta.mitigationPlan,
      clarifyingQa: meta.clarifyingQa,
      chosenOption: meta.chosenOption,
      status: DecisionStatus.fromRaw(row.status),
      reviewDueAt: row.reviewDueAt?.toLocal(),
      budgetAvailable: meta.budgetAvailable,
      optionCosts: meta.optionCosts,
    );
  }

  /// Atomically creates or updates a decision, queues a `sync_queue` `UPSERT`,
  /// and reconciles its optional review check-in task (`sourceType: 'decision'`).
  Future<DecisionSaveResult> upsert(DecisionDraft draft) async {
    final now = DateTime.now().toUtc();
    final isNew = draft.id == null || draft.id!.trim().isEmpty;
    final id = isNew ? const Uuid().v4() : draft.id!.trim();
    final cleanTitle = draft.title.trim().isEmpty
        ? 'Untitled Faisla'
        : draft.title.trim();
    final cleanDilemma = draft.dilemmaText.trim();
    final optionsJson = draft.encodeOptions();
    final weightsJson = draft.encodeWeights();
    final scoresJson = draft.encodeScores();
    final blindSpotsJson = draft.encodeMetadata();
    final oneYr = draft.horizon.oneYearNote.trim().isEmpty
        ? null
        : draft.horizon.oneYearNote.trim();
    final fiveYr = draft.horizon.fiveYearNote.trim().isEmpty
        ? null
        : draft.horizon.fiveYearNote.trim();
    final reviewUtc = draft.reviewDueAt?.toUtc();

    final savedDraft = draft.copyWith(
      id: id,
      title: cleanTitle,
      dilemmaText: cleanDilemma,
    );

    return _db.transaction(() async {
      if (isNew) {
        await _db.into(_db.decisions).insert(
              DecisionsCompanion.insert(
                id: id,
                title: cleanTitle,
                dilemmaText: cleanDilemma,
                optionsJson: optionsJson,
                criteriaWeightsJson: weightsJson,
                scoresMatrixJson: scoresJson,
                horizon1yrNote: Value(oneYr),
                horizon5yrNote: Value(fiveYr),
                blindSpotsJson: Value(blindSpotsJson),
                status: Value(draft.status.name),
                reviewDueAt: Value(reviewUtc),
              ),
            );
      } else {
        await (_db.update(_db.decisions)..where((d) => d.id.equals(id))).write(
          DecisionsCompanion(
            title: Value(cleanTitle),
            dilemmaText: Value(cleanDilemma),
            optionsJson: Value(optionsJson),
            criteriaWeightsJson: Value(weightsJson),
            scoresMatrixJson: Value(scoresJson),
            horizon1yrNote: Value(oneYr),
            horizon5yrNote: Value(fiveYr),
            blindSpotsJson: Value(blindSpotsJson),
            status: Value(draft.status.name),
            reviewDueAt: Value(reviewUtc),
            updatedAt: Value(now),
            syncStatus: const Value('pending'),
          ),
        );
      }

      await _enqueueUpsert(
        id: id,
        title: cleanTitle,
        dilemmaText: cleanDilemma,
        optionsJson: optionsJson,
        weightsJson: weightsJson,
        scoresJson: scoresJson,
        oneYr: oneYr,
        fiveYr: fiveYr,
        blindSpotsJson: blindSpotsJson,
        status: draft.status.name,
        reviewUtc: reviewUtc,
        now: now,
      );

      // Reconcile linked review check-in task atomically.
      final existingTasks = await (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) &
                  t.sourceType.equals('decision') &
                  t.sourceId.equals(id),
            ))
          .get();

      final removedTasks = <TasksReminder>[];
      for (final task in existingTasks) {
        await _softDeleteTask(task, now);
        removedTasks.add(task);
      }

      TasksReminder? scheduledTask;
      if (reviewUtc != null) {
        final taskId = const Uuid().v4();
        final alarmId = reminderAlarmId(taskId);
        final taskTitle = 'Check-in: $cleanTitle';
        await _db.into(_db.tasksReminders).insert(
              TasksRemindersCompanion.insert(
                id: taskId,
                title: taskTitle,
                sourceType: 'decision',
                sourceId: Value(id),
                dueAt: reviewUtc,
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
                  'title': taskTitle,
                  'source_type': 'decision',
                  'source_id': id,
                  'due_at': reviewUtc.toIso8601String(),
                  'repeat_rule': null,
                  'is_completed': false,
                  'alarm_id': alarmId,
                }),
              ),
            );
        scheduledTask = TasksReminder(
          id: taskId,
          createdAt: now,
          updatedAt: now,
          isDeleted: false,
          syncStatus: 'pending',
          title: taskTitle,
          sourceType: 'decision',
          sourceId: id,
          dueAt: reviewUtc,
          repeatRule: null,
          isCompleted: false,
          alarmId: alarmId,
        );
      }

      return DecisionSaveResult(
        decisionId: id,
        savedDraft: savedDraft,
        scheduledTask: scheduledTask,
        removedTasks: removedTasks,
      );
    });
  }

  /// Updates only the decision status (`open` | `decided` | `archived`).
  Future<void> updateStatus(String id, DecisionStatus status) async {
    final existing = await getById(id);
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await (_db.update(_db.decisions)..where((d) => d.id.equals(id))).write(
        DecisionsCompanion(
          status: Value(status.name),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
        ),
      );
      await _enqueueUpsert(
        id: id,
        title: existing.title,
        dilemmaText: existing.dilemmaText,
        optionsJson: existing.optionsJson,
        weightsJson: existing.criteriaWeightsJson,
        scoresJson: existing.scoresMatrixJson,
        oneYr: existing.horizon1yrNote,
        fiveYr: existing.horizon5yrNote,
        blindSpotsJson: existing.blindSpotsJson,
        status: status.name,
        reviewUtc: existing.reviewDueAt,
        now: now,
      );
    });
  }

  /// Soft-deletes a decision and its linked check-in tasks in one transaction.
  Future<List<TasksReminder>> deleteWithLinkedTasks(String id) async {
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      final tasks = await (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) &
                  t.sourceType.equals('decision') &
                  t.sourceId.equals(id),
            ))
          .get();
      for (final task in tasks) {
        await _softDeleteTask(task, now);
      }
      await (_db.update(_db.decisions)..where((d) => d.id.equals(id))).write(
        DecisionsCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
        ),
      );
      await _db.into(_db.syncQueue).insert(
            SyncQueueCompanion.insert(
              targetTable: 'decisions',
              recordId: id,
              operation: 'DELETE',
              payloadJson: jsonEncode({'id': id}),
            ),
          );
      return tasks;
    });
  }

  /// Soft-deletes every active decision and all linked decision check-in tasks.
  Future<List<TasksReminder>> deleteAllWithLinkedTasks() async {
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      final tasks = await (_db.select(_db.tasksReminders)
            ..where(
              (t) =>
                  t.isDeleted.equals(false) & t.sourceType.equals('decision'),
            ))
          .get();
      for (final task in tasks) {
        await _softDeleteTask(task, now);
      }
      final rows = await (_db.select(_db.decisions)
            ..where((d) => d.isDeleted.equals(false)))
          .get();
      for (final row in rows) {
        await (_db.update(_db.decisions)..where((d) => d.id.equals(row.id)))
            .write(
              DecisionsCompanion(
                isDeleted: const Value(true),
                updatedAt: Value(now),
                syncStatus: const Value('pending'),
              ),
            );
        await _db.into(_db.syncQueue).insert(
              SyncQueueCompanion.insert(
                targetTable: 'decisions',
                recordId: row.id,
                operation: 'DELETE',
                payloadJson: jsonEncode({'id': row.id}),
              ),
            );
      }
      return tasks;
    });
  }

  Future<Decision?> getById(String id) => (_db.select(_db.decisions)
        ..where((d) => d.id.equals(id) & d.isDeleted.equals(false)))
      .getSingleOrNull();

  Stream<List<Decision>> watchAll() => (_db.select(_db.decisions)
        ..where((d) => d.isDeleted.equals(false))
        ..orderBy([(d) => OrderingTerm.desc(d.updatedAt)]))
      .watch();

  Stream<Decision?> watchById(String id) => (_db.select(_db.decisions)
        ..where((d) => d.id.equals(id) & d.isDeleted.equals(false)))
      .watchSingleOrNull();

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

  Future<void> _enqueueUpsert({
    required String id,
    required String title,
    required String dilemmaText,
    required String optionsJson,
    required String weightsJson,
    required String scoresJson,
    required String? oneYr,
    required String? fiveYr,
    required String? blindSpotsJson,
    required String status,
    required DateTime? reviewUtc,
    required DateTime now,
  }) async {
    await _db.into(_db.syncQueue).insert(
          SyncQueueCompanion.insert(
            targetTable: 'decisions',
            recordId: id,
            operation: 'UPSERT',
            payloadJson: jsonEncode({
              'id': id,
              'title': title,
              'dilemma_text': dilemmaText,
              'options_json': optionsJson,
              'criteria_weights_json': weightsJson,
              'scores_matrix_json': scoresJson,
              'horizon_1yr_note': oneYr,
              'horizon_5yr_note': fiveYr,
              'blind_spots_json': blindSpotsJson,
              'status': status,
              'review_due_at': reviewUtc?.toIso8601String(),
              'updated_at': now.toIso8601String(),
            }),
          ),
        );
  }
}

final decisionRepositoryProvider = Provider<DecisionRepository>(
  (ref) => DecisionRepository(ref.watch(databaseProvider)),
);

final decisionsProvider = StreamProvider<List<Decision>>(
  (ref) => ref.watch(decisionRepositoryProvider).watchAll(),
);

final decisionByIdProvider = StreamProvider.family<Decision?, String>(
  (ref, id) => ref.watch(decisionRepositoryProvider).watchById(id),
);
