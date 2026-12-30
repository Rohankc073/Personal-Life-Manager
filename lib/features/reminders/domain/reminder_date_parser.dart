library;

import '../../../core/nlp/language_pack.dart';
import '../../../core/nlp/number_parser.dart';
import '../../../core/nlp/text_normalizer.dart';

/// One found date (or exact relative timestamp).
class FoundDate {
  const FoundDate({
    required this.date,
    required this.firstToken,
    required this.lastToken,
    required this.hasYear,
    this.exactDueAt,
    this.impliesNight = false,
  });

  final DateTime date;
  final int firstToken;
  final int lastToken;
  final bool hasYear;
  final DateTime? exactDueAt;
  final bool impliesNight;
}

final _isoDateToken = RegExp(r'^(\d{4})[\/\-](\d{1,2})[\/\-](\d{1,2})$');
final _dateToken = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?$');
final _ordinalToken = RegExp(r'^\d{1,2}(?:st|nd|rd|th)$');

DateTime _dayStart(DateTime v) => DateTime(v.year, v.month, v.day);

DateTime? _safeDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  return (date.month == month && date.day == day) ? date : null;
}

/// Finds one date or relative duration in [words] and marks its tokens in [used].
FoundDate? findDate(
  List<String> words,
  List<bool> used,
  DateTime now, {
  LanguagePack? pack,
}) {
  final p = pack ?? LanguagePack.current;
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final dur = _readDurationAt(words, used, i, now, p);
    if (dur != null) return dur;
  }
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final found = _readDateAt(words, used, i, now, p);
    if (found != null) return found;
  }
  return null;
}

FoundDate? _readDurationAt(
  List<String> words,
  List<bool> used,
  int start,
  DateTime now,
  LanguagePack p,
) {
  if (p.nextPrefix.contains(words[start]) &&
      start + 1 < words.length &&
      !used[start + 1]) {
    final unit = words[start + 1];
    DateTime? target;
    if (p.weekUnits.contains(unit)) {
      target = _dayStart(now).add(const Duration(days: 7));
    } else if (p.monthUnits.contains(unit)) {
      target = DateTime(now.year, now.month + 1, now.day);
    }
    if (target != null) {
      TextNormalizer.markRange(used, start, start + 1);
      return FoundDate(date: target, firstToken: start, lastToken: start + 1, hasYear: false);
    }
  }

  var idx = start;
  final hasPrefix = p.durationPrefix.contains(words[idx]);
  if (hasPrefix) idx++;
  if (idx >= words.length || used[idx]) return null;

  final num = NumberParser.readDurationNumberAt(words, idx, pack: p);
  if (num == null || num.value <= 0) return null;

  final unitIdx = idx + num.consumed;
  if (unitIdx >= words.length || used[unitIdx]) return null;
  final unit = words[unitIdx];

  var endIdx = unitIdx;
  var hasSuffix = false;
  if (endIdx + 1 < words.length && !used[endIdx + 1]) {
    if (words[endIdx + 1] == 'ke' &&
        endIdx + 2 < words.length &&
        !used[endIdx + 2] &&
        p.durationSuffix.contains(words[endIdx + 2])) {
      endIdx += 2;
      hasSuffix = true;
    } else if (p.durationSuffix.contains(words[endIdx + 1])) {
      endIdx++;
      hasSuffix = true;
    }
  }
  if (!hasPrefix && !hasSuffix) return null;

  DateTime? exactDue;
  DateTime? dayOnly;
  if (p.minuteUnits.contains(unit)) {
    exactDue = now.add(Duration(seconds: (num.value * 60).round()));
    dayOnly = _dayStart(exactDue);
  } else if (p.hourUnits.contains(unit)) {
    exactDue = now.add(Duration(seconds: (num.value * 3600).round()));
    dayOnly = _dayStart(exactDue);
  } else if (p.dayUnits.contains(unit)) {
    dayOnly = _dayStart(now).add(Duration(days: num.value.round()));
  } else if (p.weekUnits.contains(unit)) {
    dayOnly = _dayStart(now).add(Duration(days: (num.value * 7).round()));
  } else if (p.monthUnits.contains(unit)) {
    dayOnly = DateTime(now.year, now.month + num.value.round(), now.day);
  } else {
    return null;
  }

  TextNormalizer.markRange(used, start, endIdx);
  return FoundDate(
    date: dayOnly,
    exactDueAt: exactDue,
    firstToken: start,
    lastToken: endIdx,
    hasYear: false,
  );
}

FoundDate? _buildNamedMonthDate(
  List<String> words,
  List<bool> used,
  int start,
  int lastToken,
  int month,
  int day,
  DateTime now,
) {
  var last = lastToken;
  var year = now.year;
  var hasYear = false;
  if (last + 1 < words.length && !used[last + 1]) {
    final y = int.tryParse(TextNormalizer.toAsciiDigits(words[last + 1]));
    if (y != null && y >= 2000 && y <= 2100) {
      year = y;
      hasYear = true;
      last++;
    }
  }
  var date = _safeDate(year, month, day);
  if (date == null) return null;
  if (!hasYear && date.isBefore(_dayStart(now))) {
    date = _safeDate(year + 1, month, day) ?? date;
  }
  var first = start;
  if (start > 0 && !used[start - 1] && words[start - 1] == 'on') {
    first = start - 1;
  }
  TextNormalizer.markRange(used, first, last);
  return FoundDate(date: date, firstToken: first, lastToken: last, hasYear: hasYear);
}

FoundDate? _readDateAt(
  List<String> words,
  List<bool> used,
  int start,
  DateTime now,
  LanguagePack p,
) {
  final token = TextNormalizer.toAsciiDigits(words[start]);

  if (TextNormalizer.matchesPhrase(words, used, start, const ['day', 'after', 'tomorrow'])) {
    TextNormalizer.markRange(used, start, start + 2);
    return FoundDate(
      date: _dayStart(now).add(const Duration(days: 2)),
      firstToken: start,
      lastToken: start + 2,
      hasYear: false,
    );
  }

  final iso = _isoDateToken.firstMatch(token);
  if (iso != null) {
    final date = _safeDate(
      int.parse(iso.group(1)!),
      int.parse(iso.group(2)!),
      int.parse(iso.group(3)!),
    );
    if (date != null) {
      TextNormalizer.markRange(used, start, start);
      return FoundDate(date: date, firstToken: start, lastToken: start, hasYear: true);
    }
  }

  final numeric = _dateToken.firstMatch(token);
  if (numeric != null) {
    final day = int.parse(numeric.group(1)!);
    final month = int.parse(numeric.group(2)!);
    final yearText = numeric.group(3);
    var year = yearText == null ? now.year : int.parse(yearText);
    if (year < 100) year += 2000;
    var date = _safeDate(year, month, day);
    if (date == null) return null;
    if (yearText == null && date.isBefore(_dayStart(now))) {
      date = _safeDate(year + 1, month, day) ?? date;
    }
    var first = start;
    var last = start;
    if (start > 0 && !used[start - 1] && words[start - 1] == 'on') first--;
    if (start + 1 < words.length &&
        !used[start + 1] &&
        const {'ko', 'को'}.contains(words[start + 1])) {
      last++;
    }
    TextNormalizer.markRange(used, first, last);
    return FoundDate(date: date, firstToken: first, lastToken: last, hasYear: yearText != null);
  }

  if (p.today.contains(token)) {
    TextNormalizer.markRange(used, start, start);
    return FoundDate(
      date: _dayStart(now),
      firstToken: start,
      lastToken: start,
      hasYear: false,
      impliesNight: token == 'tonight',
    );
  }
  if (p.tomorrow.contains(token)) {
    TextNormalizer.markRange(used, start, start);
    return FoundDate(
      date: _dayStart(now).add(const Duration(days: 1)),
      firstToken: start,
      lastToken: start,
      hasYear: false,
    );
  }
  if (p.dayAfter.contains(token)) {
    TextNormalizer.markRange(used, start, start);
    return FoundDate(
      date: _dayStart(now).add(const Duration(days: 2)),
      firstToken: start,
      lastToken: start,
      hasYear: false,
    );
  }

  final weekday = p.weekdays[token];
  if (weekday != null) {
    var first = start;
    var last = start;
    if (start > 0 && !used[start - 1]) {
      final prev = words[start - 1];
      if (p.nextPrefix.contains(prev) ||
          p.thisPrefix.contains(prev) ||
          const {'on', 'every'}.contains(prev)) {
        first = start - 1;
      }
    }
    if (start + 1 < words.length &&
        !used[start + 1] &&
        const {'ko', 'को'}.contains(words[start + 1])) {
      last = start + 1;
    }
    TextNormalizer.markRange(used, first, last);
    return FoundDate(
      date: _nextWeekday(now, weekday),
      firstToken: first,
      lastToken: last,
      hasYear: false,
    );
  }

  // Named month first (`jan 5`, `january 5 2027`).
  final monthFirst = p.months[token];
  if (monthFirst != null && start + 1 < words.length && !used[start + 1]) {
    final dayRead = NumberParser.readIntAt(words, start + 1, pack: p);
    if (dayRead != null && dayRead.value >= 1 && dayRead.value <= 31) {
      final found = _buildNamedMonthDate(
        words, used, start, start + dayRead.consumed, monthFirst, dayRead.value, now,
      );
      if (found != null) return found;
    }
  }

  // Day number followed by month (`5 jan`), suffix (`5 tarikh`), or ordinal (`5th`).
  final dayRead = NumberParser.readIntAt(words, start, pack: p);
  if (dayRead != null && dayRead.value >= 1 && dayRead.value <= 31) {
    final afterIdx = start + dayRead.consumed;
    final afterWord = afterIdx < words.length && !used[afterIdx] ? words[afterIdx] : '';

    final monthAfter = p.months[afterWord];
    if (monthAfter != null) {
      final found = _buildNamedMonthDate(
        words, used, start, afterIdx, monthAfter, dayRead.value, now,
      );
      if (found != null) return found;
    }

    if (p.dateSuffixes.contains(afterWord)) {
      var first = start;
      var last = afterIdx;
      if (last + 1 < words.length &&
          !used[last + 1] &&
          const {'ko', 'को'}.contains(words[last + 1])) {
        last++;
      }
      if (start > 0 &&
          !used[start - 1] &&
          const {'on', 'ki', 'की', 'को', 'ko'}.contains(words[start - 1])) {
        first--;
      }
      TextNormalizer.markRange(used, first, last);
      return FoundDate(
        date: _nextDayOfMonth(now, dayRead.value),
        firstToken: first,
        lastToken: last,
        hasYear: false,
      );
    }

    if (_ordinalToken.hasMatch(token)) {
      var first = start;
      if (start > 0 && !used[start - 1] && const {'the', 'on'}.contains(words[start - 1])) {
        first--;
        if (first > 0 && !used[first - 1] && words[first - 1] == 'on') first--;
      }
      TextNormalizer.markRange(used, first, start);
      return FoundDate(
        date: _nextDayOfMonth(now, dayRead.value),
        firstToken: first,
        lastToken: start,
        hasYear: false,
      );
    }
  }

  return null;
}

DateTime _nextWeekday(DateTime now, int weekday) {
  final start = _dayStart(now);
  var diff = (weekday - start.weekday + 7) % 7;
  if (diff == 0) diff = 7;
  return start.add(Duration(days: diff));
}

DateTime _nextDayOfMonth(DateTime now, int day) {
  final today = _dayStart(now);
  final sameMonth = _safeDate(now.year, now.month, day);
  if (sameMonth != null && !sameMonth.isBefore(today)) return sameMonth;
  var month = now.month + 1;
  var year = now.year;
  if (month > 12) {
    month = 1;
    year++;
  }
  var candidate = _safeDate(year, month, day);
  while (candidate == null) {
    month++;
    if (month > 12) {
      month = 1;
      year++;
    }
    candidate = _safeDate(year, month, day);
  }
  return candidate;
}
