library;

/// Date and relative-duration part of the offline reminder & alarm parser.
///
/// Understands:
/// - Relative durations (`in 10 minutes`, `2 ghante baad`, `aadhe ghante baad`,
///   `दस मिनट बाद`, `दो घंटे बाद`, `3 din baad`, `next week`, `agle mahine`)
/// - Numeric dates (`5/1`, `5-01-2027`, `2027-01-05`)
/// - Named months (`5 jan`, `january 5`, `15 august 2027`, `पांच जनवरी`)
/// - Day + date word (`5 tarikh`, `एक तारीख को`, `5th`, `21st`)
/// - Day words (`aaj`, `today`, `tonight`, `kal`, `tomorrow`, `parso`,
///   `day after tomorrow`, `आज`, `कल`, `परसों`)
/// - Weekdays (`monday`, `somvar`, `next monday`, `agle somvar`, `सोमवार`)
import 'reminder_texts.dart';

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

  /// Indexes in the lowered word list that belong to this date.
  final int firstToken;
  final int lastToken;

  /// True when the user explicitly wrote a year.
  final bool hasYear;

  /// Non-null when parsed from a relative duration like `in 10 minutes`.
  final DateTime? exactDueAt;

  /// True when the word was `tonight`.
  final bool impliesNight;
}

DateTime _dayStart(DateTime value) =>
    DateTime(value.year, value.month, value.day);

DateTime? _safeDate(int year, int month, int day) {
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  final date = DateTime(year, month, day);
  if (date.month != month || date.day != day) return null;
  return date;
}

/// Finds one date or relative duration in [words] and marks its tokens in [used].
FoundDate? findDate(List<String> words, List<bool> used, DateTime now) {
  // Pass 1: relative durations (`in 10 minutes`, `2 ghante baad`, `next week`).
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final dur = _readDurationAt(words, used, i, now);
    if (dur != null) return dur;
  }

  // Pass 2: explicit calendar dates, day words and weekdays.
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final found = _readDateAt(words, used, i, now);
    if (found != null) return found;
  }
  return null;
}

FoundDate? _readDurationAt(
  List<String> words,
  List<bool> used,
  int start,
  DateTime now,
) {
  // "next week" / "agle hafte" / "next month" / "agle mahine".
  if (ReminderTexts.nextWeekPrefix.contains(words[start]) &&
      start + 1 < words.length &&
      !used[start + 1]) {
    final unit = words[start + 1];
    if (ReminderTexts.weekWords.contains(unit)) {
      _mark(used, start, start + 1);
      final target = _dayStart(now).add(const Duration(days: 7));
      return FoundDate(
        date: target,
        firstToken: start,
        lastToken: start + 1,
        hasYear: false,
      );
    }
    if (ReminderTexts.monthWords.contains(unit)) {
      _mark(used, start, start + 1);
      final target = DateTime(now.year, now.month + 1, now.day);
      return FoundDate(
        date: target,
        firstToken: start,
        lastToken: start + 1,
        hasYear: false,
      );
    }
  }

  // Optional prefix: "in 10 minutes", "after 2 hours", "within 1 day".
  var idx = start;
  final hasPrefix = ReminderTexts.durationPrefix.contains(words[idx]);
  if (hasPrefix) idx++;
  if (idx >= words.length || used[idx]) return null;

  final num = ReminderTexts.readDurationNumberAt(words, idx);
  if (num == null || num.value <= 0) return null;

  final unitIdx = idx + num.consumed;
  if (unitIdx >= words.length || used[unitIdx]) return null;
  final unit = words[unitIdx];

  // Check if followed by a Hindi/English suffix like "baad", "mein", "ke baad".
  var endIdx = unitIdx;
  var hasSuffix = false;
  if (endIdx + 1 < words.length && !used[endIdx + 1]) {
    if (words[endIdx + 1] == 'ke' &&
        endIdx + 2 < words.length &&
        !used[endIdx + 2] &&
        ReminderTexts.durationSuffix.contains(words[endIdx + 2])) {
      endIdx += 2;
      hasSuffix = true;
    } else if (ReminderTexts.durationSuffix.contains(words[endIdx + 1])) {
      endIdx++;
      hasSuffix = true;
    }
  }

  // Avoid matching a bare number + unit inside a task title unless a duration
  // prefix/suffix is present (`in 10 minutes` or `10 minute baad`).
  if (!hasPrefix && !hasSuffix) return null;

  DateTime? exactDue;
  DateTime? dayOnly;
  if (ReminderTexts.minuteUnits.contains(unit)) {
    exactDue = now.add(Duration(seconds: (num.value * 60).round()));
    dayOnly = _dayStart(exactDue);
  } else if (ReminderTexts.hourUnits.contains(unit)) {
    exactDue = now.add(Duration(seconds: (num.value * 3600).round()));
    dayOnly = _dayStart(exactDue);
  } else if (ReminderTexts.dayUnits.contains(unit)) {
    dayOnly = _dayStart(now).add(Duration(days: num.value.round()));
  } else if (ReminderTexts.weekWords.contains(unit)) {
    dayOnly = _dayStart(now).add(Duration(days: (num.value * 7).round()));
  } else if (ReminderTexts.monthWords.contains(unit)) {
    dayOnly = DateTime(now.year, now.month + num.value.round(), now.day);
  } else {
    return null;
  }

  _mark(used, start, endIdx);
  return FoundDate(
    date: dayOnly,
    exactDueAt: exactDue,
    firstToken: start,
    lastToken: endIdx,
    hasYear: false,
  );
}

FoundDate? _readDateAt(
  List<String> words,
  List<bool> used,
  int start,
  DateTime now,
) {
  final token = ReminderTexts.toAsciiDigits(words[start]);

  // "day after tomorrow".
  if (token == 'day' &&
      start + 2 < words.length &&
      words[start + 1] == 'after' &&
      words[start + 2] == 'tomorrow' &&
      !used[start + 1] &&
      !used[start + 2]) {
    _mark(used, start, start + 2);
    return FoundDate(
      date: _dayStart(now).add(const Duration(days: 2)),
      firstToken: start,
      lastToken: start + 2,
      hasYear: false,
    );
  }

  // ISO numeric date: `2027-01-05` or `2027/01/05`.
  final iso = _isoDateToken.firstMatch(token);
  if (iso != null) {
    final year = int.parse(iso.group(1)!);
    final month = int.parse(iso.group(2)!);
    final day = int.parse(iso.group(3)!);
    final date = _safeDate(year, month, day);
    if (date != null) {
      _mark(used, start, start);
      return FoundDate(
        date: date,
        firstToken: start,
        lastToken: start,
        hasYear: true,
      );
    }
  }

  // Numeric date: `5/1`, `5-1`, `5/01/2027`, `05-01-27`.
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
      final next = _safeDate(year + 1, month, day);
      if (next != null) date = next;
    }
    var last = start;
    if (start > 0 && !used[start - 1] && words[start - 1] == 'on') {
      used[start - 1] = true;
    }
    if (start + 1 < words.length &&
        !used[start + 1] &&
        const {'ko', 'को'}.contains(words[start + 1])) {
      used[start + 1] = true;
      last = start + 1;
    }
    _mark(used, start, start);
    return FoundDate(
      date: date,
      firstToken: start,
      lastToken: last,
      hasYear: yearText != null,
    );
  }

  // Day words: today, tonight, tomorrow, day after tomorrow.
  if (ReminderTexts.todayWords.contains(token)) {
    _mark(used, start, start);
    return FoundDate(
      date: _dayStart(now),
      firstToken: start,
      lastToken: start,
      hasYear: false,
      impliesNight: token == 'tonight',
    );
  }
  if (ReminderTexts.tomorrowWords.contains(token)) {
    _mark(used, start, start);
    return FoundDate(
      date: _dayStart(now).add(const Duration(days: 1)),
      firstToken: start,
      lastToken: start,
      hasYear: false,
    );
  }
  if (ReminderTexts.dayAfterWords.contains(token)) {
    _mark(used, start, start);
    return FoundDate(
      date: _dayStart(now).add(const Duration(days: 2)),
      firstToken: start,
      lastToken: start,
      hasYear: false,
    );
  }

  // Weekday with optional `next`/`agle`/`this`/`is`/`on` prefix and `ko` suffix.
  final weekday = ReminderTexts.weekdays[token];
  if (weekday != null) {
    var first = start;
    var last = start;
    if (start > 0 && !used[start - 1]) {
      final prev = words[start - 1];
      if (ReminderTexts.nextWeekPrefix.contains(prev) ||
          ReminderTexts.thisWeekPrefix.contains(prev) ||
          const {'on', 'every'}.contains(prev)) {
        used[start - 1] = true;
        first = start - 1;
      }
    }
    _mark(used, start, start);
    if (start + 1 < words.length &&
        !used[start + 1] &&
        const {'ko', 'को'}.contains(words[start + 1])) {
      used[start + 1] = true;
      last = start + 1;
    }
    return FoundDate(
      date: _nextWeekday(now, weekday),
      firstToken: first,
      lastToken: last,
      hasYear: false,
    );
  }

  // Named month first: `jan 5`, `january 5 2027`, `jan 5th`.
  final monthFirst = ReminderTexts.months[token];
  if (monthFirst != null && start + 1 < words.length && !used[start + 1]) {
    final dayRead = ReminderTexts.readIntAt(words, start + 1);
    if (dayRead != null && dayRead.value >= 1 && dayRead.value <= 31) {
      var last = start + dayRead.consumed;
      var year = now.year;
      var hasYear = false;
      if (last + 1 < words.length && !used[last + 1]) {
        final yearVal = int.tryParse(
          ReminderTexts.toAsciiDigits(words[last + 1]),
        );
        if (yearVal != null && yearVal >= 2000 && yearVal <= 2100) {
          year = yearVal;
          hasYear = true;
          last++;
        }
      }
      var date = _safeDate(year, monthFirst, dayRead.value);
      if (date != null) {
        if (!hasYear && date.isBefore(_dayStart(now))) {
          date = _safeDate(year + 1, monthFirst, dayRead.value) ?? date;
        }
        var first = start;
        if (start > 0 && !used[start - 1] && words[start - 1] == 'on') {
          used[start - 1] = true;
          first = start - 1;
        }
        _mark(used, start, last);
        return FoundDate(
          date: date,
          firstToken: first,
          lastToken: last,
          hasYear: hasYear,
        );
      }
    }
  }

  // Day number followed by a named month (`5 jan`, `15 august 2027`, `पांच जनवरी`)
  // or date suffix (`5 tarikh`, `एक तारीख को`) or standalone ordinal (`5th`, `21st`).
  final dayRead = ReminderTexts.readIntAt(words, start);
  if (dayRead != null && dayRead.value >= 1 && dayRead.value <= 31) {
    final afterIdx = start + dayRead.consumed;
    final afterWord = afterIdx < words.length && !used[afterIdx]
        ? words[afterIdx]
        : '';

    // `5 jan` / `15 august 2027` / `पांच जनवरी`.
    final monthAfter = ReminderTexts.months[afterWord];
    if (monthAfter != null) {
      var last = afterIdx;
      var year = now.year;
      var hasYear = false;
      if (last + 1 < words.length && !used[last + 1]) {
        final yearVal = int.tryParse(
          ReminderTexts.toAsciiDigits(words[last + 1]),
        );
        if (yearVal != null && yearVal >= 2000 && yearVal <= 2100) {
          year = yearVal;
          hasYear = true;
          last++;
        }
      }
      var date = _safeDate(year, monthAfter, dayRead.value);
      if (date != null) {
        if (!hasYear && date.isBefore(_dayStart(now))) {
          date = _safeDate(year + 1, monthAfter, dayRead.value) ?? date;
        }
        var first = start;
        if (start > 0 && !used[start - 1] && words[start - 1] == 'on') {
          used[start - 1] = true;
          first = start - 1;
        }
        _mark(used, start, last);
        return FoundDate(
          date: date,
          firstToken: first,
          lastToken: last,
          hasYear: hasYear,
        );
      }
    }

    // `5 tarikh` / `1 tarikh ko` / `एक तारीख को`.
    if (ReminderTexts.dateSuffixes.contains(afterWord)) {
      var last = afterIdx;
      if (last + 1 < words.length &&
          !used[last + 1] &&
          const {'ko', 'को'}.contains(words[last + 1])) {
        last++;
      }
      var first = start;
      if (start > 0 &&
          !used[start - 1] &&
          const {'on', 'ki', 'की', 'को', 'ko'}.contains(words[start - 1])) {
        first = start - 1;
      }
      _mark(used, first, last);
      return FoundDate(
        date: _nextDayOfMonth(now, dayRead.value),
        firstToken: first,
        lastToken: last,
        hasYear: false,
      );
    }

    // Standalone English ordinal (`on the 5th`, `21st`).
    if (_ordinalToken.hasMatch(token)) {
      var first = start;
      if (start > 0 &&
          !used[start - 1] &&
          const {'the', 'on'}.contains(words[start - 1])) {
        first = start - 1;
        if (first > 0 && !used[first - 1] && words[first - 1] == 'on') {
          first--;
        }
      }
      _mark(used, first, start);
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

void _mark(List<bool> used, int first, int last) {
  for (var i = first; i <= last; i++) {
    if (i >= 0 && i < used.length) used[i] = true;
  }
}

final _isoDateToken = RegExp(r'^(\d{4})[\/\-](\d{1,2})[\/\-](\d{1,2})$');
final _dateToken = RegExp(r'^(\d{1,2})[\/\-](\d{1,2})(?:[\/\-](\d{2,4}))?$');
final _ordinalToken = RegExp(r'^\d{1,2}(?:st|nd|rd|th)$');

DateTime _nextWeekday(DateTime now, int weekday) {
  final start = _dayStart(now);
  var diff = (weekday - start.weekday + 7) % 7;
  if (diff == 0) diff = 7;
  return start.add(Duration(days: diff));
}

/// The next date that is today or later on [day] of some month.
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
