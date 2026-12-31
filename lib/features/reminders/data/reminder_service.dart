import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/database/app_database.dart';
import '../../../core/notifications/clock_alarm_service.dart';
import '../../../core/notifications/notification_service.dart';
import 'reminder_repository.dart';

class ReminderService {
  ReminderService(
    this._repository,
    this._notifications, [
    this._clockAlarm = const ClockAlarmService(),
  ]);

  final ReminderRepository _repository;
  final NotificationService _notifications;
  final ClockAlarmService _clockAlarm;

  /// Creates the reminder and schedules an alarm notification.
  /// When [setInClockApp] is true on Android, also registers a real alarm in
  /// the system Clock app and returns that result.
  Future<({String id, ClockAlarmResult? clockResult})> create({
    required String title,
    required DateTime dueAt,
    String repeatRule = 'none',
    String sourceType = 'voice',
    String? sourceId,
    bool isAlarm = false,
    bool setInClockApp = false,
  }) async {
    final reminder = await _repository.add(
      title: title,
      dueAt: dueAt,
      repeatRule: repeatRule,
      sourceType: sourceType,
      sourceId: sourceId,
    );
    await _schedule(reminder, isAlarm: isAlarm || setInClockApp);
    ClockAlarmResult? clockResult;
    if (setInClockApp) {
      clockResult = await _clockAlarm.setClockAlarm(
        at: dueAt.toLocal(),
        label: title,
        repeatRule: repeatRule == 'none' ? null : repeatRule,
      );
    }
    return (id: reminder.id, clockResult: clockResult);
  }

  /// Sends an existing reminder to the Android system Clock app.
  Future<ClockAlarmResult> openInClockApp(
    TasksReminder reminder, {
    bool skipUi = false,
  }) {
    return _clockAlarm.setClockAlarm(
      at: reminder.dueAt.toLocal(),
      label: reminder.title,
      repeatRule: reminder.repeatRule,
      skipUi: skipUi,
    );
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
    if (updated != null) await _schedule(updated);
  }

  Future<void> setCompleted(String id, bool completed) async {
    final existing = await _repository.getById(id);
    if (existing == null) return;
    await _cancel(existing);
    await _repository.setCompleted(id, completed);
    if (!completed) {
      final updated = await _repository.getById(id);
      if (updated != null) await _schedule(updated);
    }
  }

  Future<void> delete(String id) async {
    final existing = await _repository.getById(id);
    if (existing != null) await _cancel(existing);
    await _repository.delete(id);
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
    ref.watch(clockAlarmServiceProvider),
  ),
);
