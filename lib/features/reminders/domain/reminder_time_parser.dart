library;

import '../../../core/nlp/language_pack.dart';
import '../../../core/nlp/number_parser.dart';
import '../../../core/nlp/text_normalizer.dart';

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
  final bool isPeriodOnly;
}

int _applyPeriod(int hour, String period, LanguagePack p) {
  final clean = period.toLowerCase().replaceAll('.', '');
  if (clean == 'am') return hour == 12 ? 0 : hour;
  if (clean == 'pm') return hour < 12 ? hour + 12 : hour;
  if (p.morning.contains(clean)) return hour == 12 ? 0 : hour;
  if (p.night.contains(clean)) {
    if (hour == 12) return 0;
    if (hour >= 1 && hour <= 3) return hour;
    return hour < 12 ? hour + 12 : hour;
  }
  if (p.afternoonEvening.contains(clean)) return hour < 12 ? hour + 12 : hour;
  return hour;
}

/// Finds one time in [words] and marks every consumed token in [used].
FoundTime? findTime(
  List<String> words,
  List<bool> used, {
  LanguagePack? pack,
}) {
  final p = pack ?? LanguagePack.current;
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final found = _readExplicitTimeAt(words, used, i, p);
    if (found != null) return found;
  }
  for (var i = 0; i < words.length; i++) {
    if (used[i]) continue;
    final defaultHour = p.defaultHours[words[i]];
    if (defaultHour == null) continue;
    var first = i;
    var last = i;
    if (i > 0 && !used[i - 1] && const {'at', 'in', 'by'}.contains(words[i - 1])) {
      first--;
    }
    if (i + 1 < words.length &&
        !used[i + 1] &&
        const {'ko', 'को'}.contains(words[i + 1])) {
      last++;
    }
    TextNormalizer.markRange(used, first, last);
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

FoundTime? _readExplicitTimeAt(
  List<String> words,
  List<bool> used,
  int start,
  LanguagePack p,
) {
  final token = TextNormalizer.toAsciiDigits(words[start]);

  // Standalone fraction hour: `dedh baje` = 1:30, `dhai baje` = 2:30.
  final standalone = p.standaloneFractionTimes[token];
  if (standalone != null) {
    final next = start + 1 < words.length && !used[start + 1] ? words[start + 1] : '';
    final prev = start > 0 && !used[start - 1] ? words[start - 1] : '';
    final hasCue =
        p.timeSuffixes.contains(next) ||
        p.defaultHours.containsKey(prev) ||
        p.defaultHours.containsKey(next);
    if (!hasCue) return null;

    var first = start;
    var last = p.timeSuffixes.contains(next) ? start + 1 : start;
    String? period;
    if (p.defaultHours.containsKey(prev)) {
      period = prev;
      first = start - 1;
    } else if (last + 1 < words.length &&
        !used[last + 1] &&
        p.defaultHours.containsKey(words[last + 1])) {
      period = words[last + 1];
      last++;
    }
    final hour = period == null ? standalone.hour : _applyPeriod(standalone.hour, period, p);
    TextNormalizer.markRange(used, first, last);
    return FoundTime(hour: hour, minute: standalone.minute, firstToken: first, lastToken: last);
  }

  // Fraction before the hour: `saade 9` (09:30), `sawa 10` (10:15), `paune 9` (08:45).
  final fracOffset = p.timeFractionMinutes[token];
  if (fracOffset != null && start + 1 < words.length && !used[start + 1]) {
    final hourRead = NumberParser.readIntAt(words, start + 1, pack: p);
    if (hourRead != null && hourRead.value >= 1 && hourRead.value <= 23) {
      var first = start;
      var last = start + hourRead.consumed;
      String? period;

      if (start > 0 && !used[start - 1] && p.defaultHours.containsKey(words[start - 1])) {
        period = words[start - 1];
        first = start - 1;
      }
      if (last + 1 < words.length && !used[last + 1] && p.timeSuffixes.contains(words[last + 1])) {
        last++;
      }
      if (last + 1 < words.length && !used[last + 1]) {
        final after = words[last + 1];
        if (p.amPm.contains(after)) {
          period = after;
          last++;
        } else if (period == null && p.defaultHours.containsKey(after)) {
          period = after;
          last++;
        }
      }
      if (first > 0 && !used[first - 1] && const {'at', 'on', 'by'}.contains(words[first - 1])) {
        first--;
      }

      var baseHour = hourRead.value;
      if (period != null) baseHour = _applyPeriod(baseHour, period, p);
      var total = baseHour * 60 + fracOffset;
      if (total < 0) total += 24 * 60;
      total %= 24 * 60;
      TextNormalizer.markRange(used, first, last);
      return FoundTime(hour: total ~/ 60, minute: total % 60, firstToken: first, lastToken: last);
    }
  }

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
    final wordHour = NumberParser.readIntAt(words, start, pack: p);
    if (wordHour == null || wordHour.value < 1 || wordHour.value > 23) return null;
    rawHour = wordHour.value;
    consumedEnd = start + wordHour.consumed - 1;
  }

  if (rawHour == null || rawHour > 23 || minute > 59) return null;

  final nextIdx = consumedEnd + 1;
  final nextWord = nextIdx < words.length && !used[nextIdx] ? words[nextIdx] : '';
  if (!hasColon &&
      inlinePeriod == null &&
      (p.dateSuffixes.contains(nextWord) || p.months.containsKey(nextWord))) {
    return null;
  }

  var hasBajkar = false;
  if (!hasColon && inlinePeriod == null && p.bajkar.contains(nextWord)) {
    hasBajkar = true;
    consumedEnd = nextIdx;
    final minRead = NumberParser.readIntAt(words, consumedEnd + 1, pack: p);
    if (minRead != null && minRead.value >= 0 && minRead.value <= 59) {
      minute = minRead.value;
      consumedEnd += minRead.consumed;
      if (consumedEnd + 1 < words.length &&
          !used[consumedEnd + 1] &&
          p.minuteUnits.contains(words[consumedEnd + 1])) {
        consumedEnd++;
      }
    }
  }

  var hasSpokenMinute = false;
  if (!hasColon && !hasBajkar && inlinePeriod == null && nextIdx < words.length && !used[nextIdx]) {
    final maybeMin = NumberParser.readIntAt(words, nextIdx, pack: p);
    if (maybeMin != null && maybeMin.value >= 10 && maybeMin.value <= 59) {
      final afterMinIdx = nextIdx + maybeMin.consumed;
      final afterMinWord = afterMinIdx < words.length && !used[afterMinIdx] ? words[afterMinIdx] : '';
      if (p.amPm.contains(afterMinWord) ||
          p.timeSuffixes.contains(afterMinWord) ||
          (start > 0 && !used[start - 1] && const {'at', 'by'}.contains(words[start - 1]))) {
        minute = maybeMin.value;
        consumedEnd = nextIdx + maybeMin.consumed - 1;
        hasSpokenMinute = true;
      }
    }
  }

  final prevWord = start > 0 && !used[start - 1] ? words[start - 1] : '';
  final afterIdx = consumedEnd + 1;
  final afterWord = afterIdx < words.length && !used[afterIdx] ? words[afterIdx] : '';

  final hasNextAmPm = p.amPm.contains(afterWord);
  if (!hasColon &&
      inlinePeriod == null &&
      !hasBajkar &&
      !hasSpokenMinute &&
      !const {'at', 'by'}.contains(prevWord) &&
      !p.defaultHours.containsKey(prevWord) &&
      !p.timeSuffixes.contains(afterWord) &&
      !hasNextAmPm &&
      !p.defaultHours.containsKey(afterWord)) {
    return null;
  }

  if (rawHour == 0 && !hasColon && !p.timeSuffixes.contains(afterWord) && inlinePeriod == null) {
    return null;
  }

  var first = start;
  var last = consumedEnd;
  var period = inlinePeriod;

  if (last + 1 < words.length && !used[last + 1] && p.timeSuffixes.contains(words[last + 1])) {
    last++;
  }
  if (last + 1 < words.length && !used[last + 1] && p.amPm.contains(words[last + 1])) {
    period = words[last + 1].replaceAll('.', '');
    last++;
  }
  if (start > 0 && !used[start - 1] && p.defaultHours.containsKey(words[start - 1])) {
    period ??= words[start - 1];
    first = start - 1;
  }
  if (last + 1 < words.length && !used[last + 1] && p.defaultHours.containsKey(words[last + 1])) {
    period ??= words[last + 1];
    last++;
  }
  if (first > 0 &&
      !used[first - 1] &&
      const {'at', 'by', 'for'}.contains(words[first - 1]) &&
      (words[first - 1] != 'for' || inlinePeriod != null || hasNextAmPm || hasColon)) {
    first--;
  }
  if (last + 1 < words.length && !used[last + 1] && const {'ko', 'को'}.contains(words[last + 1])) {
    last++;
  }

  final adjusted = period == null ? rawHour : _applyPeriod(rawHour, period, p);
  TextNormalizer.markRange(used, first, last);
  return FoundTime(hour: adjusted, minute: minute, firstToken: first, lastToken: last);
}
