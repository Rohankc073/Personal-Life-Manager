/// Word lists and number normalization helpers for the offline reminder and
/// alarm parser.
///
/// Covers Roman Hindi (Hinglish), Devanagari Hindi (including AksharSTT's
/// word-number output) and English.
abstract final class ReminderTexts {
  /// Converts Devanagari digits (`०`–`९`) to ASCII (`0`–`9`).
  static String toAsciiDigits(String input) {
    const devanagari = '०१२३४५६७८९';
    var out = input;
    for (var i = 0; i < devanagari.length; i++) {
      out = out.replaceAll(devanagari[i], '$i');
    }
    return out;
  }

  /// Phrases that set a repeat rule (longest first).
  /// Entries with a time-of-day word (`har subah`, `every morning`) only mark
  /// the prefix word in the parser so the period word can still set the time.
  static const List<({String phrase, String rule, int consumeCount})>
  repeatEntries = [
    (phrase: 'every single day', rule: 'daily', consumeCount: 3),
    (phrase: 'every morning', rule: 'daily', consumeCount: 1),
    (phrase: 'every evening', rule: 'daily', consumeCount: 1),
    (phrase: 'every afternoon', rule: 'daily', consumeCount: 1),
    (phrase: 'every night', rule: 'daily', consumeCount: 1),
    (phrase: 'every day', rule: 'daily', consumeCount: 2),
    (phrase: 'everyday', rule: 'daily', consumeCount: 1),
    (phrase: 'every week', rule: 'weekly', consumeCount: 2),
    (phrase: 'every month', rule: 'monthly', consumeCount: 2),
    (phrase: 'every year', rule: 'yearly', consumeCount: 2),
    (phrase: 'har subah', rule: 'daily', consumeCount: 1),
    (phrase: 'har shaam', rule: 'daily', consumeCount: 1),
    (phrase: 'har sham', rule: 'daily', consumeCount: 1),
    (phrase: 'har raat', rule: 'daily', consumeCount: 1),
    (phrase: 'har dopahar', rule: 'daily', consumeCount: 1),
    (phrase: 'har roz', rule: 'daily', consumeCount: 2),
    (phrase: 'har roj', rule: 'daily', consumeCount: 2),
    (phrase: 'har din', rule: 'daily', consumeCount: 2),
    (phrase: 'har hafta', rule: 'weekly', consumeCount: 2),
    (phrase: 'har hafte', rule: 'weekly', consumeCount: 2),
    (phrase: 'har saptah', rule: 'weekly', consumeCount: 2),
    (phrase: 'har mahina', rule: 'monthly', consumeCount: 2),
    (phrase: 'har mahine', rule: 'monthly', consumeCount: 2),
    (phrase: 'har saal', rule: 'yearly', consumeCount: 2),
    (phrase: 'har sal', rule: 'yearly', consumeCount: 2),
    (phrase: 'हर सुबह', rule: 'daily', consumeCount: 1),
    (phrase: 'हर शाम', rule: 'daily', consumeCount: 1),
    (phrase: 'हर रात', rule: 'daily', consumeCount: 1),
    (phrase: 'हर दोपहर', rule: 'daily', consumeCount: 1),
    (phrase: 'हर रोज़', rule: 'daily', consumeCount: 2),
    (phrase: 'हर रोज', rule: 'daily', consumeCount: 2),
    (phrase: 'हर दिन', rule: 'daily', consumeCount: 2),
    (phrase: 'हर हफ़्ते', rule: 'weekly', consumeCount: 2),
    (phrase: 'हर हफ्ते', rule: 'weekly', consumeCount: 2),
    (phrase: 'हर सप्ताह', rule: 'weekly', consumeCount: 2),
    (phrase: 'हर महीने', rule: 'monthly', consumeCount: 2),
    (phrase: 'हर माह', rule: 'monthly', consumeCount: 2),
    (phrase: 'हर साल', rule: 'yearly', consumeCount: 2),
    (phrase: 'हर वर्ष', rule: 'yearly', consumeCount: 2),
    (phrase: 'daily', rule: 'daily', consumeCount: 1),
    (phrase: 'weekly', rule: 'weekly', consumeCount: 1),
    (phrase: 'monthly', rule: 'monthly', consumeCount: 1),
    (phrase: 'yearly', rule: 'yearly', consumeCount: 1),
    (phrase: 'annually', rule: 'yearly', consumeCount: 1),
    (phrase: 'rozana', rule: 'daily', consumeCount: 1),
    (phrase: 'roz', rule: 'daily', consumeCount: 1),
    (phrase: 'roj', rule: 'daily', consumeCount: 1),
    (phrase: 'रोज़ाना', rule: 'daily', consumeCount: 1),
    (phrase: 'रोजाना', rule: 'daily', consumeCount: 1),
    (phrase: 'रोज़', rule: 'daily', consumeCount: 1),
    (phrase: 'रोज', rule: 'daily', consumeCount: 1),
  ];

  /// Phrases that mark an alarm (vs a regular reminder).
  static const List<String> alarmPhrases = [
    'set an alarm to',
    'set an alarm for',
    'set alarm to',
    'set alarm for',
    'set an alarm',
    'set alarm',
    'alarm set kar dena',
    'alarm set kar do',
    'alarm set karna',
    'alarm set karo',
    'alarm laga dena',
    'alarm laga do',
    'alarm lagana',
    'alarm lagao',
    'wake me up at',
    'wake me up to',
    'wake me up',
    'wake me',
    'utha dena',
    'utha do',
    'jga dena',
    'jaga dena',
    'jaga do',
    'alarm',
    'अलार्म सेट कर देना',
    'अलार्म सेट कर दो',
    'अलार्म सेट करना',
    'अलार्म सेट करो',
    'अलार्म लगा देना',
    'अलार्म लगा दो',
    'अलार्म लगाना',
    'अलार्म लगाओ',
    'अलार्म',
    'उठा देना',
    'उठा दो',
    'जगा देना',
    'जगा दो',
  ];

  /// Trigger phrases that never belong in the reminder/alarm title (longest first).
  static const List<String> triggerPhrases = [
    'set a reminder to',
    'set a reminder for',
    'set reminder to',
    'set reminder for',
    'set a reminder',
    'set reminder',
    'set an alarm to',
    'set an alarm for',
    'set alarm to',
    'set alarm for',
    'set an alarm',
    'set alarm',
    'remind me to',
    'remind me',
    'dont forget to',
    "don't forget to",
    'remember to',
    'yaad dila dena',
    'yaad dila do',
    'yaad dilana',
    'yaad dila',
    'yaad rakhna',
    'yaad rakho',
    'alarm set kar dena',
    'alarm set kar do',
    'alarm set karna',
    'alarm set karo',
    'alarm laga dena',
    'alarm laga do',
    'alarm lagana',
    'alarm lagao',
    'wake me up at',
    'wake me up to',
    'wake me up',
    'wake me',
    'to do',
    'to-do',
    'todo',
    'remind',
    'reminder',
    'alarm',
    'task',
    'remember',
    'याद दिला देना',
    'याद दिला दो',
    'याद दिलाना',
    'याद दिला',
    'याद रखना',
    'याद रखो',
    'अलार्म सेट कर देना',
    'अलार्म सेट कर दो',
    'अलार्म सेट करना',
    'अलार्म सेट करो',
    'अलार्म लगा देना',
    'अलार्म लगा दो',
    'अलार्म लगाना',
    'अलार्म लगाओ',
    'अलार्म',
    'रिमाइंडर',
    'टास्क',
  ];

  static const Set<String> todayWords = {'aaj', 'today', 'आज', 'tonight'};
  static const Set<String> tomorrowWords = {'kal', 'tomorrow', 'कल'};
  static const Set<String> dayAfterWords = {'parso', 'parson', 'परसों'};

  static const Set<String> nextWeekPrefix = {
    'next',
    'agle',
    'agli',
    'agla',
    'aane',
    'अगले',
    'अगली',
    'अगला',
  };
  static const Set<String> thisWeekPrefix = {'this', 'is', 'iss', 'इस'};

  static const Set<String> weekWords = {
    'week',
    'weeks',
    'hafta',
    'hafte',
    'saptah',
    'हफ्ता',
    'हफ़्ता',
    'हफ्ते',
    'हफ़्ते',
    'सप्ताह',
  };
  static const Set<String> monthWords = {
    'month',
    'months',
    'mahina',
    'mahine',
    'maah',
    'महीना',
    'महीने',
    'माह',
  };
  static const Set<String> dayUnits = {'day', 'days', 'din', 'दिन'};
  static const Set<String> hourUnits = {
    'hr',
    'hrs',
    'hour',
    'hours',
    'ghanta',
    'ghante',
    'ghantey',
    'घंटा',
    'घंटे',
    'घण्टा',
    'घण्टे',
  };
  static const Set<String> minuteUnits = {
    'min',
    'mins',
    'minute',
    'minutes',
    'मिनट',
    'मिनिट',
  };

  static const Set<String> durationPrefix = {'in', 'after', 'within'};
  static const Set<String> durationSuffix = {
    'baad',
    'bad',
    'later',
    'बाद',
    'mein',
    'me',
    'में',
  };

  /// Weekday names to Dart `DateTime` weekday (Monday = 1 .. Sunday = 7).
  static const Map<String, int> weekdays = {
    'mon': DateTime.monday,
    'monday': DateTime.monday,
    'somvar': DateTime.monday,
    'somwar': DateTime.monday,
    'सोमवार': DateTime.monday,
    'tue': DateTime.tuesday,
    'tues': DateTime.tuesday,
    'tuesday': DateTime.tuesday,
    'mangalvar': DateTime.tuesday,
    'mangalwar': DateTime.tuesday,
    'मंगलवार': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'wednesday': DateTime.wednesday,
    'budhvar': DateTime.wednesday,
    'budhwar': DateTime.wednesday,
    'बुधवार': DateTime.wednesday,
    'thu': DateTime.thursday,
    'thur': DateTime.thursday,
    'thurs': DateTime.thursday,
    'thursday': DateTime.thursday,
    'guruvar': DateTime.thursday,
    'guruwar': DateTime.thursday,
    'brihaspativar': DateTime.thursday,
    'वीरवार': DateTime.thursday,
    'गुरुवार': DateTime.thursday,
    'fri': DateTime.friday,
    'friday': DateTime.friday,
    'shukravar': DateTime.friday,
    'shukrawar': DateTime.friday,
    'शुक्रवार': DateTime.friday,
    'sat': DateTime.saturday,
    'saturday': DateTime.saturday,
    'shanivar': DateTime.saturday,
    'shaniwar': DateTime.saturday,
    'शनिवार': DateTime.saturday,
    'sun': DateTime.sunday,
    'sunday': DateTime.sunday,
    'ravivar': DateTime.sunday,
    'raviwar': DateTime.sunday,
    'itvar': DateTime.sunday,
    'रविवार': DateTime.sunday,
    'इतवार': DateTime.sunday,
  };

  /// Month names to 1..12.
  static const Map<String, int> months = {
    'jan': 1,
    'january': 1,
    'जनवरी': 1,
    'feb': 2,
    'february': 2,
    'फ़रवरी': 2,
    'फरवरी': 2,
    'mar': 3,
    'march': 3,
    'मार्च': 3,
    'apr': 4,
    'april': 4,
    'अप्रैल': 4,
    'may': 5,
    'मई': 5,
    'jun': 6,
    'june': 6,
    'जून': 6,
    'jul': 7,
    'july': 7,
    'जुलाई': 7,
    'aug': 8,
    'august': 8,
    'अगस्त': 8,
    'sep': 9,
    'sept': 9,
    'september': 9,
    'सितंबर': 9,
    'सितम्बर': 9,
    'oct': 10,
    'october': 10,
    'अक्टूबर': 10,
    'अक्तूबर': 10,
    'nov': 11,
    'november': 11,
    'नवंबर': 11,
    'नवम्बर': 11,
    'dec': 12,
    'december': 12,
    'दिसंबर': 12,
    'दिसम्बर': 12,
  };

  /// Words that turn a number into a clock time.
  static const Set<String> timeSuffixes = {
    'baje',
    'bje',
    'baj',
    'बजे',
    'वजे',
    'oclock',
    "o'clock",
  };

  /// Connector between hour and minute in Hindi/Hinglish (`aath bajkar bees`).
  static const Set<String> bajkarWords = {'bajkar', 'bajke', 'बजकर', 'बजके'};

  /// Words that turn a number into a calendar date.
  static const Set<String> dateSuffixes = {
    'tarikh',
    'tareekh',
    'tarik',
    'date',
    'तारीख',
    'तारीख़',
  };

  /// Time-of-day words with their default hour when no explicit number is given.
  static const Map<String, int> dayWordDefaultHours = {
    'subah': 8,
    'savare': 7,
    'savere': 7,
    'morning': 8,
    'सुबह': 8,
    'सवेरे': 7,
    'dopahar': 13,
    'dopaher': 13,
    'noon': 12,
    'afternoon': 15,
    'दोपहर': 13,
    'shaam': 18,
    'sham': 18,
    'evening': 18,
    'शाम': 18,
    'raat': 21,
    'rat': 21,
    'night': 21,
    'tonight': 21,
    'रात': 21,
    'midnight': 0,
  };

  static const Set<String> morningWords = {
    'subah',
    'savare',
    'savere',
    'morning',
    'सुबह',
    'सवेरे',
  };

  static const Set<String> nightWords = {
    'raat',
    'rat',
    'night',
    'tonight',
    'रात',
  };

  static const Set<String> afternoonEveningWords = {
    'dopahar',
    'dopaher',
    'noon',
    'afternoon',
    'shaam',
    'sham',
    'evening',
    'दोपहर',
    'शाम',
  };

  static const Set<String> amPmWords = {'am', 'pm', 'a.m.', 'p.m.', 'a.m', 'p.m'};

  /// Signed minute offset for Hindi time fractions:
  /// - `saade 9` => 09:30 (+30)
  /// - `sawa 10` => 10:15 (+15)
  /// - `paune 9` => 08:45 (-15)
  static const Map<String, int> fractionMinutes = {
    'saade': 30,
    'sade': 30,
    'saadhe': 30,
    'sadhe': 30,
    'shaade': 30,
    'shade': 30,
    'साढ़े': 30,
    'साढे': 30,
    'sawa': 15,
    'sava': 15,
    'sawaa': 15,
    'savaa': 15,
    'सवा': 15,
    'paune': -15,
    'pone': -15,
    'pauane': -15,
    'पौने': -15,
  };

  /// Standalone Hindi fraction hours: `dedh` (1:30), `dhai` (2:30).
  static const Map<String, ({int hour, int minute})> standaloneFractionTimes = {
    'dedh': (hour: 1, minute: 30),
    'डेढ़': (hour: 1, minute: 30),
    'डेढ': (hour: 1, minute: 30),
    'dhai': (hour: 2, minute: 30),
    'dhaai': (hour: 2, minute: 30),
    'ढाई': (hour: 2, minute: 30),
  };

  /// Duration half/fraction values in minutes (when paired with hour/minute).
  static const Map<String, double> durationFractionValues = {
    'half': 0.5,
    'aadha': 0.5,
    'adha': 0.5,
    'aadhe': 0.5,
    'adhe': 0.5,
    'आधा': 0.5,
    'आधे': 0.5,
    'dedh': 1.5,
    'डेढ़': 1.5,
    'डेढ': 1.5,
    'dhai': 2.5,
    'dhaai': 2.5,
    'ढाई': 2.5,
  };

  /// Complete 0–59 number words in Roman Hindi, English and Devanagari.
  /// Essential for AksharSTT, which emits numbers as words.
  static const Map<String, int> numberWords = {
    'zero': 0,
    'shunya': 0,
    'शून्य': 0,
    'ek': 1,
    'one': 1,
    'a': 1,
    'an': 1,
    'एक': 1,
    'do': 2,
    'two': 2,
    'दो': 2,
    'teen': 3,
    'three': 3,
    'तीन': 3,
    'char': 4,
    'chaar': 4,
    'four': 4,
    'चार': 4,
    'paanch': 5,
    'panch': 5,
    'five': 5,
    'पांच': 5,
    'पाँच': 5,
    'chhe': 6,
    'che': 6,
    'chhah': 6,
    'six': 6,
    'छह': 6,
    'छः': 6,
    'saat': 7,
    'seven': 7,
    'सात': 7,
    'aath': 8,
    'eight': 8,
    'आठ': 8,
    'nau': 9,
    'nine': 9,
    'नौ': 9,
    'das': 10,
    'ten': 10,
    'दस': 10,
    'gyarah': 11,
    'eleven': 11,
    'ग्यारह': 11,
    'barah': 12,
    'twelve': 12,
    'बारह': 12,
    'terah': 13,
    'thirteen': 13,
    'तेरह': 13,
    'chaudah': 14,
    'fourteen': 14,
    'चौदह': 14,
    'pandrah': 15,
    'pandra': 15,
    'fifteen': 15,
    'पंद्रह': 15,
    'solah': 16,
    'sixteen': 16,
    'सोलह': 16,
    'satrah': 17,
    'seventeen': 17,
    'सत्रह': 17,
    'atharah': 18,
    'eighteen': 18,
    'अठारह': 18,
    'unnees': 19,
    'nineteen': 19,
    'उन्नीस': 19,
    'bees': 20,
    'twenty': 20,
    'बीस': 20,
    'ikkis': 21,
    'इक्कीस': 21,
    'bais': 22,
    'बाईस': 22,
    'teis': 23,
    'तेईस': 23,
    'chaubis': 24,
    'चौबीस': 24,
    'pachees': 25,
    'pachis': 25,
    'पच्चीस': 25,
    'chhabbis': 26,
    'छब्बीस': 26,
    'sattais': 27,
    'सत्ताईस': 27,
    'atthais': 28,
    'अट्ठाईस': 28,
    'untees': 29,
    'उनतीस': 29,
    'tees': 30,
    'thirty': 30,
    'तीस': 30,
    'ikattis': 31,
    'इकतीस': 31,
    'paintees': 35,
    'पैंतीस': 35,
    'chalis': 40,
    'forty': 40,
    'चालीस': 40,
    'paintalis': 45,
    'पैंतालीस': 45,
    'pachas': 50,
    'pachaas': 50,
    'fifty': 50,
    'पचास': 50,
    'pachpan': 55,
    'पचपन': 55,
  };

  static const Set<String> _englishTens = {
    'twenty',
    'thirty',
    'forty',
    'fifty',
  };

  /// Parses an integer (digits, Devanagari digits, single word, or English
  /// tens+ones like `"twenty five"`) starting at [start].
  /// Excludes ambiguous article words `'a'`/`'an'` unless [allowArticles] is true.
  static ({int value, int consumed})? readIntAt(
    List<String> words,
    int start, {
    bool allowArticles = false,
  }) {
    if (start < 0 || start >= words.length) return null;
    final token = toAsciiDigits(words[start]);
    if (!allowArticles && (token == 'a' || token == 'an')) return null;

    // Plain digits or English ordinal (`5`, `1st`, `2nd`, `3rd`, `21st`).
    final ordinal = _ordinalOrInt.firstMatch(token);
    if (ordinal != null) {
      final value = int.tryParse(ordinal.group(1)!);
      if (value != null) return (value: value, consumed: 1);
    }

    final first = numberWords[token];
    if (first == null) return null;

    if (_englishTens.contains(token) && start + 1 < words.length) {
      final next = numberWords[words[start + 1]];
      if (next != null && next >= 1 && next <= 9) {
        return (value: first + next, consumed: 2);
      }
    }

    return (value: first, consumed: 1);
  }

  /// Parses a fractional or whole number for durations (`aadhe`, `half`, `2`).
  static ({double value, int consumed})? readDurationNumberAt(
    List<String> words,
    int start,
  ) {
    if (start < 0 || start >= words.length) return null;
    final token = words[start];
    final frac = durationFractionValues[token];
    if (frac != null) {
      // Skip optional "an" in "half an hour".
      var consumed = 1;
      if (token == 'half' &&
          start + 1 < words.length &&
          words[start + 1] == 'an') {
        consumed = 2;
      }
      return (value: frac, consumed: consumed);
    }
    final whole = readIntAt(words, start, allowArticles: true);
    if (whole == null) return null;
    return (value: whole.value.toDouble(), consumed: whole.consumed);
  }

  static final _ordinalOrInt = RegExp(r'^(\d{1,4})(?:st|nd|rd|th)?$');

  /// Function words removed from the start or end of the reminder title.
  static const Set<String> fillerWords = {
    'ki',
    'ke',
    'ka',
    'ko',
    'se',
    'par',
    'pe',
    'mein',
    'me',
    'to',
    'for',
    'at',
    'on',
    'by',
    'of',
    'the',
    'a',
    'an',
    'please',
    'plz',
    'की',
    'के',
    'का',
    'को',
    'से',
    'पर',
    'पे',
    'में',
    'प्लीज',
    'प्लीज़',
    'कृपया',
  };
}
