library;

/// Time part of the offline reminder & alarm parser.
///
/// Handles:
/// - Colon/dot times (`6:30 pm`, `18:30`, `12:15am`, `6.30 pm`)
/// - Hindi/Hinglish word & Devanagari numbers (`आठ बजे`, `six pm`, `ten thirty`)
/// - Hindi fractions (`saade 9` = 09:30, `sawa 10` = 10:15, `paune 9` = 08:45,
///   `dedh baje` = 01:30, `dhai baje` = 02:30)
/// - `bajkar` (`आठ बजकर पंद्रह मिनट`, `7 bajke 30`)
/// - Period words (`subah`, `dopahar`, `shaam`, `raat`, `morning`, `evening`,
///   `afternoon`, `night`, `सुबह`, `दोपहर`, `शाम`, `रात`) with or without an hour.
///
/// Every token belonging to the matched time is marked in `used`.
import 'reminder_texts.dart';

final _timeToken = RegExp(
  r'^(\d{1,2})(?:[:.](\d{2}))?(am|pm|a\.m\.?|p\.m\.?)?$',
  caseSensitive: false,
);

/// One found time.
class FoundTime {
  const FoundTime({
    required this.hour,
    required this.minute,
    required this.firstToken,
    required this.lastToken,
    this.isPeriodOnly = false,
  });

  final int hour;
  final int minute;
  final int firstToken;
  final int lastToken;

  /// True when only a period word like `shaam` was spoken (no numeric hour).
  final bool isPeriodOnly;
}

int _applyPeriod(int hour, String period) {
  final p = period.toLowerCase().replaceAll('.', '');
  if (p == 'am') return hour == 12 ? 0 : hour;
  if (p == 'pm') return hour < 12 ? hour + 12 : hour;
  if (ReminderTexts.morningWords.contains(p)) {
    return hour == 12 ? 0 : hour;
  }
  if (ReminderTexts.nightWords.contains(p)) {
    if (hour == 12) return 0;
    // "raat 1 baje", "raat 2 baje", "raat 3 baje" are after midnight.
    if (hour >= 1 && hour <= 3) return hour;
    return hour < 12 ? hour + 12 : hour;
  }
  if (ReminderTexts.afternoonEveningWords.contains(p)) {
    return hour < 12 ? hour + 12 : hour;
  }
  return hour;
}

/// Finds one time in [words] and marks every consumed token in [used].
FoundTime? findTime(List<String> words, List<bool> used) {
  // Pass 1: explicit times (fractions, colon times, hour + suffix/period).
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final found = _readExplicitTimeAt(words, used, i);
    if (found != null) return found;
  }

  // Pass 2: standalone time-of-day word (`kal shaam gym`, `subah walk`).
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final defaultHour = ReminderTexts.dayWordDefaultHours[words[i]];
    if (defaultHour == null) continue;
    var first = i;
    var last = i;
    if (i > 0 && !used[i - 1] && const {'at', 'in', 'by'}.contains(words[i - 1])) {
      first = i - 1;
    }
    if (i + 1 < words.length &&
        !used[i + 1] &&
        const {'ko', 'को'}.contains(words[i + 1])) {
      last = i + 1;
    }
    _mark(used, first, last);
    return FoundTime(
      hour: defaultHour,
      minute: 0,
      firstToken: first,
      lastToken: last,
      isPeriodOnly: true,
    );
  }

  return null;
}

FoundTime? _readExplicitTimeAt(List<String> words, List<bool> used, int start) {
  final token = ReminderTexts.toAsciiDigits(words[start]);

  // Standalone Hindi fraction hour: `dedh baje` = 1:30, `dhai baje` = 2:30.
  final standalone = ReminderTexts.standaloneFractionTimes[token];
  if (standalone != null) {
    final next = start + 1 < words.length && !used[start + 1]
        ? words[start + 1]
        : '';
    final prev = start > 0 && !used[start - 1] ? words[start - 1] : '';
    final hasCue =
        ReminderTexts.timeSuffixes.contains(next) ||
        ReminderTexts.dayWordDefaultHours.containsKey(prev) ||
        ReminderTexts.dayWordDefaultHours.containsKey(next);
    if (!hasCue) return null;

    var first = start;
    var last = start;
    String? period;
    if (ReminderTexts.timeSuffixes.contains(next)) last = start + 1;
    if (ReminderTexts.dayWordDefaultHours.containsKey(prev)) {
      period = prev;
      first = start - 1;
    } else if (last + 1 < words.length &&
        !used[last + 1] &&
        ReminderTexts.dayWordDefaultHours.containsKey(words[last + 1])) {
      period = words[last + 1];
      last++;
    }
    final hour = period == null
        ? standalone.hour
        : _applyPeriod(standalone.hour, period);
    _mark(used, first, last);
    return FoundTime(
      hour: hour,
      minute: standalone.minute,
      firstToken: first,
      lastToken: last,
    );
  }

  // Hindi fraction before the hour: `saade 9` (09:30), `sawa 10` (10:15),
  // `paune 9` (08:45), `साढ़े आठ बजे` (08:30).
  final fracOffset = ReminderTexts.fractionMinutes[token];
  if (fracOffset != null && start + 1 < words.length && !used[start + 1]) {
    final hourRead = ReminderTexts.readIntAt(words, start + 1);
    if (hourRead != null && hourRead.value >= 1 && hourRead.value <= 23) {
      var first = start;
      var last = start + hourRead.consumed;
      String? period;

      // Optional period word before the fraction (`raat paune 9`).
      if (start > 0 && !used[start - 1]) {
        final prev = words[start - 1];
        if (ReminderTexts.dayWordDefaultHours.containsKey(prev)) {
          period = prev;
          first = start - 1;
        }
      }

      // Optional `baje` / `am` / `pm` / period after the hour.
      if (last + 1 < words.length && !used[last + 1]) {
        final after = words[last + 1];
        if (ReminderTexts.timeSuffixes.contains(after)) {
          last++;
        }
      }
      if (last + 1 < words.length && !used[last + 1]) {
        final after = words[last + 1];
        if (ReminderTexts.amPmWords.contains(after)) {
          period = after;
          last++;
        } else if (period == null &&
            ReminderTexts.dayWordDefaultHours.containsKey(after)) {
          period = after;
          last++;
        }
      }
      if (first > 0 &&
          !used[first - 1] &&
          const {'at', 'on', 'by'}.contains(words[first - 1])) {
        first--;
      }

      var baseHour = hourRead.value;
      if (period != null) baseHour = _applyPeriod(baseHour, period);
      var totalMinutes = baseHour * 60 + fracOffset;
      if (totalMinutes < 0) totalMinutes += 24 * 60;
      totalMinutes %= 24 * 60;
      _mark(used, first, last);
      return FoundTime(
        hour: totalMinutes ~/ 60,
        minute: totalMinutes % 60,
        firstToken: first,
        lastToken: last,
      );
    }
  }

  // Regex token: `6`, `6:30`, `6pm`, `6:30pm`, `12:15`.
  final match = _timeToken.firstMatch(token);
  int? rawHour;
  var minute = 0;
  var consumedEnd = start;
  var hasColon = false;
  String? inlinePeriod;

  if (match != null) {
    rawHour = int.tryParse(match.group(1)!);
    minute = int.tryParse(match.group(2) ?? '0') ?? 0;
    hasColon = match.group(2) != null;
    inlinePeriod = match.group(3)?.toLowerCase().replaceAll('.', '');
  } else {
    // Word hour (e.g. `आठ`, `eight`, `six`).
    final wordHour = ReminderTexts.readIntAt(words, start);
    if (wordHour == null || wordHour.value < 1 || wordHour.value > 23) {
      return null;
    }
    rawHour = wordHour.value;
    consumedEnd = start + wordHour.consumed - 1;
  }

  if (rawHour == null || rawHour > 23 || minute > 59) return null;

  // Reject bare numbers that belong to a date (`5 tarikh`) or money (`500`).
  final nextIdx = consumedEnd + 1;
  final nextWord = nextIdx < words.length && !used[nextIdx]
      ? words[nextIdx]
      : '';
  if (!hasColon &&
      inlinePeriod == null &&
      (ReminderTexts.dateSuffixes.contains(nextWord) ||
          ReminderTexts.months.containsKey(nextWord))) {
    return null;
  }

  // Optional Hindi `bajkar` minutes: `aath bajkar bees minute`.
  var hasBajkar = false;
  if (!hasColon &&
      inlinePeriod == null &&
      ReminderTexts.bajkarWords.contains(nextWord)) {
    hasBajkar = true;
    consumedEnd = nextIdx;
    final minRead = ReminderTexts.readIntAt(words, consumedEnd + 1);
    if (minRead != null && minRead.value >= 0 && minRead.value <= 59) {
      minute = minRead.value;
      consumedEnd += minRead.consumed;
      if (consumedEnd + 1 < words.length &&
          !used[consumedEnd + 1] &&
          ReminderTexts.minuteUnits.contains(words[consumedEnd + 1])) {
        consumedEnd++;
      }
    }
  }

  // Optional spoken minute right after word/digit hour: `six thirty pm`, `6 30 pm`.
  var hasSpokenMinute = false;
  if (!hasColon && !hasBajkar && inlinePeriod == null && nextIdx < words.length && !used[nextIdx]) {
    final maybeMin = ReminderTexts.readIntAt(words, nextIdx);
    if (maybeMin != null && maybeMin.value >= 10 && maybeMin.value <= 59) {
      final afterMinIdx = nextIdx + maybeMin.consumed;
      final afterMinWord = afterMinIdx < words.length && !used[afterMinIdx]
          ? words[afterMinIdx]
          : '';
      if (ReminderTexts.amPmWords.contains(afterMinWord) ||
          ReminderTexts.timeSuffixes.contains(afterMinWord) ||
          (start > 0 && !used[start - 1] && const {'at', 'by'}.contains(words[start - 1]))) {
        minute = maybeMin.value;
        consumedEnd = nextIdx + maybeMin.consumed - 1;
        hasSpokenMinute = true;
      }
    }
  }

  final prevWord = start > 0 && !used[start - 1] ? words[start - 1] : '';
  final afterIdx = consumedEnd + 1;
  final afterWord = afterIdx < words.length && !used[afterIdx]
      ? words[afterIdx]
      : '';

  final hasPrevAt = const {'at', 'by'}.contains(prevWord);
  final hasPrevPeriod = ReminderTexts.dayWordDefaultHours.containsKey(prevWord);
  final hasNextSuffix = ReminderTexts.timeSuffixes.contains(afterWord);
  final hasNextAmPm = ReminderTexts.amPmWords.contains(afterWord);
  final hasNextPeriod = ReminderTexts.dayWordDefaultHours.containsKey(afterWord);

  if (!hasColon &&
      inlinePeriod == null &&
      !hasBajkar &&
      !hasSpokenMinute &&
      !hasPrevAt &&
      !hasPrevPeriod &&
      !hasNextSuffix &&
      !hasNextAmPm &&
      !hasNextPeriod) {
    return null;
  }

  // `12:00` or `6:30` can't have minute > 59; plain hour must be 0..23.
  if (rawHour == 0 && !hasColon && !hasNextSuffix && inlinePeriod == null) {
    return null;
  }

  var first = start;
  var last = consumedEnd;
  var period = inlinePeriod;

  // Consume optional `baje` / `bje` / `बजे` / `oclock` right after the number.
  if (last + 1 < words.length &&
      !used[last + 1] &&
      ReminderTexts.timeSuffixes.contains(words[last + 1])) {
    last++;
  }

  // Consume `am`/`pm` right after the number (wins over a period word before it).
  if (last + 1 < words.length &&
      !used[last + 1] &&
      ReminderTexts.amPmWords.contains(words[last + 1])) {
    period = words[last + 1].replaceAll('.', '');
    last++;
  }

  // Consume period word before the hour (`subah 8 baje`, `shaam 6 baje`).
  if (start > 0 &&
      !used[start - 1] &&
      ReminderTexts.dayWordDefaultHours.containsKey(words[start - 1])) {
    period ??= words[start - 1];
    first = start - 1;
  }

  // Consume period word after `baje` (`8 baje subah`, `6 baje shaam`).
  if (last + 1 < words.length &&
      !used[last + 1] &&
      ReminderTexts.dayWordDefaultHours.containsKey(words[last + 1])) {
    period ??= words[last + 1];
    last++;
  }

  // Consume leading preposition (`at 6 pm`, `by 5:30 pm`, `for 7 am`).
  if (first > 0 &&
      !used[first - 1] &&
      const {'at', 'by', 'for'}.contains(words[first - 1])) {
    // Only consume `for` when it's strictly right before a time.
    if (words[first - 1] != 'for' || inlinePeriod != null || hasNextAmPm || hasColon) {
      first--;
    }
  }

  // Consume trailing `ko` (`8 baje ko`, `शाम छह बजे को`).
  if (last + 1 < words.length &&
      !used[last + 1] &&
      const {'ko', 'को'}.contains(words[last + 1])) {
    last++;
  }

  final adjustedHour = period == null ? rawHour : _applyPeriod(rawHour, period);
  _mark(used, first, last);
  return FoundTime(
    hour: adjustedHour,
    minute: minute,
    firstToken: first,
    lastToken: last,
  );
}

void _mark(List<bool> used, int first, int last) {
  for (var i = first; i <= last; i++) {
    if (i >= 0 && i < used.length) used[i] = true;
  }
}
