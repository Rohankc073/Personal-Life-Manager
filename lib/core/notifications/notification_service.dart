import 'dart:typed_data';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Local alarms. Uses Android's alarm clock scheduling (`setAlarmClock`),
/// alarm audio stream, full-screen intent, and insistent ringing flag.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  static const _alarmChannelId = 'alarms_v2';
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

  /// Schedules a high-priority ringing alarm. Uses `alarmClock` mode when
  /// exact alarms are allowed, so Android shows the real alarm clock icon and
  /// wakes the phone out of Doze.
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
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: isAlarm ? 'Alarm' : 'Reminder',
      scheduledDate: tz.TZDateTime.from(at, tz.local),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _alarmChannelId,
          'Alarms & Reminders',
          channelDescription: 'Full-priority ringing alarms and reminders.',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          fullScreenIntent: isAlarm,
          playSound: true,
          enableVibration: true,
          visibility: NotificationVisibility.public,
          additionalFlags: isAlarm
              ? Int32List.fromList(const [_flagInsistent])
              : null,
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
        ),
      ),
      androidScheduleMode: exact
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle,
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
