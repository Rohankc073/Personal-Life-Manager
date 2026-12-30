library;

import '../../../core/nlp/language_pack.dart';
import '../../../core/nlp/text_normalizer.dart';
import 'reminder_date_parser.dart';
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
  final String repeatRule;
  final bool isAlarm;
  bool get needsHelp => dueAt == null;
}

/// Parses one reminder or alarm sentence using [LanguagePack] (`assets/nlp/hi_en.json`).
abstract final class ReminderParser {
  static ReminderDraft parse(
    String input, {
    DateTime? now,
    LanguagePack? pack,
  }) {
    final p = pack ?? LanguagePack.current;
    final current = now ?? DateTime.now();
    final tokens = _words(input);
    if (tokens.isEmpty) return const ReminderDraft(title: 'Reminder');

    final lower = tokens
        .map((w) => TextNormalizer.toAsciiDigits(w.toLowerCase()))
        .toList();
    final used = List<bool>.filled(tokens.length, false);

    final isAlarm = _detectAlarm(lower, p);
    final repeatRule = _repeatRule(lower, used, p);
    _consumeTriggers(lower, used, p);

    final date = findDate(lower, used, current, pack: p);
    final time = findTime(lower, used, pack: p);
    final dueAt = _buildDueAt(date, time, current);
    final title = _titleFrom(tokens, used, isAlarm: isAlarm, pack: p);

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

  static bool _detectAlarm(List<String> lower, LanguagePack p) {
    final text = ' ${lower.join(' ')} ';
    return p.alarmPhrases.any((phrase) => text.contains(' $phrase '));
  }

  static String _repeatRule(
    List<String> lower,
    List<bool> used,
    LanguagePack p,
  ) {
    for (final entry in p.repeatRules) {
      final parts = entry.phrase.split(' ');
      for (var i = 0; i <= lower.length - parts.length; i++) {
        if (!TextNormalizer.matchesPhrase(lower, used, i, parts)) continue;
        TextNormalizer.markRange(used, i, i + entry.consumeCount - 1);
        return entry.rule;
      }
    }
    return 'none';
  }

  static void _consumeTriggers(
    List<String> lower,
    List<bool> used,
    LanguagePack p,
  ) {
    for (final phrase in p.triggerPhrases) {
      final parts = phrase.split(' ');
      for (var i = 0; i <= lower.length - parts.length; i++) {
        if (!TextNormalizer.matchesPhrase(lower, used, i, parts)) continue;
        TextNormalizer.markRange(used, i, i + parts.length - 1);
        if (i > 0 &&
            !used[i - 1] &&
            const {'alarm', 'reminder', 'अलार्म', 'रिमाइंडर'}.contains(parts.first) &&
            const {'ek', 'एक', 'a', 'an'}.contains(lower[i - 1])) {
          used[i - 1] = true;
        }
      }
    }
  }

  static DateTime? _buildDueAt(FoundDate? date, FoundTime? time, DateTime now) {
    if (date?.exactDueAt != null && time == null) return date!.exactDueAt;
    if (time != null) {
      final base = date?.date ?? DateTime(now.year, now.month, now.day);
      var due = DateTime(base.year, base.month, base.day, time.hour, time.minute);
      if (date == null && !due.isAfter(now)) due = due.add(const Duration(days: 1));
      return due;
    }
    if (date != null) {
      return DateTime(date.date.year, date.date.month, date.date.day, date.impliesNight ? 21 : 9);
    }
    return null;
  }

  static String _titleFrom(
    List<String> tokens,
    List<bool> used, {
    required bool isAlarm,
    required LanguagePack pack,
  }) {
    final parts = [for (var i = 0; i < tokens.length; i++) if (!used[i]) tokens[i]];
    var changed = true;
    while (changed && parts.isNotEmpty) {
      changed = false;
      final lower = parts.map((w) => w.toLowerCase()).toList();
      for (final phrase in pack.fillerPhrases) {
        final pp = phrase.split(' ');
        if (lower.length < pp.length) continue;
        final lead = _sliceEquals(lower, 0, pp);
        final tail = !lead && _sliceEquals(lower, lower.length - pp.length, pp);
        if (lead) {
          parts.removeRange(0, pp.length);
          changed = true;
          break;
        } else if (tail) {
          parts.removeRange(lower.length - pp.length, parts.length);
          changed = true;
          break;
        }
      }
      if (changed) continue;
      if (pack.fillerWords.contains(parts.first.toLowerCase())) {
        parts.removeAt(0);
        changed = true;
      } else if (pack.fillerWords.contains(parts.last.toLowerCase())) {
        parts.removeLast();
        changed = true;
      }
    }
    final title = parts.join(' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (title.isEmpty) return isAlarm ? 'Alarm' : 'Reminder';
    return title[0].toUpperCase() + title.substring(1);
  }

  static bool _sliceEquals(List<String> list, int offset, List<String> target) {
    for (var j = 0; j < target.length; j++) {
      if (list[offset + j] != target[j]) return false;
    }
    return true;
  }
}
