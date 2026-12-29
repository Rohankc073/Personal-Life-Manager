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
    'kya karun',
    'kya karu',
    'kya karoon',
    'faisla',
    'vs',
    'versus',
    'options',
    'option',
    'choose',
    'should i',
    'karu ya',
    'karun ya',
    'kaunsa',
    'konsa',
    'better',
    'behtar',
    'क्या करूं',
    'क्या करूँ',
    'फैसला',
    'चुनाव',
    'कौन सा',
    'बेहतर',
  ];

  /// Words that clearly ask for a reminder or alarm.
  static const _strongReminder = [
    'yaad dilana',
    'yaad dila',
    'yaad rakhna',
    'yaad rakho',
    'remind',
    'reminder',
    'alarm',
    'alarm lagao',
    'alarm lagana',
    'alarm laga do',
    'alarm set karo',
    'set alarm',
    'wake me',
    'jaga dena',
    'utha dena',
    'baje',
    'bje',
    'bajkar',
    'bajke',
    'bharna hai',
    'bhar na hai',
    'bill bharna',
    'due',
    'deadline',
    'task',
    'todo',
    'to-do',
    'har din',
    'har roz',
    'har hafta',
    'har hafte',
    'har mahine',
    'har saal',
    'every day',
    'every week',
    'every month',
    'every year',
    'daily',
    'weekly',
    'monthly',
    'yearly',
    'minute baad',
    'minutes baad',
    'ghante baad',
    'ghanta baad',
    'yaad दिलाना',
    'याद दिलाना',
    'याद दिला',
    'याद रखना',
    'याद रखो',
    'बजे',
    'बजकर',
    'बजके',
    'भरना है',
    'अलार्म',
    'रिमाइंडर',
    'टास्क',
    'डेडलाइन',
    'तारीख',
    'तारीख़',
    'हर दिन',
    'हर रोज',
    'हर रोज़',
    'हर हफ्ते',
    'हर हफ़्ते',
    'हर महीने',
    'हर साल',
    'मिनट बाद',
    'घंटे बाद',
    'जगा देना',
    'उठा देना',
  ];

  /// Date words. "kal" also means yesterday, so these alone are weaker.
  static const _dateWords = [
    'kal',
    'tarikh',
    'tomorrow',
    'parso',
    'parson',
    'कल',
    'तारीख',
    'परसों',
  ];

  static const _gave = [
    'diye',
    'diya',
    'di',
    'de',
    'de diya',
    'de diye',
    'de di',
    'de dena',
    'de do',
    'de dijiye',
    'lend',
    'lent',
    'loaned',
    'loan diya',
    'loan diye',
    'udhaar diya',
    'udhaar diye',
    'udhar diya',
    'gave',
    'give',
    'given',
    'handed',
    'returned',
    'return',
    'gave back',
    'give back',
    'paid',
    'pay',
    'paid back',
    'pay back',
    'lauta diya',
    'lauta diye',
    'lauta di',
    'lautaya',
    'lautaye',
    'lautana',
    'wapas diya',
    'wapas diye',
    'wapas di',
    'vapas diya',
    'vapas diye',
    'wapas kiya',
    'wapas kar diya',
    'wapas kar diye',
    'wapas kar di',
    'vapas kiya',
    'vapas kar diya',
    'chukaya',
    'chukaye',
    'chukana',
    'bhugtan',
    'bhugtaan',
    'settle',
    'settled',
    'bheja',
    'bheje',
    'bhej diya',
    'bhej diye',
    'दिए',
    'दिये',
    'दिया',
    'दी',
    'दे',
    'दे दिया',
    'दे दिए',
    'दे दी',
    'लौटाया',
    'लौटाए',
    'लौटा दिया',
    'वापस दिया',
    'वापस किया',
    'चुकाया',
    'चुकाए',
    'भुगतान',
    'उधार दिया',
  ];
  static const _took = [
    'liye',
    'liya',
    'li',
    'le',
    'le liya',
    'le liye',
    'le li',
    'le lena',
    'borrow',
    'borrowed',
    'took',
    'take',
    'taken',
    'received',
    'receive',
    'got',
    'collect',
    'collected',
    'mila',
    'mile',
    'mili',
    'aaya',
    'aaye',
    'aayi',
    'udhaar liya',
    'udhaar liye',
    'udhar liya',
    'loan liya',
    'lauta liya',
    'lauta liye',
    'lauta li',
    'wapas liya',
    'wapas liye',
    'wapas li',
    'wapas le liya',
    'vapas liya',
    'vapas liye',
    'लिए',
    'लिये',
    'लिया',
    'ली',
    'ले',
    'ले लिया',
    'लौटा लिया',
    'वापस लिया',
    'मिला',
    'मिले',
    'मिली',
    'उधार लिया',
  ];
  static const _toTake = [
    'lene',
    'lena',
    'leni',
    'le ne',
    'wapas lena',
    'wapas lene',
    'lauta lena',
    'lauta lene',
    'लेने',
    'लेना',
    'लेनी',
  ];
  static const _toGive = [
    'dene',
    'dena',
    'deni',
    'wapas dena',
    'wapas dene',
    'wapas karna',
    'wapas kar dena',
    'lauta dena',
    'lauta karna',
    'देने',
    'देना',
    'देनी',
  ];
  static const _owed = [
    'baki',
    'baaki',
    'bakee',
    'outstanding',
    'due',
    'बाकी',
    'बकाया',
  ];
  /// Clear spending words. "paid" and "pay" are handled separately because
  /// they can also mean a person-to-person payment.
  static const _clearExpense = [
    'kharch',
    'kharcha',
    'kharchaa',
    'kharid',
    'kharida',
    'kharidi',
    'kharide',
    'khareeda',
    'khareede',
    'kharidna',
    'kharid liya',
    'kharid liye',
    'spent',
    'expense',
    'expenses',
    'bill',
    'recharge',
    'recharged',
    'petrol',
    'diesel',
    'cng',
    'grocery',
    'groceries',
    'sabzi',
    'chai',
    'tea',
    'coffee',
    'khana',
    'food',
    'snacks',
    'lunch',
    'dinner',
    'breakfast',
    'nashta',
    'khaya',
    'khai',
    'piya',
    'auto',
    'cab',
    'taxi',
    'uber',
    'ola',
    'bus',
    'train',
    'ticket',
    'tickets',
    'movie',
    'cinema',
    'rent',
    'kiraya',
    'bijli',
    'electricity',
    'water bill',
    'mobile',
    'internet',
    'wifi',
    'broadband',
    'dth',
    'cylinder',
    'gas',
    'medicine',
    'medicines',
    'dawai',
    'dawa',
    'doctor',
    'hospital',
    'fees',
    'fee',
    'school fees',
    'college fees',
    'tuition',
    'subscription',
    'shopping',
    'kapde',
    'clothes',
    'salon',
    'haircut',
    'repair',
    'servicing',
    'insurance',
    'emi',
    'tax',
    'chanda',
    'donation',
    'खर्च',
    'खर्चा',
    'खरीद',
    'खरीदा',
    'खरीदी',
    'बिल',
    'रिचार्ज',
    'पेट्रोल',
    'सब्जी',
    'चाय',
    'खाना',
    'किराया',
    'बिजली',
    'दवा',
    'दवाई',
    'फीस',
    'औषधि',
    'टिकट',
    'रेस्टोरेंट',
    'दुकान',
  ];
  static const _spent = [..._clearExpense, 'paid', 'pay'];
  static const _udhaar = [
    'udhaar',
    'udhar',
    'udhari',
    'loan',
    'credit',
    'karz',
    'उधार',
    'उधारी',
    'कर्ज',
  ];
  static const _repaid = [
    'wapas',
    'vapas',
    'waps',
    'lauta',
    'laut',
    'lautaye',
    'lautaya',
    'lauta diya',
    'lauta diye',
    'chukaye',
    'chukaya',
    'bhugtan',
    'bhugtaan',
    'settle',
    'settled',
    'returned',
    'return',
    'paid back',
    'gave back',
    'वापस',
    'लौटाया',
    'लौटाए',
    'चुकाया',
    'चुकाए',
    'भुगतान',
  ];

  // Role words used by the direction rules.
  static const _firstSubject = [
    'maine',
    'mene',
    'main',
    'mai',
    'meine',
    'humne',
    'hamne',
    'hum',
    'i',
    'मैंने',
    'मैं',
    'हमने',
    'हम',
  ];
  static const _firstObject = [
    'mujhe',
    'mujhko',
    'mera',
    'meri',
    'mere',
    'me',
    'my',
    'mine',
    'mujh',
    'मुझे',
    'मुझको',
    'मेरा',
    'मेरी',
    'मेरे',
    'हमें',
    'हमको',
  ];
  static const _firstSource = ['mujhse', 'mujh se', 'मुझसे'];
  static const _thirdSubject = [
    'ne',
    'ने',
    'usne',
    'unhone',
    'unone',
    'isne',
    'wo',
    'woh',
    'vo',
    'उसने',
    'उन्होंने',
    'इसने',
    'वो',
    'वह',
    'he',
    'she',
    'they',
  ];
  static const _englishPast = [
    'gave',
    'give',
    'given',
    'lent',
    'lend',
    'loaned',
    'took',
    'take',
    'taken',
    'borrowed',
    'borrow',
    'received',
    'paid',
    'pay',
    'returned',
    'return',
  ];
  static const _paid = ['paid', 'pay'];
  static const _negation = ['nahi', 'nahin', 'na', 'not', 'no', 'नहीं', 'ना'];
  static const _money = ['paise', 'paisa', 'पैसे', 'पैसा', 'cash'];
  static const _rupee = [
    'rupees',
    'rupee',
    'rupaye',
    'rupay',
    'rupye',
    'rupya',
    'rupiya',
    'rs',
    'rs.',
    'inr',
    'रुपये',
    'रुपए',
    'रुपया',
    'रुपये',
  ];
  static const _ledger = [
    ..._gave,
    ..._took,
    ..._toTake,
    ..._toGive,
    ..._owed,
    ..._spent,
    ..._udhaar,
    ..._repaid,
    ..._rupee,
  ];

  static const _timeWords = ['baje', 'tarikh', 'बजे', 'तारीख'];
  static const _markers = [
    'ko',
    'se',
    'ne',
    'ka',
    'ki',
    'ke',
    'ko',
    'से',
    'को',
    'ने',
    'का',
    'की',
    'के',
  ];
  static const _markersAfter = ['to', 'from', 'for'];

  /// English / Hindi words that are never part of a name.
  static const _notName = [
    'aaj',
    'kal',
    'parso',
    'parson',
    'today',
    'tomorrow',
    'yesterday',
    'maine',
    'mene',
    'main',
    'me',
    'i',
    'i\'ve',
    'my',
    'mine',
    'mujhe',
    'mujhse',
    'mujhko',
    'mera',
    'meri',
    'mere',
    'hum',
    'humne',
    'humko',
    'hamne',
    'usne',
    'usko',
    'use',
    'uska',
    'uski',
    'unhone',
    'unko',
    'tumne',
    'tumko',
    'tum',
    'aapne',
    'aapko',
    'aap',
    'he',
    'she',
    'they',
    'we',
    'you',
    'him',
    'her',
    'them',
    'his',
    'their',
    'our',
    'your',
    'mein',
    'me',
    'aur',
    'and',
    'or',
    'ya',
    'ki',
    'ke',
    'ka',
    'ko',
    'se',
    'ne',
    'hai',
    'hain',
    'hoon',
    'hu',
    'tha',
    'the',
    'thi',
    'thhe',
    'hoga',
    'hogi',
    'karo',
    'kar',
    'karu',
    'karun',
    'kiya',
    'kiye',
    'kijiye',
    'de',
    'do',
    'diya',
    'diye',
    'liya',
    'liye',
    'dena',
    'lena',
    'dene',
    'lene',
    'baki',
    'baaki',
    'udhaar',
    'udhar',
    'kharch',
    'kharcha',
    'paise',
    'paisa',
    'rupee',
    'rupees',
    'rupaye',
    'rs',
    'inr',
    'kya',
    'kyu',
    'kyun',
    'kaise',
    'kitna',
    'kitne',
    'kahan',
    'kab',
    'kon',
    'kaun',
    'konsa',
    'kaunsa',
    'please',
    'plz',
    'bhai',
    'bro',
    'आज',
    'कल',
    'परसों',
    'मैंने',
    'मैं',
    'मुझे',
    'मुझसे',
    'मुझको',
    'मेरा',
    'मेरी',
    'मेरे',
    'हम',
    'हमने',
    'हमको',
    'उसने',
    'उसको',
    'उसे',
    'उसका',
    'उसकी',
    'उन्होंने',
    'उनको',
    'तुमने',
    'तुमको',
    'तुम',
    'आपने',
    'आपको',
    'आप',
    'में',
    'और',
    'या',
    'की',
    'के',
    'का',
    'को',
    'से',
    'ने',
    'है',
    'हैं',
    'हूँ',
    'था',
    'थे',
    'थी',
    'होगा',
    'होगी',
    'करो',
    'कर',
    'करूं',
    'करूँ',
    'किया',
    'किये',
    'कीजिये',
    'दे',
    'दो',
    'दिया',
    'दिए',
    'लिया',
    'लिए',
    'देना',
    'लेना',
    'देने',
    'लेने',
    'बाकी',
    'उधार',
    'खर्च',
    'खर्चा',
    'पैसे',
    'पैसा',
    'रुपये',
    'रुपए',
    'रुपया',
    'क्या',
    'क्यों',
    'कैसे',
    'कितना',
    'कितने',
    'कहाँ',
    'कब',
    'कौन',
    'कौनसा',
    'भाई',
    'प्लीज',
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
    'paav': 25, 'sawa': 125, 'sava': 125, 'sawaa': 125, 'savaa': 125,
    'saua': 125, 'paune': 75,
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
    'sau': 100,
    'hundred': 100,
    'hundreds': 100,
    'hazar': 1000,
    'hazaar': 1000,
    'hajar': 1000,
    'hajjar': 1000,
    'k': 1000,
    'thousand': 1000,
    'lakh': 100000,
    'lac': 100000,
    'lakhs': 100000,
    'crore': 10000000,
    'cr': 10000000,
    'सौ': 100,
    'हज़ार': 1000,
    'हजार': 1000,
    'लाख': 100000,
    'करोड़': 10000000,
  };

  /// "paune do sau" = 175, "paune sau" = 75.
  static const _quarterLess = {'paune', 'पौने'};

  /// "sawa/sabah sau" = 125, "sawa do sau" = 225.
  static const _quarterMore = {
    'sawa',
    'sava',
    'sawaa',
    'savaa',
    'saua',
    'sabah',
    'सवा',
  };

  static const _connectors = {'and', 'aur'};

  /// Words like "15k" or "1.5lakh" mixed into one token.
  static final _compact = RegExp(
    r'^(\d+(?:\.\d{1,2})?)(k|thousand|lakh|lac|l|cr|crore)$',
    caseSensitive: false,
  );

  /// Longer sentences are treated as a day's narration.
  static const _narrationWords = 30;

  // Joined verb forms like "lautadiya", "dediya", "wapaskardiya".
  static const _fusedPrefixes = [
    'wapas',
    'vapas',
    'waps',
    'lauta',
    'laut',
    'kharcha',
    'kharch',
    'bhugtan',
    'bhugta',
    'chuka',
    'udhaar',
    'udhar',
    'bhej',
    'mang',
    'kar',
    'de',
    'le',
  ];
  static const _fusedTails = [
    'kardiya',
    'kardiye',
    'kardi',
    'diya',
    'diye',
    'di',
    'liya',
    'liye',
    'li',
    'kiya',
    'kiye',
    'ki',
    'karna',
    'dena',
    'dene',
    'deni',
    'lena',
    'lene',
    'leni',
  ];

  static List<String> _splitFused(String token) {
    final out = <String>[];
    var rest = token;
    while (true) {
      var changed = false;
      for (final prefix in _fusedPrefixes) {
        if (rest.length <= prefix.length || !rest.startsWith(prefix)) {
          continue;
        }
        final tail = rest.substring(prefix.length);
        if (_fusedTails.contains(tail)) {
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

  static List<String> _words(String input) {
    final raw = input
        .toLowerCase()
        .split(RegExp(r'\s+|[!?;:।"()]+|[.,](?!\d)'))
        .where((w) => w.isNotEmpty);
    return [for (final token in raw) ..._splitFused(token)];
  }

  static ParsedIntent parse(String input) {
    final words = _words(input);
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

    final type = _direction(words, has);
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

  /// First money amount in paise: digits ("200", "rs.200", "15k"), decimals
  /// ("12.5"), or words ("do sau", "three hundred", "2 hazaar 500").
  static int? _amount(List<String> words) {
    for (var i = 0; i < words.length; i++) {
      final found = _amountAt(words, i);
      if (found == null) continue;
      final next = found.end < words.length ? words[found.end] : '';
      // "5 baje" is a time and "10 tarikh" a date, not money.
      if (_timeWords.contains(next)) continue;
      return found.amount;
    }
    return null;
  }

  /// Reads one number phrase starting at [start]. Returns paise and the end.
  static ({int amount, int end})? _amountAt(List<String> words, int start) {
    String at(int i) => i < words.length ? words[i] : '';
    final first = words[start];

    // Fraction forms: "paune do sau" = 175, "sawa/sabah sau" = 125.
    final less = _quarterLess.contains(first);
    final more = _quarterMore.contains(first);
    if (less || more) {
      final next = at(start + 1);
      final multiplier = _multipliers[next];
      if (multiplier != null) {
        final base = 100 * multiplier;
        final delta = base ~/ 4;
        return (amount: less ? base - delta : base + delta, end: start + 2);
      }
      final nextWord = _numberWords[next];
      if (nextWord != null) {
        final multiplierAfter = _multipliers[at(start + 2)];
        final unit = multiplierAfter ?? 1;
        final base = nextWord * unit;
        final delta = (100 * unit) ~/ 4;
        return (
          amount: less ? base - delta : base + delta,
          end: start + 2 + (multiplierAfter == null ? 0 : 1),
        );
      }
      // "sawa 500" or "sabah 500": let the number scanner read 500.
      if (_digits(next) != null) return null;
      // A standalone "paune/sawa" only when it has a normal word value.
      if (!_numberWords.containsKey(first)) return null;
    }

    var i = start;
    var total = 0;
    var current = 0;
    var consumed = 0;
    var lastWasMultiplier = false;
    var lastWasConnector = false;

    while (i < words.length) {
      final token = words[i];

      if (_connectors.contains(token)) {
        if (consumed == 0 || !_startsNumber(at(i + 1))) break;
        lastWasConnector = true;
        lastWasMultiplier = false;
        i++;
        continue;
      }

      final multiplier = _multipliers[token];
      if (multiplier != null) {
        if (multiplier == 100) {
          // "sau" alone is 100 rupees. "do sau" is 2 * 100 rupees.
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

      final digits = _digits(token);
      final value = digits ?? _numberWords[token];
      if (value == null) break;

      // "do" after an amount usually means "give", not two. Keep it as a
      // number when a currency word follows ("ek sau do rupaye").
      if (token == 'do' && consumed > 0 && !lastWasConnector) {
        final next = at(i + 1);
        if (!_rupee.contains(next) && !_money.contains(next)) break;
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

  static bool _startsNumber(String token) {
    if (token.isEmpty) return false;
    return _digits(token) != null ||
        _multipliers.containsKey(token) ||
        _numberWords.containsKey(token) ||
        _quarterLess.contains(token) ||
        _quarterMore.contains(token);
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

  /// True when an English past verb follows a name or third-person pronoun,
  /// as in "Ramesh gave 500".
  static bool _hasEnglishThirdSubject(List<String> words) {
    for (var i = 1; i < words.length; i++) {
      if (!_englishPast.contains(words[i])) continue;
      final prev = words[i - 1];
      if (_markers.contains(prev) ||
          _markersAfter.contains(prev) ||
          _firstSubject.contains(prev) ||
          _firstObject.contains(prev) ||
          _negation.contains(prev) ||
          prev == 'me' ||
          _value(prev) != null) {
        continue;
      }
      if (_isNameWord(prev) || _thirdSubject.contains(prev)) return true;
    }
    return false;
  }

  /// Decides lena (I gave / receivable), dena (I took / payable) or expense
  /// from the words, not only from keywords.
  static EntryType? _direction(
    List<String> words,
    bool Function(List<String>) has,
  ) {
    if (has(_negation)) return null;

    // Clear spending words win over transfer verbs ("petrol 500 diya").
    if (has(_clearExpense)) return EntryType.expense;

    // "paid" / "pay" can be spending or a payment to a person.
    if (has(_paid)) {
      final contact = _contact(words);
      final personal =
          contact != null || has(const ['ko', 'को', 'to', 'from', 'se', 'से']);
      if (!personal) return EntryType.expense;
    }

    final gave = has(_gave);
    final took = has(_took);
    // Both directions in one sentence: let the user choose.
    if (gave && took) return null;

    final firstSubject =
        has(_firstSubject) || (words.isNotEmpty && words.first == 'me');
    final thirdSubject =
        has(_thirdSubject) || _hasEnglishThirdSubject(words);
    final hasMujhe = has(_firstObject);
    final hasMujhse = has(_firstSource);
    final hasKo = has(const ['ko', 'को', 'to']);
    final hasSe = has(const ['se', 'से', 'from']);
    final toGive = has(_toGive);
    final toTake = has(_toTake);
    final hasUdhaar = has(_udhaar);

    if (gave) {
      // "maine Ramesh ko 500 diya" / "Ramesh ko 500 diye" → I gave.
      if (firstSubject) return EntryType.lena;
      if (thirdSubject) {
        // "Ramesh ne mujhe 500 diye" / "Ramesh gave me 500" → I received.
        if (hasMujhe) return EntryType.dena;
        // Ramesh gave to another person, not to me.
        if (hasKo) return null;
        // "Ramesh ne 500 diye" → gave to me.
        return EntryType.dena;
      }
      // "mujhe 500 diye" → someone gave me.
      if (hasMujhe) return EntryType.dena;
      return EntryType.lena;
    }

    if (took) {
      // "maine Ramesh se 500 liye" → I took.
      if (firstSubject) return EntryType.dena;
      if (thirdSubject) {
        // "Ramesh ne mujhse 500 liye" → took from me.
        if (hasMujhse || hasMujhe) return EntryType.lena;
        // Ramesh took from another person, not from me.
        if (hasSe || hasKo) return null;
        // "Ramesh ne 500 liye" → took from me.
        return EntryType.lena;
      }
      // "mujhse 500 liye" → someone took from me.
      if (hasMujhse) return EntryType.lena;
      // "Ramesh se 500 liye" / "mujhe 500 mile" → I took.
      return EntryType.dena;
    }

    if (toGive && toTake) return null;

    // Loan words reverse the normal meaning of future "dena" / "lena":
    // "Ramesh ko udhaar dena hai" = I will lend (lena);
    // "Ramesh se udhaar lena hai" = I will borrow (dena).
    if (hasUdhaar && (toGive || toTake)) {
      if (toGive) return thirdSubject ? EntryType.dena : EntryType.lena;
      return thirdSubject ? EntryType.lena : EntryType.dena;
    }

    if (toGive) {
      // "Ramesh ne mujhe 500 dene hain" → Ramesh has to give me.
      if (thirdSubject) {
        if (hasKo && !hasMujhe) return null;
        return EntryType.lena;
      }
      // "Ramesh ko 500 dena hai" → I have to give Ramesh.
      return EntryType.dena;
    }

    if (toTake) {
      // "mujhse 500 lena hai" → someone has to take from me.
      if (hasMujhse) return EntryType.dena;
      if (thirdSubject) {
        // Ramesh takes from another person, not from me.
        if (hasSe) return null;
        // "Ramesh ne 500 lene hain" → Ramesh takes from me.
        return EntryType.dena;
      }
      // "Ramesh se 500 lena hai" → I have to take from Ramesh.
      return EntryType.lena;
    }

    // Loan words without a verb: "Ramesh ko 500 udhaar" / "Ramesh se 500 udhaar".
    if (hasUdhaar) {
      if (hasMujhse) return EntryType.lena;
      if (hasSe) return EntryType.dena;
      if (hasKo) return EntryType.lena;
      return null;
    }

    // "Doodh wale ka 600 baki" is payable. "Ramesh se 500 baki" is unclear.
    if (has(_owed)) return hasSe ? null : EntryType.dena;

    return null;
  }
}
