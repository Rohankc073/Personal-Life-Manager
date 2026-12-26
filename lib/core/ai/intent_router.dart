import '../money/money.dart';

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
}

/// Offline keyword router (blueprint 4.4 step 3). Matches whole words only.
/// Results are suggestions: always show a confirmation card before saving.
/// Number words such as "pandrah sau" are not handled yet.
abstract final class IntentRouter {
  static const _decision = [
    'kya karun',
    'kya karu',
    'faisla',
    'vs',
    'options',
    'क्या करूं',
    'क्या करूँ',
    'फैसला',
  ];
  static const _reminder = [
    'yaad dilana',
    'yaad dila',
    'remind',
    'kal',
    'baje',
    'tarikh',
    'bharna hai',
    'tomorrow',
    'याद दिलाना',
    'कल',
    'बजे',
    'तारीख',
  ];
  static const _ledger = [
    'diye',
    'diya',
    'liye',
    'liya',
    'udhaar',
    'udhar',
    'baki',
    'baaki',
    'kharch',
    'kharcha',
    'rupees',
    'rupaye',
    'rs',
    'दिए',
    'दिये',
    'लिए',
    'लिये',
    'उधार',
    'बाकी',
    'खर्च',
    'रुपये',
  ];

  /// Longer sentences are treated as a day's narration.
  static const _narrationWords = 25;

  static ParsedIntent parse(String input) {
    final words = input
        .toLowerCase()
        .split(RegExp(r'\s+|[!?;:।"()]+|[.,](?!\d)'))
        .where((w) => w.isNotEmpty)
        .toList();
    final text = ' ${words.join(' ')} ';
    bool has(List<String> keys) => keys.any((k) => text.contains(' $k '));

    if (has(_decision)) return const ParsedIntent(IntentType.decision);
    if (words.length > _narrationWords) {
      return const ParsedIntent(IntentType.journal);
    }

    int? amount;
    for (var i = 0; i < words.length; i++) {
      final next = i + 1 < words.length ? words[i + 1] : '';
      // "5 baje" is a time and "10 tarikh" a date, not money.
      if (['baje', 'tarikh', 'बजे', 'तारीख'].contains(next)) continue;
      amount = parsePaise(words[i]);
      if (amount != null) break;
    }

    if (has(_reminder)) {
      return ParsedIntent(IntentType.reminder, amountPaise: amount);
    }
    if (amount == null && !has(const ['udhaar', 'udhar', 'उधार'])) {
      return const ParsedIntent(IntentType.journal);
    }
    if (!has(_ledger) && !text.contains('₹')) {
      return const ParsedIntent(IntentType.journal);
    }

    return ParsedIntent(
      IntentType.ledger,
      amountPaise: amount,
      contactName: _contact(words),
      entryType: _direction(has),
    );
  }

  /// The word before "ko" / "se" / "ne" / "ka".
  static String? _contact(List<String> words) {
    for (var i = 1; i < words.length; i++) {
      if (['ko', 'se', 'ne', 'ka', 'को', 'से', 'ने', 'का'].contains(words[i])) {
        final name = words[i - 1];
        if (parsePaise(name) != null) continue;
        return name[0].toUpperCase() + name.substring(1);
      }
    }
    return null;
  }

  static EntryType? _direction(bool Function(List<String>) has) {
    if (has(const ['kharch', 'kharcha', 'खर्च'])) return EntryType.expense;
    if (has(const ['baki', 'baaki', 'dena hai', 'बाकी'])) return EntryType.dena;
    // "Ramesh ne 500 diye" could mean a repayment or a loan: ask.
    if (has(const ['ne', 'ने'])) return null;
    final took = has(const ['liye', 'liya', 'लिए', 'लिये']);
    if (took && has(const ['se', 'से'])) return EntryType.dena;
    final gave = has(const ['diye', 'diya', 'दिए', 'दिये']);
    if (gave && has(const ['ko', 'को'])) return EntryType.lena;
    return null;
  }
}
