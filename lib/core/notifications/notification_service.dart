import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local notifications and alarms.
///
/// - When `isAlarm` is `true` (reminders), schedules an Android alarm clock
///   (`setAlarmClock`) on the `alarms_v2` channel with alarm audio stream,
///   full-screen intent, and insistent ringing.
/// - When `isAlarm` is `false` (journal to-dos), schedules a normal push
///   notification on the `journal_todos_v1` channel (no alarm clock icon,
///   no alarm audio stream, no full-screen intent, no insistent ringing).
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _alarmChannelId = 'alarms_v2';
  static const _notificationChannelId = 'journal_todos_v1';
  static const _flagInsistent = 4; // Android Notification.FLAG_INSISTENT

  Future<void> init() async {
    if (_initialized) return;
    tzdata.initializeTimeZones();
    final zone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(zone.identifier));
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(
          requestAlertPermission: true,
          requestSoundPermission: true,
        ),
      ),
    );
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    await android?.requestNotificationsPermission();
    await android?.requestExactAlarmsPermission();
    _initialized = true;
  }

  /// Schedules either a ringing alarm (`isAlarm: true`) or a standard push
  /// notification (`isAlarm: false`).
  Future<void> schedule(
    int id,
    String title,
    DateTime at, {
    String? repeatRule,
    bool isAlarm = false,
  }) async {
    await init();
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    final exact = await android?.canScheduleExactNotifications() ?? false;
    final details = isAlarm
        ? NotificationDetails(
            android: AndroidNotificationDetails(
              _alarmChannelId,
              'Alarms & Reminders',
              channelDescription: 'Full-priority ringing alarms and reminders.',
              importance: Importance.max,
              priority: Priority.max,
              category: AndroidNotificationCategory.alarm,
              audioAttributesUsage: AudioAttributesUsage.alarm,
              fullScreenIntent: true,
              playSound: true,
              enableVibration: true,
              visibility: NotificationVisibility.public,
              additionalFlags: Int32List.fromList(const [_flagInsistent]),
            ),
            iOS: const DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
              interruptionLevel: InterruptionLevel.timeSensitive,
            ),
          )
        : const NotificationDetails(
            android: AndroidNotificationDetails(
              _notificationChannelId,
              'Journal To-Dos',
              channelDescription: 'Morning push notifications for daily plans.',
              importance: Importance.high,
              priority: Priority.high,
              category: AndroidNotificationCategory.reminder,
              audioAttributesUsage: AudioAttributesUsage.notification,
              fullScreenIntent: false,
              playSound: true,
              enableVibration: true,
              visibility: NotificationVisibility.private,
            ),
            iOS: DarwinNotificationDetails(
              presentAlert: true,
              presentSound: true,
              interruptionLevel: InterruptionLevel.active,
            ),
          );

    final scheduleMode = isAlarm
        ? (exact
              ? AndroidScheduleMode.alarmClock
              : AndroidScheduleMode.inexactAllowWhileIdle)
        : (exact
              ? AndroidScheduleMode.exactAllowWhileIdle
              : AndroidScheduleMode.inexactAllowWhileIdle);

    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: isAlarm ? 'Alarm' : 'To-do',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: details,
      androidScheduleMode: scheduleMode,
      matchDateTimeComponents: _matchFor(repeatRule),
    );
  }

  Future<void> cancel(int id) => _plugin.cancel(id: id);

  static DateTimeComponents? _matchFor(String? repeatRule) =>
      switch (repeatRule) {
        'daily' => DateTimeComponents.time,
        'weekly' => DateTimeComponents.dayOfWeekAndTime,
        'monthly' => DateTimeComponents.dayOfMonthAndTime,
        'yearly' => DateTimeComponents.dateAndTime,
        _ => null,
      };
}

final notificationServiceProvider = Provider<NotificationService>(
  (ref) => NotificationService(),
);
