import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_service.dart';
import 'reminder_repository.dart';

class ReminderService {
  ReminderService(
    this._repository,
    this._notifications,
  );

  final ReminderRepository _repository;
  final NotificationService _notifications;

  /// Creates the reminder and schedules an app-owned alarm (for reminders)
  /// or a normal push notification (for `sourceType == 'journal'`).
  ///
  /// App-owned alarms stay 100% synced on create, edit, complete, and delete.
  Future<String> create({
    required String title,
    required DateTime dueAt,
    String repeatRule = 'none',
    String sourceType = 'voice',
    String? sourceId,
    bool? isAlarm,
  }) async {
    final useAlarm = isAlarm ?? (sourceType != 'journal');

    final reminder = await _repository.add(
      title: title,
      dueAt: dueAt,
      repeatRule: repeatRule,
      sourceType: sourceType,
      sourceId: sourceId,
    );
    await _schedule(reminder, isAlarm: useAlarm);
    return reminder.id;
  }

  Future<void> update({
    required String id,
    required String title,
    required DateTime dueAt,
    required String repeatRule,
  }) async {
    final existing = await _repository.getById(id);
    if (existing == null) return;
    await _cancel(existing);
    await _repository.update(
      id: id,
      title: title,
      dueAt: dueAt,
      repeatRule: repeatRule,
    );
    final updated = await _repository.getById(id);
    if (updated != null) {
      await _schedule(updated, isAlarm: updated.sourceType != 'journal');
    }
  }

  Future<void> setCompleted(String id, bool completed) async {
    final existing = await _repository.getById(id);
    if (existing == null) return;
    await _cancel(existing);
    await _repository.setCompleted(id, completed);
    if (!completed) {
      final updated = await _repository.getById(id);
      if (updated != null) {
        await _schedule(updated, isAlarm: updated.sourceType != 'journal');
      }
    }
  }

  Future<void> delete(String id) async {
    final existing = await _repository.getById(id);
    if (existing != null) await _cancel(existing);
    await _repository.delete(id);
  }

  /// Deletes every active reminder/to-do and cancels all scheduled OS alarms
  /// and push notifications.
  Future<int> deleteAll() async {
    final removed = await _repository.deleteAll();
    for (final task in removed) {
      await _cancel(task);
    }
    return removed.length;
  }

  Future<void> _schedule(TasksReminder reminder, {bool isAlarm = false}) async {
    final alarmId = reminder.alarmId ?? reminderAlarmId(reminder.id);
    if (reminder.isCompleted) {
      await _notifications.cancel(alarmId);
      return;
    }
    final due = reminder.dueAt.toLocal();
    final when = due.isAfter(DateTime.now())
        ? due
        : _nextFutureOccurrence(due, reminder.repeatRule);
    if (when == null) {
      await _notifications.cancel(alarmId);
      return;
    }
    try {
      await _notifications.schedule(
        alarmId,
        reminder.title,
        when,
        repeatRule: reminder.repeatRule,
        isAlarm: isAlarm,
      );
    } catch (_) {
      // The reminder is still saved even if the OS refuses the alarm.
    }
  }

  Future<void> _cancel(TasksReminder reminder) async {
    final alarmId = reminder.alarmId ?? reminderAlarmId(reminder.id);
    try {
      await _notifications.cancel(alarmId);
    } catch (_) {
      // Nothing to cancel.
    }
  }

  static DateTime? _nextFutureOccurrence(DateTime due, String? repeatRule) {
    var next = due;
    final now = DateTime.now();
    if (!next.isAfter(now) && repeatRule == null) return null;
    while (!next.isAfter(now)) {
      next = switch (repeatRule) {
        'daily' => next.add(const Duration(days: 1)),
        'weekly' => next.add(const Duration(days: 7)),
        'monthly' => DateTime(
          next.year,
          next.month + 1,
          next.day,
          next.hour,
          next.minute,
        ),
        'yearly' => DateTime(
          next.year + 1,
          next.month,
          next.day,
          next.hour,
          next.minute,
        ),
        _ => now.add(const Duration(seconds: 1)),
      };
      if (repeatRule == null) break;
    }
    return next.isAfter(now) ? next : null;
  }
}

final reminderServiceProvider = Provider<ReminderService>(
  (ref) => ReminderService(
    ref.watch(reminderRepositoryProvider),
    ref.watch(notificationServiceProvider),
  ),
);
