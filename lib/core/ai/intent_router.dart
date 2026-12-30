import '../nlp/language_pack.dart';
import '../nlp/number_parser.dart';

enum IntentType { ledger, reminder, journal, decision }

/// lena = receivable (green), dena = payable (red).
enum EntryType { lena, dena, expense }

class ParsedIntent {
  const ParsedIntent(
    this.intent, {
    this.amountPaise,
    this.contactName,
    this.entryType,
  });

  final IntentType intent;
  final int? amountPaise;
  final String? contactName;

  /// Null when the direction is unclear; the user must pick it.
  final EntryType? entryType;

  /// True when a ledger entry is missing something a fallback could fill.
  bool get needsHelp =>
      intent == IntentType.ledger &&
      (amountPaise == null ||
          entryType == null ||
          (contactName == null && entryType != EntryType.expense));
}

/// Offline keyword router driven by [LanguagePack] (`assets/nlp/hi_en.json`).
/// Matches whole words only. Results are suggestions for confirmation.
abstract final class IntentRouter {
  /// Longer sentences are treated as a day's narration.
  static const _narrationWords = 30;

  static List<String> _splitFused(String token, LanguagePack p) {
    final out = <String>[];
    var rest = token;
    while (true) {
      var changed = false;
      for (final prefix in p.fusedPrefixes) {
        if (rest.length <= prefix.length || !rest.startsWith(prefix)) continue;
        final tail = rest.substring(prefix.length);
        if (p.fusedTails.contains(tail)) {
          out.add(prefix);
          rest = tail;
          changed = true;
          break;
        }
      }
      if (!changed) break;
    }
    out.add(rest);
    return out;
  }

  static List<String> _words(String input, LanguagePack p) {
    final raw = input
        .toLowerCase()
        .split(RegExp(r'\s+|[!?;:।"()]+|[.,](?!\d)'))
        .where((w) => w.isNotEmpty);
    return [for (final token in raw) ..._splitFused(token, p)];
  }

  static ParsedIntent parse(String input, {LanguagePack? pack}) {
    final p = pack ?? LanguagePack.current;
    final words = _words(input, p);
    final text = ' ${words.join(' ')} ';
    bool has(List<String> keys) => keys.any((k) => text.contains(' $k '));

    if (has(p.decision)) return const ParsedIntent(IntentType.decision);
    if (words.length > _narrationWords) {
      return const ParsedIntent(IntentType.journal);
    }

    final amount = _amount(words, p);
    final happened = amount != null && (has(p.gave) || has(p.took));
    final owesMoney =
        (has(p.money) || has(p.udhaar) || has(p.owed)) &&
        (has(p.toTake) || has(p.toGive) || has(p.ledger));

    // A clear reminder phrase wins, unless money already changed hands.
    if (!happened &&
        (has(p.strongReminder) ||
            (has(p.dateWords) && !owesMoney && !_looksLikeLedger(text, has, p)))) {
      return ParsedIntent(IntentType.reminder, amountPaise: amount);
    }

    final looksLedger = _looksLikeLedger(text, has, p);
    if (amount == null && !has(p.udhaar) && !owesMoney) {
      return const ParsedIntent(IntentType.journal);
    }
    if (!looksLedger && !owesMoney && !text.contains('₹')) {
      return const ParsedIntent(IntentType.journal);
    }

    final type = _direction(words, has, p);
    return ParsedIntent(
      IntentType.ledger,
      amountPaise: amount,
      contactName: type == EntryType.expense ? null : _contact(words, p),
      entryType: type,
    );
  }

  static bool _looksLikeLedger(
    String text,
    bool Function(List<String>) has,
    LanguagePack p,
  ) => has(p.ledger) || text.contains('₹') || has(p.money);

  static int? _value(String word, LanguagePack p) =>
      NumberParser.parseMoneyDigits(word) ?? p.moneyPaise[word];

  /// First money amount in paise, skipping times (`5 baje`) and dates (`10 tarikh`).
  static int? _amount(List<String> words, LanguagePack p) {
    for (var i = 0; i < words.length; i++) {
      final found = NumberParser.readMoneyAmountAt(words, i, pack: p);
      if (found == null) continue;
      final next = found.end < words.length ? words[found.end] : '';
      if (p.timeWords.contains(next)) continue;
      return found.amount;
    }
    return null;
  }

  static bool _isNameWord(String w, LanguagePack p) =>
      _value(w, p) == null &&
      !p.multipliers.containsKey(w) &&
      !p.markers.contains(w) &&
      !p.markersAfter.contains(w) &&
      !p.notName.contains(w) &&
      !p.ledger.contains(w) &&
      !p.money.contains(w) &&
      !p.timeWords.contains(w) &&
      !p.strongReminder.contains(w) &&
      !p.decision.contains(w) &&
      w.length > 1;

  static String _formatName(Iterable<String> words) => [
    for (final w in words)
      if (w.isNotEmpty) w[0].toUpperCase() + w.substring(1),
  ].join(' ');

  /// Name before `ko`/`se`/`ne`/`ka`/`ki`/`ke`, or after `to`/`from`/`for`.
  static String? _contact(List<String> words, LanguagePack p) {
    for (var i = 1; i < words.length; i++) {
      if (!p.markers.contains(words[i])) continue;
      var start = i;
      while (start > 0 && i - start < 4 && _isNameWord(words[start - 1], p)) {
        start--;
      }
      if (start == i) continue;
      final name = _formatName(words.sublist(start, i));
      if (name.isNotEmpty) return name;
    }

    for (var i = 0; i < words.length - 1; i++) {
      if (!p.markersAfter.contains(words[i])) continue;
      var end = i + 1;
      while (end < words.length &&
          end - (i + 1) < 4 &&
          _isNameWord(words[end], p)) {
        end++;
      }
      if (end == i + 1) continue;
      final name = _formatName(words.sublist(i + 1, end));
      if (name.isNotEmpty) return name;
    }

    for (final w in words) {
      if (_isNameWord(w, p)) return _formatName([w]);
    }
    return null;
  }

  static bool _hasEnglishThirdSubject(List<String> words, LanguagePack p) {
    for (var i = 1; i < words.length; i++) {
      if (!p.englishPast.contains(words[i])) continue;
      final prev = words[i - 1];
      if (p.markers.contains(prev) ||
          p.markersAfter.contains(prev) ||
          p.firstSubject.contains(prev) ||
          p.firstObject.contains(prev) ||
          p.negation.contains(prev) ||
          prev == 'me' ||
          _value(prev, p) != null) {
        continue;
      }
      if (_isNameWord(prev, p) || p.thirdSubject.contains(prev)) return true;
    }
    return false;
  }

  static EntryType? _direction(
    List<String> words,
    bool Function(List<String>) has,
    LanguagePack p,
  ) {
    if (has(p.negation)) return null;
    if (has(p.clearExpense)) return EntryType.expense;

    if (has(p.paid)) {
      final personal =
          _contact(words, p) != null ||
          has(const ['ko', 'को', 'to', 'from', 'se', 'से']);
      if (!personal) return EntryType.expense;
    }

    final gave = has(p.gave);
    final took = has(p.took);
    if (gave && took) return null;

    final firstSubject =
        has(p.firstSubject) || (words.isNotEmpty && words.first == 'me');
    final thirdSubject =
        has(p.thirdSubject) || _hasEnglishThirdSubject(words, p);
    final hasMujhe = has(p.firstObject);
    final hasMujhse = has(p.firstSource);
    final hasKo = has(const ['ko', 'को', 'to']);
    final hasSe = has(const ['se', 'से', 'from']);
    final toGive = has(p.toGive);
    final toTake = has(p.toTake);
    final hasUdhaar = has(p.udhaar);

    if (gave) {
      if (firstSubject) return EntryType.lena;
      if (thirdSubject) {
        if (hasMujhe) return EntryType.dena;
        if (hasKo) return null;
        return EntryType.dena;
      }
      if (hasMujhe) return EntryType.dena;
      return EntryType.lena;
    }

    if (took) {
      if (firstSubject) return EntryType.dena;
      if (thirdSubject) {
        if (hasMujhse || hasMujhe) return EntryType.lena;
        if (hasSe || hasKo) return null;
        return EntryType.lena;
      }
      if (hasMujhse) return EntryType.lena;
      return EntryType.dena;
    }

    if (toGive && toTake) return null;

    if (hasUdhaar && (toGive || toTake)) {
      if (toGive) return thirdSubject ? EntryType.dena : EntryType.lena;
      return thirdSubject ? EntryType.lena : EntryType.dena;
    }

    if (toGive) {
      if (thirdSubject) {
        if (hasKo && !hasMujhe) return null;
        return EntryType.lena;
      }
      return EntryType.dena;
    }

    if (toTake) {
      if (hasMujhse) return EntryType.dena;
      if (thirdSubject) {
        if (hasSe) return null;
        return EntryType.dena;
      }
      return EntryType.lena;
    }

    if (hasUdhaar) {
      if (hasMujhse) return EntryType.lena;
      if (hasSe) return EntryType.dena;
      if (hasKo) return EntryType.lena;
      return null;
    }

    if (has(p.owed)) return hasSe ? null : EntryType.dena;
    return null;
  }
}
