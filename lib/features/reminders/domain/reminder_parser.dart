library;

/// Offline date, time, repeat, alarm and title parser for reminders & alarms.
///
/// The word lists live in `reminder_texts.dart`, the date/duration logic in
/// `reminder_date_parser.dart` and the time logic in
/// `reminder_time_parser.dart`. This file runs them and builds the draft.
import 'reminder_date_parser.dart';
import 'reminder_texts.dart';
import 'reminder_time_parser.dart';

/// What the parser extracted from one voice or typed line.
class ReminderDraft {
  const ReminderDraft({
    required this.title,
    this.dueAt,
    this.repeatRule = 'none',
    this.isAlarm = false,
  });

  final String title;
  final DateTime? dueAt;

  /// `none`, `daily`, `weekly`, `monthly`, or `yearly`.
  final String repeatRule;

  /// True when the user asked for an alarm / wake-up call.
  final bool isAlarm;

  /// True when the due date/time is missing and the user or AI should fill it.
  bool get needsHelp => dueAt == null;
}

/// Parses one reminder or alarm sentence in Hindi, Hinglish, or English.
abstract final class ReminderParser {
  static ReminderDraft parse(String input, {DateTime? now}) {
    final current = now ?? DateTime.now();
    final tokens = _words(input);
    if (tokens.isEmpty) return const ReminderDraft(title: 'Reminder');

    final lower = tokens
        .map((w) => ReminderTexts.toAsciiDigits(w.toLowerCase()))
        .toList();
    final used = List<bool>.filled(tokens.length, false);

    final isAlarm = _detectAlarm(lower);
    final repeatRule = _repeatRule(lower, used);
    _consumeTriggers(lower, used);

    // Date / relative duration first so a day number before "tarikh" or a
    // month name never gets stolen by the time parser.
    final date = findDate(lower, used, current);
    final time = findTime(lower, used);
    final dueAt = _buildDueAt(date, time, current);

    final title = _titleFrom(tokens, used, isAlarm: isAlarm);
    return ReminderDraft(
      title: title,
      dueAt: dueAt,
      repeatRule: repeatRule,
      isAlarm: isAlarm,
    );
  }

  static List<String> _words(String input) => input
      .trim()
      .split(RegExp(r'\s+'))
      .map(
        (w) => w.replaceAll(
          RegExp(r'^[.,!?;:()\[\]{}।]+|[.,!?;:()\[\]{}।]+$'),
          '',
        ),
      )
      .where((w) => w.isNotEmpty)
      .toList();

  static bool _detectAlarm(List<String> lower) {
    final text = ' ${lower.join(' ')} ';
    return ReminderTexts.alarmPhrases.any(
      (phrase) => text.contains(' $phrase '),
    );
  }

  static String _repeatRule(List<String> lower, List<bool> used) {
    for (final entry in ReminderTexts.repeatEntries) {
      final parts = entry.phrase.split(' ');
      for (var i = 0; i <= lower.length - parts.length; i++) {
        var match = true;
        for (var j = 0; j < parts.length; j++) {
          if (used[i + j] || lower[i + j] != parts[j]) {
            match = false;
            break;
          }
        }
        if (!match) continue;
        for (var j = 0; j < entry.consumeCount; j++) {
          used[i + j] = true;
        }
        return entry.rule;
      }
    }
    return 'none';
  }

  static void _consumeTriggers(List<String> lower, List<bool> used) {
    for (final phrase in ReminderTexts.triggerPhrases) {
      final parts = phrase.split(' ');
      for (var i = 0; i <= lower.length - parts.length; i++) {
        var match = true;
        for (var j = 0; j < parts.length; j++) {
          if (used[i + j] || lower[i + j] != parts[j]) {
            match = false;
            break;
          }
        }
        if (!match) continue;
        for (var j = 0; j < parts.length; j++) {
          used[i + j] = true;
        }
      }
    }
  }

  static DateTime? _buildDueAt(FoundDate? date, FoundTime? time, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);

    // Relative duration (`in 10 minutes`, `2 ghante baad`) sets the exact time
    // unless the user also gave an explicit clock time.
    if (date?.exactDueAt != null && time == null) {
      return date!.exactDueAt;
    }

    if (time != null) {
      final base = date?.date ?? today;
      var due = DateTime(
        base.year,
        base.month,
        base.day,
        time.hour,
        time.minute,
      );
      if (date == null && !due.isAfter(now)) {
        // No date was spoken, so a time that already passed means tomorrow.
        due = due.add(const Duration(days: 1));
      }
      return due;
    }

    if (date != null) {
      final defaultHour = date.impliesNight ? 21 : 9;
      return DateTime(date.date.year, date.date.month, date.date.day, defaultHour);
    }

    return null;
  }

  static String _titleFrom(
    List<String> tokens,
    List<bool> used, {
    required bool isAlarm,
  }) {
    final parts = <String>[];
    for (var i = 0; i < tokens.length; i++) {
      if (!used[i]) parts.add(tokens[i]);
    }
    while (parts.isNotEmpty &&
        ReminderTexts.fillerWords.contains(parts.first.toLowerCase())) {
      parts.removeAt(0);
    }
    while (parts.isNotEmpty &&
        ReminderTexts.fillerWords.contains(parts.last.toLowerCase())) {
      parts.removeLast();
    }
    var title = parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title.isEmpty) return isAlarm ? 'Alarm' : 'Reminder';
    return title[0].toUpperCase() + title.substring(1);
  }
}
