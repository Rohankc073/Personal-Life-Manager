import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class ClockAlarmResult {
  const ClockAlarmResult({required this.ok, this.reason});

  final bool ok;
  final String? reason;
}

/// Sets a real system Clock app alarm on Android via `AlarmClock.ACTION_SET_ALARM`.
/// On iOS, Apple does not provide a public API to write into the Clock app, so
/// callers fall back to time-sensitive local notifications.
class ClockAlarmService {
  const ClockAlarmService();

  static const _channel = MethodChannel(
    'com.anmolkhatiwada.personal_life_manager/clock_alarm',
  );

  Future<ClockAlarmResult> setClockAlarm({
    required DateTime at,
    required String label,
    String? repeatRule,
    bool skipUi = true,
  }) async {
    if (!Platform.isAndroid) {
      return const ClockAlarmResult(
        ok: false,
        reason: 'System Clock app alarms are supported on Android only.',
      );
    }

    final weekdays = _androidDaysFor(at, repeatRule);
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'setClockAlarm',
        {
          'hour': at.hour,
          'minute': at.minute,
          'label': label.trim().isEmpty ? 'Alarm' : label.trim(),
          'weekdays': weekdays,
          'skipUi': skipUi,
        },
      );
      if (res == null) {
        return const ClockAlarmResult(
          ok: false,
          reason: 'No response from Clock app.',
        );
      }
      return ClockAlarmResult(
        ok: res['ok'] == true,
        reason: res['reason'] as String?,
      );
    } on PlatformException catch (error) {
      return ClockAlarmResult(ok: false, reason: error.message);
    } catch (_) {
      return const ClockAlarmResult(
        ok: false,
        reason: 'Could not open Clock app.',
      );
    }
  }

  /// Maps Dart weekday / repeat rule to `java.util.Calendar` constants:
  /// SUNDAY=1, MONDAY=2, TUESDAY=3, WEDNESDAY=4, THURSDAY=5, FRIDAY=6, SATURDAY=7.
  static List<int>? _androidDaysFor(DateTime at, String? repeatRule) {
    if (repeatRule == 'daily') {
      return const [1, 2, 3, 4, 5, 6, 7];
    }
    if (repeatRule == 'weekly') {
      return [_calendarDay(at.weekday)];
    }
    return null;
  }

  static int _calendarDay(int dartWeekday) =>
      dartWeekday == DateTime.sunday ? 1 : dartWeekday + 1;
}

final clockAlarmServiceProvider = Provider<ClockAlarmService>(
  (ref) => const ClockAlarmService(),
);
