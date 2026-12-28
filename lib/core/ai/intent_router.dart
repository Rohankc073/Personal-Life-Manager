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

  /// True when a ledger entry is missing something a fallback could fill.
  bool get needsHelp =>
      intent == IntentType.ledger &&
      (amountPaise == null ||
          entryType == null ||
          (contactName == null && entryType != EntryType.expense));
}

/// Offline keyword router (blueprint 4.4 step 3). Matches whole words only.
/// Results are suggestions: always show a confirmation card before saving.
///
/// Understands Roman Hindi (Hinglish), Devanagari Hindi and simple English.
abstract final class IntentRouter {
  static const _decision = [
    'kya karun', 'kya karu', 'kya karoon', 'faisla', 'vs', 'versus',
    'options', 'option', 'choose', 'should i', 'karu ya', 'karun ya',
    'kaunsa', 'konsa', 'better', 'behtar',
    'क्या करूं', 'क्या करूँ', 'फैसला', 'चुनाव', 'कौन सा', 'बेहतर',
  ];

  /// Words that clearly ask for a reminder.
  static const _strongReminder = [
    'yaad dilana', 'yaad dila', 'yaad rakhna', 'yaad rakho', 'remind',
    'reminder', 'alarm', 'baje', 'bharna hai', 'bhar na hai', 'bill bharna',
    'due', 'deadline', 'task', 'todo', 'to-do',
    'याद दिलाना', 'याद रखना', 'बजे', 'भरना है', 'अलार्म', 'डेडलाइन', 'तारीख',
  ];

  /// Date words. "kal" also means yesterday, so these alone are weaker.
  static const _dateWords = [
    'kal', 'tarikh', 'tomorrow', 'parso', 'parson', 'कल', 'तारीख', 'परसों',
  ];

  static const _gave = [
    'diye', 'diya', 'di', 'de diya', 'de diye', 'de di', 'lend', 'lent',
    'gave', 'give', 'given', 'paid', 'pay',
    'दिए', 'दिये', 'दिया', 'दी',
  ];
  static const _took = [
    'liye', 'liya', 'li', 'le liya', 'le liye', 'le li', 'borrow', 'borrowed',
    'took', 'take', 'taken', 'received',
    'लिए', 'लिये', 'लिया', 'ली',
  ];
  static const _toTake = [
    'lene', 'lena', 'leni', 'le ne', 'लेने', 'लेना', 'लेनी',
  ];
  static const _toGive = [
    'dene', 'dena', 'deni', 'देने', 'देना', 'देनी',
  ];
  static const _owed = [
    'baki', 'baaki', 'bakee', 'outstanding', 'due',
    'बाकी', 'बकाया',
  ];
  static const _spent = [
    'kharch', 'kharcha', 'kharcha kiya', 'kharch kiya', 'kharch kiye',
    'kharid', 'kharida', 'kharidi', 'kharide', 'khareeda', 'khareede',
    'bill', 'recharge', 'recharged', 'petrol', 'diesel', 'grocery',
    'groceries', 'sabzi', 'chai', 'khana', 'snacks', 'auto', 'cab', 'taxi',
    'rent', 'bijli', 'electricity', 'mobile', 'internet', 'wifi',
    'medicine', 'dawai', 'dawa', 'fees', 'school fees', 'tuition',
    'paid', 'spent', 'expense', 'expenses',
    'खर्च', 'खर्चा', 'खरीद', 'खरीदा', 'खरीदी', 'बिल', 'रिचार्ज', 'पेट्रोल',
    'सब्जी', 'चाय', 'खाना', 'किराया', 'बिजली', 'दवा', 'दवाई', 'फीस',
  ];
  static const _udhaar = [
    'udhaar', 'udhar', 'udhari', 'loan', 'credit',
    'उधार', 'उधारी',
  ];
  static const _repaid = [
    'wapas', 'vapas', 'lautaye', 'lautaya', 'lauta diya', 'lauta diye',
    'chukaye', 'chukaya', 'chukaya', 'bhugtan', 'bhugtaan', 'settle',
    'settled', 'returned', 'return', 'paid back', 'gave back',
    'वापस', 'लौटाया', 'लौटाए', 'चुकाया', 'चुकाए', 'भुगतान',
  ];
  static const _negation = ['nahi', 'nahin', 'na', 'not', 'no', 'नहीं', 'ना'];
  static const _money = ['paise', 'paisa', 'पैसे', 'पैसा', 'cash'];
  static const _rupee = [
    'rupees', 'rupee', 'rupaye', 'rupay', 'rupye', 'rupya', 'rupiya', 'rs',
    'rs.', 'inr', 'रुपये', 'रुपए', 'रुपया', 'रुपये',
  ];
  static const _ledger = [
    ..._gave, ..._took, ..._toTake, ..._toGive, ..._owed, ..._spent,
    ..._udhaar, ..._repaid, ..._rupee,
  ];

  static const _timeWords = ['baje', 'tarikh', 'बजे', 'तारीख'];
  static const _markers = [
    'ko', 'se', 'ne', 'ka', 'ki', 'ke', 'ko', 'से', 'को', 'ने', 'का', 'की',
    'के',
  ];
  static const _markersAfter = ['to', 'from', 'for'];

  /// English / Hindi words that are never part of a name.
  static const _notName = [
    'aaj', 'kal', 'parso', 'parson', 'today', 'tomorrow', 'yesterday',
    'maine', 'mene', 'main', 'me', 'i', 'i\'ve', 'my', 'mine', 'mujhe',
    'mujhse', 'mujhko', 'mera', 'meri', 'mere', 'hum', 'humne', 'humko',
    'hamne', 'usne', 'usko', 'use', 'uska', 'uski', 'unhone', 'unko',
    'tumne', 'tumko', 'tum', 'aapne', 'aapko', 'aap', 'he', 'she', 'they',
    'we', 'you', 'him', 'her', 'them', 'his', 'their', 'our', 'your',
    'mein', 'me', 'aur', 'and', 'or', 'ya', 'ki', 'ke', 'ka', 'ko', 'se',
    'ne', 'hai', 'hain', 'hoon', 'hu', 'tha', 'the', 'thi', 'thhe', 'hoga',
    'hogi', 'karo', 'kar', 'karu', 'karun', 'kiya', 'kiye', 'kijiye',
    'de', 'do', 'diya', 'diye', 'liya', 'liye', 'dena', 'lena', 'dene',
    'lene', 'baki', 'baaki', 'udhaar', 'udhar', 'kharch', 'kharcha',
    'paise', 'paisa', 'rupee', 'rupees', 'rupaye', 'rs', 'inr',
    'kya', 'kyu', 'kyun', 'kaise', 'kitna', 'kitne', 'kahan', 'kab', 'kon',
    'kaun', 'konsa', 'kaunsa', 'please', 'plz', 'bhai', 'bro',
    'आज', 'कल', 'परसों', 'मैंने', 'मैं', 'मुझे', 'मुझसे', 'मुझको', 'मेरा',
    'मेरी', 'मेरे', 'हम', 'हमने', 'हमको', 'उसने', 'उसको', 'उसे', 'उसका',
    'उसकी', 'उन्होंने', 'उनको', 'तुमने', 'तुमको', 'तुम', 'आपने', 'आपको',
    'आप', 'में', 'और', 'या', 'की', 'के', 'का', 'को', 'से', 'ने', 'है',
    'हैं', 'हूँ', 'था', 'थे', 'थी', 'होगा', 'होगी', 'करो', 'कर', 'करूं',
    'करूँ', 'किया', 'किये', 'कीजिये', 'दे', 'दो', 'दिया', 'दिए', 'लिया',
    'लिए', 'देना', 'लेना', 'देने', 'लेने', 'बाकी', 'उधार', 'खर्च', 'खर्चा',
    'पैसे', 'पैसा', 'रुपये', 'रुपए', 'रुपया', 'क्या', 'क्यों', 'कैसे',
    'कितना', 'कितने', 'कहाँ', 'कब', 'कौन', 'कौनसा', 'भाई', 'प्लीज',
  ];

  /// Values in hundredths of a rupee, so "dhai" (2.5) stays an integer.
  static const _numberWords = <String, int>{
    'shunya': 0, 'zero': 0,
    'ek': 100, 'one': 100, 'do': 200, 'two': 200, 'teen': 300, 'three': 300,
    'char': 400, 'chaar': 400, 'four': 400, 'paanch': 500, 'panch': 500,
    'five': 500, 'chhe': 600, 'chhah': 600, 'che': 600, 'six': 600,
    'saat': 700, 'seven': 700, 'aath': 800, 'eight': 800, 'nau': 900,
    'nine': 900, 'das': 1000, 'ten': 1000, 'gyarah': 1100, 'eleven': 1100,
    'barah': 1200, 'twelve': 1200, 'terah': 1300, 'thirteen': 1300,
    'chaudah': 1400, 'fourteen': 1400, 'pandrah': 1500, 'fifteen': 1500,
    'solah': 1600, 'sixteen': 1600, 'satrah': 1700, 'seventeen': 1700,
    'atharah': 1800, 'eighteen': 1800, 'unnees': 1900, 'nineteen': 1900,
    'bees': 2000, 'twenty': 2000, 'ikkis': 2100, 'bais': 2200, 'teis': 2300,
    'chaubis': 2400, 'pachees': 2500, 'pachis': 2500, 'chhabbis': 2600,
    'sattais': 2700, 'atthais': 2800, 'untees': 2900, 'tees': 3000,
    'thirty': 3000, 'ikattis': 3100, 'battees': 3200, 'taintis': 3300,
    'chauntis': 3400, 'paintees': 3500, 'chhattis': 3600, 'saintis': 3700,
    'adtees': 3800, 'untaalees': 3900, 'chalis': 4000, 'forty': 4000,
    'iktalis': 4100, 'bayalis': 4200, 'taintalis': 4300, 'chavalis': 4400,
    'paintalis': 4500, 'chhiyalis': 4600, 'saintalis': 4700, 'adtalis': 4800,
    'unchas': 4900, 'pachas': 5000, 'pachaas': 5000, 'fifty': 5000,
    'ikyavan': 5100, 'bavan': 5200, 'tirpan': 5300, 'chauvan': 5400,
    'pachpan': 5500, 'chhappan': 5600, 'sattavan': 5700, 'atthavan': 5800,
    'unsath': 5900, 'saath': 6000, 'sixty': 6000, 'iksath': 6100,
    'basath': 6200, 'tirsath': 6300, 'chausath': 6400, 'paisath': 6500,
    'chhiyasath': 6600, 'sarsath': 6700, 'aadsath': 6800, 'unhattar': 6900,
    'sattar': 7000, 'seventy': 7000, 'ikhattar': 7100, 'bahattar': 7200,
    'tihattar': 7300, 'chauhattar': 7400, 'pachattar': 7500, 'chhihattar': 7600,
    'sattattar': 7700, 'atthattar': 7800, 'unyasi': 7900, 'assi': 8000,
    'eighty': 8000, 'ikyasi': 8100, 'bayasi': 8200, 'tirasi': 8300,
    'chaurasi': 8400, 'pachasi': 8500, 'chhiyasi': 8600, 'sattasi': 8700,
    'atthasi': 8800, 'navasi': 8900, 'nabbe': 9000, 'ninety': 9000,
    'ikyanve': 9100, 'banve': 9200, 'tiranve': 9300, 'chauranve': 9400,
    'pachanve': 9500, 'chhiyanve': 9600, 'sattanve': 9700, 'atthanve': 9800,
    'ninyanve': 9900, 'sau': 10000,
    // Fractions / common forms.
    'aadha': 50, 'adha': 50, 'dedh': 150, 'dhai': 250, 'dhaai': 250,
    'paav': 25, 'sawa': 125, 'paune': 75,
    // Devanagari.
    'एक': 100, 'दो': 200, 'तीन': 300, 'चार': 400, 'पांच': 500, 'पाँच': 500,
    'छह': 600, 'छः': 600, 'सात': 700, 'आठ': 800, 'नौ': 900, 'दस': 1000,
    'ग्यारह': 1100, 'बारह': 1200, 'तेरह': 1300, 'चौदह': 1400, 'पंद्रह': 1500,
    'सोलह': 1600, 'सत्रह': 1700, 'अठारह': 1800, 'उन्नीस': 1900, 'बीस': 2000,
    'पच्चीस': 2500, 'तीस': 3000, 'चालीस': 4000, 'पचास': 5000, 'साठ': 6000,
    'सत्तर': 7000, 'अस्सी': 8000, 'नब्बे': 9000, 'आधा': 50, 'डेढ़': 150,
    'ढाई': 250, 'सवा': 125, 'पौने': 75,
  };

  static const _multipliers = <String, int>{
    'sau': 100, 'hazar': 1000, 'hazaar': 1000, 'hajar': 1000,
    'hajjar': 1000, 'k': 1000, 'thousand': 1000,
    'lakh': 100000, 'lac': 100000, 'lakhs': 100000,
    'crore': 10000000, 'cr': 10000000,
    'सौ': 100, 'हज़ार': 1000, 'हजार': 1000, 'लाख': 100000,
    'करोड़': 10000000,
  };

  /// Words like "15k" or "1.5lakh" mixed into one token.
  static final _compact = RegExp(
    r'^(\d+(?:\.\d{1,2})?)(k|thousand|lakh|lac|l|cr|crore)$',
    caseSensitive: false,
  );

  /// Longer sentences are treated as a day's narration.
  static const _narrationWords = 30;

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

    final amount = _amount(words);
    final happened = amount != null && (has(_gave) || has(_took));
    final owesMoney =
        (has(_money) || has(_udhaar) || has(_owed)) &&
        (has(_toTake) || has(_toGive) || has(_ledger));

    // A clear reminder phrase wins, unless money already changed hands.
    if (!happened &&
        (has(_strongReminder) ||
            (has(_dateWords) && !owesMoney && !_looksLikeLedger(text, has)))) {
      return ParsedIntent(IntentType.reminder, amountPaise: amount);
    }

    final looksLedger = _looksLikeLedger(text, has);

    if (amount == null && !has(_udhaar) && !owesMoney) {
      return const ParsedIntent(IntentType.journal);
    }
    if (!looksLedger && !owesMoney && !text.contains('₹')) {
      return const ParsedIntent(IntentType.journal);
    }

    final type = _direction(has);
    return ParsedIntent(
      IntentType.ledger,
      amountPaise: amount,
      contactName: type == EntryType.expense ? null : _contact(words),
      entryType: type,
    );
  }

  static bool _looksLikeLedger(String text, bool Function(List<String>) has) =>
      has(_ledger) || text.contains('₹') || has(_money);

  static String _clean(String word) => word.replaceAll(
    RegExp(r'^(₹|rs\.?|inr)|(rs|/-|₹|\.)$', caseSensitive: false),
    '',
  );

  static int? _digits(String word) {
    final raw = _clean(word);
    final compact = _compact.firstMatch(raw);
    if (compact != null) {
      final base = parsePaise(compact[1]!);
      if (base == null) return null;
      final unit = compact[2]!.toLowerCase();
      final mult = switch (unit) {
        'k' || 'thousand' => 1000,
        'lakh' || 'lac' || 'l' => 100000,
        'cr' || 'crore' => 10000000,
        _ => 1,
      };
      return base * mult;
    }
    final cleaned = raw.replaceAll(RegExp(r'^[.,]+|[.,]+$'), '');
    return parsePaise(cleaned);
  }

  static int? _value(String word) => _digits(word) ?? _numberWords[word];

  /// First money amount in paise: digits ("200", "rs.200", "15k") or words
  /// ("pandrah sau", "2 hazaar 500", "dedh sau").
  static int? _amount(List<String> words) {
    String at(int i) => i < words.length ? words[i] : '';

    for (var i = 0; i < words.length; i++) {
      final value = _value(words[i]);
      final multiplier = _multipliers[at(i + 1)];
      int? total;
      var end = i + 1;
      var last = 0;

      // "paune do sau" = 175, "sawa do sau" = 225.
      if ((words[i] == 'paune' || words[i] == 'पौने' ||
              words[i] == 'sawa' || words[i] == 'सवा') &&
          _value(at(i + 1)) != null &&
          _multipliers[at(i + 2)] != null) {
        final next = _value(at(i + 1))! * _multipliers[at(i + 2)]!;
        final frac = words[i] == 'paune' || words[i] == 'पौने'
            ? -2500
            : 2500; // 25 rupees, in paise
        total = next + frac;
        end = i + 3;
        last = _multipliers[at(i + 2)]!;
      } else if (value != null && multiplier != null) {
        // A lone "sau" is 100 rupees, not 100 * 100.
        if (value == 10000 && multiplier == 100) {
          total = 10000;
          end = i + 1;
          last = 100;
        } else {
          total = value * multiplier;
          end = i + 2;
          last = multiplier;
          final v = _value(at(end));
          final m = _multipliers[at(end + 1)];
          if (v != null && m != null && m < multiplier) {
            total += v * m;
            end += 2;
            last = m;
          }
        }
        // "do" after an amount usually means "give", not "two".
        final rest = _value(at(end));
        if (rest != null &&
            at(end) != 'do' &&
            at(end) != 'two' &&
            !_timeWords.contains(at(end + 1)) &&
            rest < last * 100) {
          total += rest;
          end += 1;
        }
      } else if (_digits(words[i]) != null) {
        total = _digits(words[i]);
      } else if (_numberWords.containsKey(words[i]) &&
          (_rupee.contains(at(i + 1)) ||
              _money.contains(at(i + 1)) ||
              _gave.contains(at(i + 1)) ||
              _took.contains(at(i + 1)) ||
              _toGive.contains(at(i + 1)) ||
              _toTake.contains(at(i + 1)) ||
              _owed.contains(at(i + 1)))) {
        total = _numberWords[words[i]];
      } else if (_multipliers.containsKey(words[i]) &&
          (_rupee.contains(at(i + 1)) || _money.contains(at(i + 1)))) {
        total = _multipliers[words[i]]! * 100;
      }

      // "5 baje" is a time and "10 tarikh" a date, not money.
      if (total != null && !_timeWords.contains(at(end))) return total;
    }
    return null;
  }

  static bool _isNameWord(String w) =>
      _value(w) == null &&
      !_multipliers.containsKey(w) &&
      !_markers.contains(w) &&
      !_markersAfter.contains(w) &&
      !_notName.contains(w) &&
      !_ledger.contains(w) &&
      !_money.contains(w) &&
      !_timeWords.contains(w) &&
      !_strongReminder.contains(w) &&
      !_decision.contains(w) &&
      w.length > 1;

  static String _formatName(Iterable<String> words) {
    final parts = <String>[];
    for (final w in words) {
      if (w.isEmpty) continue;
      parts.add(w[0].toUpperCase() + w.substring(1));
    }
    return parts.join(' ');
  }

  /// A name before "ko" / "se" / "ne" / "ka" / "ki" / "ke", or after
  /// English "to" / "from" / "for". Falls back to the first unknown name word.
  static String? _contact(List<String> words) {
    // Hindi-style postposition: up to four name words before the marker.
    for (var i = 1; i < words.length; i++) {
      if (!_markers.contains(words[i])) continue;
      var start = i;
      while (start > 0 && i - start < 4 && _isNameWord(words[start - 1])) {
        start--;
      }
      if (start == i) continue;
      final name = _formatName(words.sublist(start, i));
      if (name.isNotEmpty) return name;
    }

    // English-style preposition: name comes after "to" / "from" / "for".
    for (var i = 0; i < words.length - 1; i++) {
      if (!_markersAfter.contains(words[i])) continue;
      var end = i + 1;
      while (end < words.length &&
          end - (i + 1) < 4 &&
          _isNameWord(words[end])) {
        end++;
      }
      if (end == i + 1) continue;
      final name = _formatName(words.sublist(i + 1, end));
      if (name.isNotEmpty) return name;
    }

    // No marker: use the first name-like word ("Ramesh 500 diya").
    for (final w in words) {
      if (_isNameWord(w)) return _formatName([w]);
    }
    return null;
  }

  static EntryType? _direction(bool Function(List<String>) has) {
    // Repayments and negations need the user to decide.
    if (has(_repaid) || has(_negation)) return null;
    if (has(_spent)) return EntryType.expense;
    // Both directions in one sentence: ask instead of guessing.
    if (has(_gave) && has(_took)) return null;
    // "Ramesh ne ..." can point either way: ask.
    if (has(const ['ne', 'ने'])) return null;

    final from = has(const ['se', 'से', 'from']);
    final to = has(const ['ko', 'को', 'to', 'for']);
    final toTake = has(_toTake);
    final toGive = has(_toGive);
    if (toTake && toGive) return null;
    if (toTake) {
      // "mujhse lene hain": someone else is collecting from me.
      return has(const ['mujhse', 'मुझसे']) || to ? null : EntryType.lena;
    }
    if (toGive) return from ? null : EntryType.dena;
    // "Ramesh se 500 baki" is unclear; "Doodh wale ka 600 baki" is payable.
    if (has(_owed)) return from ? null : EntryType.dena;
    if (has(_took) && from) return EntryType.dena;
    if (has(_gave) && to) return EntryType.lena;

    // Simple statements without a person marker.
    if (has(_took) && !to) return EntryType.dena;
    if (has(_gave) && !from) return EntryType.lena;
    return null;
  }
}
