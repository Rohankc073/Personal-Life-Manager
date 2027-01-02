import 'decision_models.dart';

/// Pluggable seam for structured decision guidance (questions & bias radar).
/// Swap in `Qwen3-4B`, `Phi-4-mini`, or a consent-gated cloud advisor later
/// without changing UI or storage layers.
abstract interface class DecisionAdvisor {
  DecisionDomain detectDomain(String dilemmaText);

  List<ClarifyingQa> generateClarifyingQuestions(
    String dilemmaText, {
    List<ClarifyingQa> existing = const [],
  });

  List<DecisionBlindSpot> detectBlindSpots(DecisionDraft draft);
}

/// Deterministic offline Hinglish decision coach (<1 ms, 0 MB RAM, zero
/// hallucinated financial or life facts).
class OfflineRuleDecisionAdvisor implements DecisionAdvisor {
  const OfflineRuleDecisionAdvisor();

  static const _domainKeywords = <DecisionDomain, List<String>>{
    DecisionDomain.career: [
      'job', 'naukri', 'startup', 'business', 'career', 'switch', 'resign',
      'offer', 'promotion', 'salary', 'freelance', 'company', 'नौकरी',
      'बिज़नेस', 'बिजनेस', 'स्टार्टअप', 'करियर',
    ],
    DecisionDomain.finance: [
      'invest', 'mutual fund', 'stock', 'sip', 'fd', 'gold', 'loan', 'debt',
      'udhaar', 'emi', 'savings', 'bachat', 'property', 'flat', 'home loan',
      'house loan', 'ghar kharid', 'ghar lena', 'निवेश', 'लोन', 'बचत',
      'म्यूचुअल फंड', 'एफडी', 'शेयर', 'प्रॉपर्टी', 'फ्लैट', 'मकान', 'घर खरीद',
      'घर लेना', 'होम लोन',
    ],
    DecisionDomain.purchase: [
      'buy', 'kharid', 'car', 'bike', 'laptop', 'phone', 'macbook', 'iphone',
      'gaadi', 'second-hand', 'upgrade', 'kharcha', 'गाड़ी', 'कार', 'खरीद',
      'लैपटॉप', 'फोन',
    ],
    DecisionDomain.relationship: [
      'marriage', 'shaadi', 'partner', 'parents', 'family', 'friend', 'move',
      'city', 'shift', 'breakup', 'शादी', 'परिवार', 'शिफ्ट', 'शहर', 'पार्टनर',
      'रिश्ता',
    ],
    DecisionDomain.health: [
      'health', 'doctor', 'gym', 'yoga', 'yog', 'workout', 'exercise',
      'surgery', 'medicine', 'dawai', 'diet', 'therapy', 'sleep', 'treatment',
      'fitness', 'swasthya', 'sehat', 'जिम', 'योग', 'स्वास्थ्य', 'सेहत',
      'व्यायाम', 'डॉक्टर', 'इलाज', 'दवाई',
    ],
  };

  static final _sunkCostRegex = RegExp(
    r'\b(?:already\s+(?:spent|invested|put|paid)|itne\s+saal|barbad|waste|'
    r'pehle\s+se|so\s+much\s+time|cant\s+quit|cannot\s+quit|give\s+up\s+after|'
    r'laga\s+chuka|laga\s+diye)\b|'
    r'(?:पहले\s+से|लगा\s+चुका|लगा\s+चुकी|लगा\s+दिए|इतने\s+साल|बर्बाद)',
    caseSensitive: false,
  );

  static final _fomoRegex = RegExp(
    r'\b(?:everyone|everybody|sab\s+log|dost|friends?\s+are|trend|viral|'
    r'miss\s+out|fomo|log\s+kya\s+kahenge|society|last\s+chance|peers?|'
    r'others\s+are)\b|'
    r'(?:सब\s+दोस्त|सब\s+लोग|लोग\s+क्या\s+कहेंगे|दोस्त\s+.*रहे|मौका\s+छूट)',
    caseSensitive: false,
  );

  static final _urgencyRegex = RegExp(
    r'\b(?:urgent|turant|aaj\s+hi|right\s+now|immediately|abhi\s+hi|'
    r'abhi\s+khatam|deadline|today\s+only|offer\s+ends|jaldi|jaldbazi|asap)\b|'
    r'(?:तुरंत|आज\s+ही|जल्दी|जल्दबाजी|जल्दबाज़ी|अभी\s+ही|डेडलाइन)',
    caseSensitive: false,
  );

  static final _financialStretchRegex = RegExp(
    r'\b(?:all\s+savings|sab\s+paisa|loan|emi|udhaar|credit\s+card|borrow|'
    r'no\s+backup|zero\s+savings|debt|karz|risk\s+everything|entire\s+budget)\b|'
    r'(?:सारा\s+पैसा|सारी\s+बचत|लोन|कर्ज|कर्ज़|उधार|ईएमआई|बिना\s+बैकअप)',
    caseSensitive: false,
  );

  static final _statusQuoRegex = RegExp(
    r'\b(?:comfort\s+zone|dar\s+lag|afraid|scared|safe\s+side|settled|'
    r'change\s+nahi|too\s+risky|what\s+if\s+i\s+fail|regret\s+leaving)\b|'
    r'(?:डर\s+लग|कम्फर्ट\s+जोन|खो\s+न\s+दूं|बदलने\s+से\s+डर)',
    caseSensitive: false,
  );

  static final _highStakesRegex = RegExp(
    r'\b(?:quit|resign|marriage|shaadi|loan|house|flat|property|startup|'
    r'business|relocate|shift\s+city|surgery|divorce|5\s*lakh|10\s*lakh|crore)\b|'
    r'(?:शादी|लोन|इस्तीफा|नौकरी\s+छोड़|फ्लैट|प्रॉपर्टी|स्टार्टअप|बिज़नेस|'
    r'बिजनेस|सर्जरी|तलाक|लाख|करोड़)',
    caseSensitive: false,
  );

  @override
  DecisionDomain detectDomain(String dilemmaText) {
    final lower = dilemmaText.toLowerCase();
    var best = DecisionDomain.general;
    var bestScore = 0;
    for (final entry in _domainKeywords.entries) {
      var score = 0;
      for (final kw in entry.value) {
        if (lower.contains(kw)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        best = entry.key;
      }
    }
    return best;
  }

  @override
  List<ClarifyingQa> generateClarifyingQuestions(
    String dilemmaText, {
    List<ClarifyingQa> existing = const [],
  }) {
    final domain = detectDomain(dilemmaText);
    final templates = _questionsFor(domain);
    final existingByQ = {
      for (final item in existing) item.question.toLowerCase(): item.answer,
    };
    return [
      for (final t in templates)
        ClarifyingQa(
          question: t.question,
          subtitle: t.subtitle,
          answer: existingByQ[t.question.toLowerCase()] ?? '',
        ),
    ];
  }

  List<ClarifyingQa> _questionsFor(DecisionDomain domain) => switch (domain) {
    DecisionDomain.career => const [
      ClarifyingQa(
        question: 'Is faisle se 2 saal baad aap kya seekh ya kama chuke honge?',
        subtitle: 'What skills or income will you gain in 2 years?',
      ),
      ClarifyingQa(
        question: 'Agar ye option fail ho jaye, toh aapka backup plan kya hai?',
        subtitle: 'What is your realistic fallback if this fails?',
      ),
      ClarifyingQa(
        question: 'Kya ye faisla excitement se aa raha hai ya clarity se?',
        subtitle: 'Are you moving toward growth or running from frustration?',
      ),
      ClarifyingQa(
        question: 'Family aur monthly expenses par iska seedha asar kya hoga?',
        subtitle: 'How does this affect family stability and cash flow?',
      ),
      ClarifyingQa(
        question: 'Kya is option ko chhote scale par test kiya ja sakta hai?',
        subtitle: 'Can you run a small reversible experiment first?',
      ),
    ],
    DecisionDomain.finance => const [
      ClarifyingQa(
        question: 'Kya iske baad bhi 6 mahine ka emergency fund bachega?',
        subtitle: 'Will you still have a 6-month emergency cushion?',
      ),
      ClarifyingQa(
        question: 'Worst-case mein kitna paisa risk par hai — kya seh sakte hain?',
        subtitle: 'What is the maximum loss you can absorb calmly?',
      ),
      ClarifyingQa(
        question: 'Is paise ki zaroorat kab padegi — 1 saal, 3 saal, ya 5+ saal?',
        subtitle: 'When will you actually need this money back?',
      ),
      ClarifyingQa(
        question: 'Kya kisi ke kehne ya market hype se jaldi kar rahe hain?',
        subtitle: 'Are you acting on your goal or outside pressure?',
      ),
      ClarifyingQa(
        question: 'Isme hidden fees, tax, ya lock-in period kya hai?',
        subtitle: 'Have you checked fees, taxes, and liquidity/lock-in?',
      ),
    ],
    DecisionDomain.purchase => const [
      ClarifyingQa(
        question: 'Kya ye zaroorat (need) hai ya sirf abhi ki chahat (want)?',
        subtitle: 'Is this a real need or a short-term want?',
      ),
      ClarifyingQa(
        question: 'Purchase price ke alawa maintenance/EMI kitna hoga?',
        subtitle: 'What are the ongoing maintenance, fuel, or EMI costs?',
      ),
      ClarifyingQa(
        question: 'Kya 1 hafta rukne ke baad bhi aapko ye utna hi chahiye?',
        subtitle: 'Would you still buy it after a 7-day cooling-off period?',
      ),
      ClarifyingQa(
        question: 'Isse sasta ya second-hand alternative kya available hai?',
        subtitle: 'Is there a lower-cost option that solves 80% of the need?',
      ),
      ClarifyingQa(
        question: 'Agar EMI/kharch badhe, toh kaunsa goal delay hoga?',
        subtitle: 'Which savings goal gets delayed by this purchase?',
      ),
    ],
    DecisionDomain.relationship => const [
      ClarifyingQa(
        question: 'Kya aapne apni asli expectations khul kar baat ki hain?',
        subtitle: 'Have you communicated your real expectations honestly?',
      ),
      ClarifyingQa(
        question: 'Kya ye faisla doosron ko khush karne ke liye hai ya aapke liye?',
        subtitle: 'Is this your choice or driven by family/social pressure?',
      ),
      ClarifyingQa(
        question: '5 saal baad kis choice par zyada shanti milegi?',
        subtitle: 'Which option brings more peace of mind in 5 years?',
      ),
      ClarifyingQa(
        question: 'Dono sides ke liye non-negotiable boundaries kya hain?',
        subtitle: 'What boundaries are non-negotiable here?',
      ),
      ClarifyingQa(
        question: 'Kya faisla lene se pehle ek honest conversation pending hai?',
        subtitle: 'Is there a tough conversation you still need to have?',
      ),
    ],
    DecisionDomain.health => const [
      ClarifyingQa(
        question: 'Kya aapne qualified doctor / expert se second opinion liya?',
        subtitle: 'Have you checked with a qualified specialist or second opinion?',
      ),
      ClarifyingQa(
        question: 'Is routine ya plan ko 6 mahine tak nibha payenge?',
        subtitle: 'Is this realistic to sustain for the next 6 months?',
      ),
      ClarifyingQa(
        question: 'Agar kuch na karein (delay karein), toh risk kya badhega?',
        subtitle: 'What happens if you postpone action?',
      ),
      ClarifyingQa(
        question: 'Time, energy, aur budget par roz kitna asar padega?',
        subtitle: 'What is the daily time, energy, and cost commitment?',
      ),
      ClarifyingQa(
        question: 'Progress ko kis simple metric se track karenge?',
        subtitle: 'How will you measure whether it is working?',
      ),
    ],
    DecisionDomain.general => const [
      ClarifyingQa(
        question: 'Is faisle mein asli problem kya solve karni hai?',
        subtitle: 'What exact problem are you trying to solve?',
      ),
      ClarifyingQa(
        question: 'Agar aap apne best friend ko advice dete, toh kya kehte?',
        subtitle: 'What would you advise a close friend in this exact spot?',
      ),
      ClarifyingQa(
        question: 'Worst-case scenario kya hai aur usse kaise recover karenge?',
        subtitle: 'What is the worst case, and how would you recover?',
      ),
      ClarifyingQa(
        question: 'Kya aapne koi 3rd middle option socha hai?',
        subtitle: 'Is there a third hybrid or smaller option?',
      ),
      ClarifyingQa(
        question: 'Ye faisla reversible hai ya wapas lena mushkil hai?',
        subtitle: 'Can you easily undo this choice later?',
      ),
    ],
  };

  @override
  List<DecisionBlindSpot> detectBlindSpots(DecisionDraft draft) {
    final corpus = [
      draft.title,
      draft.dilemmaText,
      for (final qa in draft.clarifyingQa) qa.answer,
      draft.horizon.todayNote,
      draft.horizon.tenMinNote,
      draft.horizon.tenMonthNote,
      draft.horizon.tenYearNote,
      draft.horizon.oneYearNote,
      draft.horizon.fiveYearNote,
    ].join(' ');

    final flags = <DecisionBlindSpot>[];

    if (_sunkCostRegex.hasMatch(corpus)) {
      flags.add(
        const DecisionBlindSpot(
          id: 'sunk_cost',
          title: 'Sunk-Cost Fallacy',
          subtitle: 'Pichla kharch / time pakad kar chalna',
          explanation:
              'Jo paisa ya waqt pehle lag chuka hai wo wapas nahi aayega. '
              'Sirf aage milne wale benefit par faisla lo.',
          mitigationPrompt:
              'Agar aaj zero se shuru karte, toh kya phir bhi yahi chunte?',
          severity: BiasSeverity.high,
        ),
      );
    }

    if (_fomoRegex.hasMatch(corpus)) {
      flags.add(
        const DecisionBlindSpot(
          id: 'fomo',
          title: 'FOMO & Social Pressure',
          subtitle: 'Sab kar rahe hain isliye dar lagna',
          explanation:
              'Doosron ki speed ya peer pressure aapki financial aur family '
              'reality se match nahi karta.',
          mitigationPrompt:
              'Agar kisi ko batana na pade, toh aap khud kya chunte?',
          severity: BiasSeverity.medium,
        ),
      );
    }

    if (_urgencyRegex.hasMatch(corpus)) {
      flags.add(
        const DecisionBlindSpot(
          id: 'urgency',
          title: 'Urgency / Impulse Bias',
          subtitle: 'Jaldi mein faisla lena',
          explanation:
              'Artificial deadlines dimaag ko shortcuts lene par majboor '
              'karti hain aur risks chhup jate hain.',
          mitigationPrompt:
              'Kya is faisle ko kam se kam 24–72 ghante wait kar sakte hain?',
          severity: BiasSeverity.medium,
        ),
      );
    }

    if (_financialStretchRegex.hasMatch(corpus)) {
      flags.add(
        const DecisionBlindSpot(
          id: 'financial_stretch',
          title: 'Cash-Flow / Debt Stretch',
          subtitle: 'Bina backup ke paisa lagana',
          explanation:
              'Saari savings ya high EMI lagane se emergency aane par stress '
              'aur wrong compromises karne padte hain.',
          mitigationPrompt:
              'Kam se kam 6 mahine ka emergency fund alag rakho.',
          severity: BiasSeverity.high,
        ),
      );
    }

    if (_statusQuoRegex.hasMatch(corpus)) {
      flags.add(
        const DecisionBlindSpot(
          id: 'status_quo',
          title: 'Status-Quo / Fear of Change',
          subtitle: 'Sirf comfort zone bachana',
          explanation:
              'Kuch na karne ka bhi ek hidden cost hota hai — missed growth '
              'aur future regret.',
          mitigationPrompt:
              '1 saal tak kuch na badla toh sabse bada nuksan kya hoga?',
          severity: BiasSeverity.low,
        ),
      );
    }

    // Scorecard tunnel-vision check: single criterion dominates > 50% weight.
    final totalWeight = draft.weights.values.fold(0.0, (a, b) => a + b);
    if (totalWeight > 0 && draft.weights.length >= 2) {
      final top = draft.weights.entries.reduce(
        (a, b) => a.value >= b.value ? a : b,
      );
      if (top.value / totalWeight > 0.5) {
        flags.add(
          DecisionBlindSpot(
            id: 'tunnel_vision',
            title: 'Single-Criterion Bias',
            subtitle: '${top.key} ko 50%+ weight diya gaya',
            explanation:
                'Sirf "${top.key}" par focus karne se family, time, ya peace '
                'of mind ignore ho sakte hain.',
            mitigationPrompt:
                'Kya koi aur criterion hai jo achanak bada impact dalega?',
            severity: BiasSeverity.medium,
          ),
        );
      }
    }

    // Numeric budget checks from optional available budget & option costs.
    final budget = draft.budgetAvailable;
    if (budget != null && budget > 0) {
      final overBudget = <String>[];
      final thinBuffer = <String>[];
      for (final option in draft.options) {
        final cost = draft.optionCosts[option];
        if (cost == null || cost <= 0) continue;
        if (cost > budget) {
          overBudget.add(option);
        } else if (cost / budget > 0.70) {
          thinBuffer.add(option);
        }
      }
      if (overBudget.isNotEmpty) {
        flags.add(
          DecisionBlindSpot(
            id: 'over_budget',
            title: 'Over Budget Risk',
            subtitle: overBudget.join(', '),
            explanation:
                'Ye option aapke available budget se zyada kharch maang raha '
                'hai — debt ya emergency fund use karne ka risk hai.',
            mitigationPrompt:
                'Kya sasta alternative, delayed purchase, ya extra buffer hai?',
            severity: BiasSeverity.high,
          ),
        );
      } else if (thinBuffer.isNotEmpty) {
        flags.add(
          DecisionBlindSpot(
            id: 'thin_buffer',
            title: 'Thin Cash Buffer',
            subtitle: '${thinBuffer.join(', ')} (70%+ budget)',
            explanation:
                'Budget ka 70% se zyada ek choice mein lagne se emergency ke '
                'liye kam buffer bachta hai.',
            mitigationPrompt:
                'Kya aap kam se kam 30% cushion alag rakh sakte hain?',
            severity: BiasSeverity.medium,
          ),
        );
      }
    }

    // Missing long-term view on high-stakes decisions.
    if (_highStakesRegex.hasMatch(corpus) &&
        draft.horizon.fiveYearNote.trim().isEmpty) {
      flags.add(
        const DecisionBlindSpot(
          id: 'missing_5yr',
          title: 'Missing 5-Year Check',
          subtitle: 'Bade faisle ka long-term note khali hai',
          explanation:
              'Ye ek high-stakes commitment lagta hai, par 5 saal baad ke asar '
              'ka note abhi blank hai.',
          mitigationPrompt:
              'Step 3 mein likho: 5 saal baad is faisle se kaisa mehsoos hoga?',
          severity: BiasSeverity.medium,
        ),
      );
    }

    // Encourage writing a concrete fallback plan before locking in.
    if (draft.mitigationPlan.trim().isEmpty && draft.options.isNotEmpty) {
      flags.add(
        const DecisionBlindSpot(
          id: 'no_mitigation',
          title: 'No Worst-Case Plan',
          subtitle: 'Backup / safety net likhna baki hai',
          explanation:
              'Ek line ka fallback plan likhne se anxiety kam hoti hai aur '
              'blind spots pehle dikh jate hain.',
          mitigationPrompt:
              'Neeche "Worst-case mitigation" mein apna safety plan likho.',
          severity: BiasSeverity.low,
        ),
      );
    }

    return flags;
  }
}
