import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/database/app_database.dart';

class ReminderRepository {
  ReminderRepository(this._db);

  final AppDatabase _db;

  Future<TasksReminder> add({
    required String title,
    required DateTime dueAt,
    String repeatRule = 'none',
    String sourceType = 'voice',
    String? sourceId,
  }) async {
    final id = const Uuid().v4();
    final now = DateTime.now().toUtc();
    final alarmId = reminderAlarmId(id);
    final reminder = TasksReminder(
      id: id,
      createdAt: now,
      updatedAt: now,
      isDeleted: false,
      syncStatus: 'pending',
      title: title.trim(),
      sourceType: sourceType,
      sourceId: sourceId,
      dueAt: dueAt.toUtc(),
      repeatRule: repeatRule == 'none' ? null : repeatRule,
      isCompleted: false,
      alarmId: alarmId,
    );
    await _db.transaction(() async {
      await _db
          .into(_db.tasksReminders)
          .insert(
            TasksRemindersCompanion.insert(
              id: id,
              title: title.trim(),
              sourceType: sourceType,
              sourceId: Value(sourceId),
              dueAt: dueAt.toUtc(),
              repeatRule: Value(repeatRule == 'none' ? null : repeatRule),
              alarmId: Value(alarmId),
            ),
          );
      await _enqueue(reminder, 'UPSERT');
    });
    return reminder;
  }

  Future<TasksReminder?> getById(String id) =>
      (_db.select(_db.tasksReminders)
            ..where((r) => r.id.equals(id) & r.isDeleted.equals(false)))
          .getSingleOrNull();

  Future<void> update({
    required String id,
    required String title,
    required DateTime dueAt,
    required String repeatRule,
  }) async {
    final existing = await getById(id);
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    final updated = existing.copyWith(
      title: title.trim(),
      dueAt: dueAt.toUtc(),
      repeatRule: Value(repeatRule == 'none' ? null : repeatRule),
      updatedAt: now,
      syncStatus: 'pending',
    );
    await _db.transaction(() async {
      await (_db.update(
        _db.tasksReminders,
      )..where((r) => r.id.equals(id))).write(
        TasksRemindersCompanion(
          title: Value(title.trim()),
          dueAt: Value(dueAt.toUtc()),
          repeatRule: Value(repeatRule == 'none' ? null : repeatRule),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
        ),
      );
      await _enqueue(updated, 'UPSERT');
    });
  }

  Future<TasksReminder?> setCompleted(String id, bool completed) async {
    final existing = await getById(id);
    if (existing == null) return null;
    final now = DateTime.now().toUtc();
    final updated = existing.copyWith(
      isCompleted: completed,
      updatedAt: now,
      syncStatus: 'pending',
    );
    await _db.transaction(() async {
      await (_db.update(
        _db.tasksReminders,
      )..where((r) => r.id.equals(id))).write(
        TasksRemindersCompanion(
          isCompleted: Value(completed),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
        ),
      );
      await _enqueue(updated, 'UPSERT');
    });
    return updated;
  }

  Future<void> delete(String id) async {
    final existing = await getById(id);
    if (existing == null) return;
    final now = DateTime.now().toUtc();
    await _db.transaction(() async {
      await (_db.update(
        _db.tasksReminders,
      )..where((r) => r.id.equals(id))).write(
        TasksRemindersCompanion(
          isDeleted: const Value(true),
          updatedAt: Value(now),
          syncStatus: const Value('pending'),
        ),
      );
      await _db
          .into(_db.syncQueue)
          .insert(
            SyncQueueCompanion.insert(
              targetTable: 'tasks_reminders',
              recordId: id,
              operation: 'DELETE',
              payloadJson: jsonEncode({'id': id}),
            ),
          );
    });
  }

  /// Soft-deletes all active reminders/to-dos in one transaction and returns
  /// them so callers can cancel scheduled OS alarms and notifications.
  Future<List<TasksReminder>> deleteAll() async {
    final now = DateTime.now().toUtc();
    return _db.transaction(() async {
      final rows = await (_db.select(_db.tasksReminders)
            ..where((r) => r.isDeleted.equals(false)))
          .get();
      for (final row in rows) {
        await (_db.update(_db.tasksReminders)
              ..where((r) => r.id.equals(row.id)))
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
                recordId: row.id,
                operation: 'DELETE',
                payloadJson: jsonEncode({'id': row.id}),
              ),
            );
      }
      return rows;
    });
  }

  Stream<List<TasksReminder>> watchAll() =>
      (_db.select(_db.tasksReminders)
            ..where((r) => r.isDeleted.equals(false))
            ..orderBy([
              (r) => OrderingTerm.asc(r.isCompleted),
              (r) => OrderingTerm.asc(r.dueAt),
            ]))
          .watch();

  Future<void> _enqueue(TasksReminder reminder, String operation) async {
    await _db
        .into(_db.syncQueue)
        .insert(
          SyncQueueCompanion.insert(
            targetTable: 'tasks_reminders',
            recordId: reminder.id,
            operation: operation,
            payloadJson: jsonEncode({
              'id': reminder.id,
              'title': reminder.title,
              'source_type': reminder.sourceType,
              'source_id': reminder.sourceId,
              'due_at': reminder.dueAt.toIso8601String(),
              'repeat_rule': reminder.repeatRule,
              'is_completed': reminder.isCompleted,
              'alarm_id': reminder.alarmId,
            }),
          ),
        );
  }
}

/// Stable positive notification ID for a reminder row.
int reminderAlarmId(String reminderId) {
  final hash = reminderId.codeUnits.fold<int>(
    7,
    (value, char) => (value * 31 + char) & 0x3fffffff,
  );
  return hash == 0 ? 1 : hash;
}

final reminderRepositoryProvider = Provider(
  (ref) => ReminderRepository(ref.watch(databaseProvider)),
);

final remindersProvider = StreamProvider(
  (ref) => ref.watch(reminderRepositoryProvider).watchAll(),
);
