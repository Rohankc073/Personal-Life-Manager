import '../money/money.dart';
import 'language_pack.dart';
import 'text_normalizer.dart';

/// Shared number, duration, and money-amount parser driven by [LanguagePack].
abstract final class NumberParser {
  static final _ordinalOrInt = RegExp(r'^(\d{1,4})(?:st|nd|rd|th)?$');
  static final _compact = RegExp(
    r'^(\d+(?:\.\d{1,2})?)(k|thousand|lakh|lac|l|cr|crore)$',
    caseSensitive: false,
  );

  /// Parses an integer (digits, Devanagari digits, ordinal like `5th`, single
  /// word, or English tens+ones like `twenty five`) starting at [start].
  static ({int value, int consumed})? readIntAt(
    List<String> words,
    int start, {
    bool allowArticles = false,
    LanguagePack? pack,
  }) {
    if (start < 0 || start >= words.length) return null;
    final p = pack ?? LanguagePack.current;
    final token = TextNormalizer.toAsciiDigits(words[start]);
    if (!allowArticles && (token == 'a' || token == 'an')) return null;

    final ordinal = _ordinalOrInt.firstMatch(token);
    if (ordinal != null) {
      final value = int.tryParse(ordinal.group(1)!);
      if (value != null) return (value: value, consumed: 1);
    }

    final first = p.integers[token];
    if (first == null) return null;

    if (p.englishTens.contains(token) && start + 1 < words.length) {
      final next = p.integers[words[start + 1]];
      if (next != null && next >= 1 && next <= 9) {
        return (value: first + next, consumed: 2);
      }
    }
    return (value: first, consumed: 1);
  }

  /// Parses a fractional or whole duration number (`half an`, `aadhe`, `2`).
  static ({double value, int consumed})? readDurationNumberAt(
    List<String> words,
    int start, {
    LanguagePack? pack,
  }) {
    if (start < 0 || start >= words.length) return null;
    final p = pack ?? LanguagePack.current;
    final token = words[start];
    final frac = p.durationFractions[token];
    if (frac != null) {
      var consumed = 1;
      if (token == 'half' &&
          start + 1 < words.length &&
          words[start + 1] == 'an') {
        consumed = 2;
      }
      return (value: frac, consumed: consumed);
    }
    final whole = readIntAt(words, start, allowArticles: true, pack: p);
    if (whole == null) return null;
    return (value: whole.value.toDouble(), consumed: whole.consumed);
  }

  /// Strips currency markers attached to a digit token (`rs.200`, `200/-`).
  static String cleanMoneyToken(String word) => word.replaceAll(
    RegExp(r'^(₹|rs\.?|inr)|(rs|/-|₹|\.)$', caseSensitive: false),
    '',
  );

  /// Parses a single digit/compact token into paise (`15k`, `1,500`, `12.5`).
  static int? parseMoneyDigits(String word) {
    final raw = cleanMoneyToken(word);
    final compact = _compact.firstMatch(raw);
    if (compact != null) {
      final base = parsePaise(compact[1]!);
      if (base == null) return null;
      final mult = switch (compact[2]!.toLowerCase()) {
        'k' || 'thousand' => 1000,
        'lakh' || 'lac' || 'l' => 100000,
        'cr' || 'crore' => 10000000,
        _ => 1,
      };
      return base * mult;
    }
    return parsePaise(raw.replaceAll(RegExp(r'^[.,]+|[.,]+$'), ''));
  }

  /// Parses one money phrase starting at [start] into paise:
  /// `200`, `15k`, `sau`, `do sau`, `sabah sau`, `paune do sau`,
  /// `2 hazaar paanch sau`, `ek sau do rupaye`.
  static ({int amount, int end})? readMoneyAmountAt(
    List<String> words,
    int start, {
    LanguagePack? pack,
  }) {
    final p = pack ?? LanguagePack.current;
    String at(int i) => i < words.length ? words[i] : '';
    final first = words[start];

    final less = p.quarterLess.contains(first);
    final more = p.quarterMore.contains(first);
    if (less || more) {
      final next = at(start + 1);
      final multiplier = p.multipliers[next];
      if (multiplier != null) {
        final base = 100 * multiplier;
        final delta = base ~/ 4;
        return (amount: less ? base - delta : base + delta, end: start + 2);
      }
      final nextWord = p.moneyPaise[next];
      if (nextWord != null) {
        final multiplierAfter = p.multipliers[at(start + 2)];
        final unit = multiplierAfter ?? 1;
        final base = nextWord * unit;
        final delta = (100 * unit) ~/ 4;
        return (
          amount: less ? base - delta : base + delta,
          end: start + 2 + (multiplierAfter == null ? 0 : 1),
        );
      }
      if (parseMoneyDigits(next) != null) return null;
      if (!p.moneyPaise.containsKey(first)) return null;
    }

    var i = start;
    var total = 0;
    var current = 0;
    var consumed = 0;
    var lastWasMultiplier = false;
    var lastWasConnector = false;

    while (i < words.length) {
      final token = words[i];
      if (p.connectors.contains(token)) {
        if (consumed == 0 || !_startsMoneyNumber(at(i + 1), p)) break;
        lastWasConnector = true;
        lastWasMultiplier = false;
        i++;
        continue;
      }

      final multiplier = p.multipliers[token];
      if (multiplier != null) {
        if (multiplier == 100) {
          current = (current == 0 ? 100 : current) * 100;
        } else {
          total += (current == 0 ? 100 : current) * multiplier;
          current = 0;
        }
        consumed++;
        lastWasMultiplier = true;
        lastWasConnector = false;
        i++;
        continue;
      }

      final digits = parseMoneyDigits(token);
      final value = digits ?? p.moneyPaise[token];
      if (value == null) break;

      // "do" after an amount usually means "give", unless followed by currency.
      if (token == 'do' && consumed > 0 && !lastWasConnector) {
        final next = at(i + 1);
        if (!p.rupee.contains(next) && !p.money.contains(next)) break;
      }

      // Do not merge two separate digit amounts like "500 200".
      if (digits != null &&
          consumed > 0 &&
          !lastWasMultiplier &&
          !lastWasConnector) {
        break;
      }

      current += value;
      consumed++;
      lastWasMultiplier = false;
      lastWasConnector = false;
      i++;
    }
    if (consumed == 0) return null;
    return (amount: total + current, end: i);
  }

  static bool _startsMoneyNumber(String token, LanguagePack p) {
    if (token.isEmpty) return false;
    return parseMoneyDigits(token) != null ||
        p.multipliers.containsKey(token) ||
        p.moneyPaise.containsKey(token) ||
        p.quarterLess.contains(token) ||
        p.quarterMore.contains(token);
  }
}
