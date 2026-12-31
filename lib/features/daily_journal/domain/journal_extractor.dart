import 'journal_models.dart';

/// Pluggable seam for LLM-backed journal extraction (currently Qwen GGUF;
/// swap implementation without touching UI or repositories).
abstract interface class JournalLlmExtractor {
  Future<JournalExtraction?> extract(String transcript);
}

/// Fast offline extractor for Hindi, Hinglish, and English end-of-day
/// reflections. Always runs first (<1 ms, 0 MB RAM) and merges cleanly with
/// optional LLM extraction from [JournalLlmExtractor].
class JournalExtractor {
  const JournalExtractor({this.llmExtractor});

  final JournalLlmExtractor? llmExtractor;

  static const _moodKeywords = <JournalMood, List<String>>{
    JournalMood.calm: [
      'calm', 'peaceful', 'relaxed', 'shant', 'shaant', 'sukoon', 'chill',
      'शांत', 'सुकून', 'आराम',
    ],
    JournalMood.happy: [
      'happy', 'great', 'good', 'awesome', 'amazing', 'fun', 'khush', 'accha',
      'achha', 'maza', 'mast', 'badhiya', 'खुश', 'अच्छा', 'बढ़िया', 'मज़ा',
    ],
    JournalMood.productive: [
      'productive', 'focused', 'crushed', 'accomplished', 'finished all',
      'mehnat', 'kaam khatam', 'sab kaam', 'प्रोडक्टिव', 'मेहनत', 'पूरा किया',
    ],
    JournalMood.stressed: [
      'stressed', 'stress', 'anxious', 'overwhelmed', 'tension', 'angry',
      'frustrated', 'worried', 'gussa', 'pareshan', 'sad', 'dukhi',
      'तनाव', 'टेंशन', 'परेशान', 'गुस्सा', 'दुखी',
    ],
    JournalMood.tired: [
      'tired', 'exhausted', 'sleepy', 'drained', 'fatigue', 'thaka', 'thak',
      'thakan', 'neend', 'थका', 'थकान', 'नींद',
    ],
  };

  static const _winKeywords = [
    'helped', 'help', 'good deed', 'donated', 'donation', 'proud', 'win',
    'achieved', 'completed', 'finished', 'saved', 'exercised', 'workout',
    'madad', 'daan', 'seva', 'khushi di', 'jeet', 'poora kiya', 'pura kiya',
    'मदद', 'दान', 'सेवा', 'जीत', 'शाबाश', 'अच्छा काम', 'पूरा किया',
  ];

  static const _tomorrowPrefixes = [
    'kal subah', 'kal shaam', 'kal raat', 'kal', 'tomorrow morning',
    'tomorrow evening', 'tomorrow', 'next day', 'agle din',
    'कल सुबह', 'कल शाम', 'कल रात', 'कल', 'अगले दिन',
  ];

  static const _tomorrowCues = [
    'plan', 'have to', 'need to', 'will ', 'should ', 'must ', 'to do',
    'karna hai', 'karni hai', 'karne hain', 'lena hai', 'leni hai',
    'dena hai', 'bharna hai', 'jana hai', 'jaana hai', 'milna hai',
    'करना है', 'करनी है', 'लेना है', 'लेनी है', 'देना है', 'भरना है',
    'जाना है', 'मिलना है',
  ];

  static final _tomorrowPrefixRegexes = [
    for (final p in _tomorrowPrefixes)
      RegExp('(?:^|[\\s,.;:!?()।])${RegExp.escape(p)}(?=\$|\\s|[,.;:!?()।])'),
  ];

  static final _pastCueRegex = RegExp(
    r'\b(?:tha|thi|hua|hui|aaya|aayi|gaya|gayi|kiya|kar diya|yesterday)\b',
  );

  static final _energyPattern = RegExp(
    r'(?:energy|उर्जा|ऊर्जा)\s*(?:is|hai|:|=)?\s*([1-5])(?:\s*/\s*5)?',
    caseSensitive: false,
  );

  /// Runs instant offline rule extraction.
  JournalExtraction extractOffline(String transcript) {
    final clean = transcript.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return const JournalExtraction(rawTranscript: '');

    final lower = clean.toLowerCase();
    final mood = _detectMood(lower);
    final energy = _detectEnergy(clean, mood);

    final clauses = _splitClauses(clean);
    final events = <String>[];
    final wins = <String>[];
    final tomorrow = <String>[];

    for (final rawClause in clauses) {
      final clause = rawClause.trim();
      if (clause.isEmpty) continue;
      final lc = clause.toLowerCase();

      if (_isTomorrowPlan(lc)) {
        final task = _cleanTomorrowItem(clause);
        if (task.isNotEmpty) tomorrow.add(task);
        continue;
      }

      if (_isWin(lc)) {
        final win = _capitalize(clause);
        wins.add(win);
        events.add(win);
        continue;
      }

      // Skip pure mood-only filler clauses from events if mood was matched.
      if (_isMoodOnlyClause(lc)) continue;
      events.add(_capitalize(clause));
    }

    return JournalExtraction(
      rawTranscript: clean,
      events: _dedupe(events),
      goodDeeds: _dedupe(wins),
      mood: mood,
      energyScore: energy,
      nextDayPlan: _dedupe(tomorrow),
    );
  }

  /// Runs offline rules first, then refines via [llmExtractor] if configured.
  /// When [llmExtractor] returns non-empty lists, those are preferred over
  /// raw rule-split clauses to avoid duplicate fuzzy To-Dos.
  Future<JournalExtraction> extractWithFallback(
    String transcript, {
    bool useLlm = false,
    void Function(Object error)? onLlmError,
  }) async {
    final offline = extractOffline(transcript);
    final llm = llmExtractor;
    if (!useLlm || llm == null || offline.rawTranscript.isEmpty) {
      return offline;
    }
    try {
      final ai = await llm.extract(offline.rawTranscript);
      if (ai == null) return offline;
      return JournalExtraction(
        rawTranscript: offline.rawTranscript,
        events: _dedupe(ai.events.isNotEmpty ? ai.events : offline.events),
        goodDeeds: _dedupe(
          ai.goodDeeds.isNotEmpty ? ai.goodDeeds : offline.goodDeeds,
        ),
        mood: ai.mood ?? offline.mood,
        energyScore: ai.energyScore ?? offline.energyScore,
        nextDayPlan: _dedupe(
          ai.nextDayPlan.isNotEmpty ? ai.nextDayPlan : offline.nextDayPlan,
        ),
        usedLlm: true,
      );
    } catch (error) {
      onLlmError?.call(error);
      return offline;
    }
  }

  static List<String> _splitClauses(String text) {
    return text
        .split(RegExp(r'[.।!;\n]+|,\s*(?:aur|and|phir|then|but|lekin)?\s*'))
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
  }

  static JournalMood? _detectMood(String lower) {
    JournalMood? bestMood;
    var bestScore = 0;
    for (final entry in _moodKeywords.entries) {
      var score = 0;
      for (final keyword in entry.value) {
        if (lower.contains(keyword)) score++;
      }
      if (score > bestScore) {
        bestScore = score;
        bestMood = entry.key;
      }
    }
    return bestMood;
  }

  static int? _detectEnergy(String text, JournalMood? mood) {
    final match = _energyPattern.firstMatch(text);
    if (match != null) return int.tryParse(match.group(1)!);
    return switch (mood) {
      JournalMood.productive => 5,
      JournalMood.happy => 4,
      JournalMood.calm => 3,
      JournalMood.stressed => 2,
      JournalMood.tired => 2,
      null => null,
    };
  }

  static bool _isWin(String lower) =>
      _winKeywords.any((keyword) => lower.contains(keyword));

  static bool _isTomorrowPlan(String lower) {
    final padded = ' $lower ';
    final hasTomorrow = _tomorrowPrefixRegexes.any((re) => re.hasMatch(padded));
    if (hasTomorrow) {
      // Ignore past-tense Hindi "kal ... tha/hua/gaya/fix kar diya" clauses.
      // Intentionally excludes "the" because it collides with English "the".
      if (_pastCueRegex.hasMatch(lower) &&
          !lower.contains('nahi karna') &&
          !lower.contains('hai')) {
        return false;
      }
      return true;
    }
    return lower.startsWith('plan:') || lower.startsWith('todo:');
  }

  static bool _isMoodOnlyClause(String lower) {
    final words = lower.split(RegExp(r'\s+'));
    if (words.length > 5) return false;
    final hasMood = _moodKeywords.values.any(
      (list) => list.any((k) => lower.contains(k)),
    );
    return hasMood &&
        (lower.contains('mood') ||
            lower.contains('felt') ||
            lower.contains('feeling') ||
            lower.contains('din') ||
            lower.contains('day') ||
            lower.contains('दिन'));
  }

  static String _cleanTomorrowItem(String clause) {
    var out = clause.trim();
    for (final prefix in _tomorrowPrefixes) {
      final regex = RegExp(
        '^${RegExp.escape(prefix)}\\s+',
        caseSensitive: false,
      );
      out = out.replaceFirst(regex, '');
    }
    out = out
        .replaceFirst(
          RegExp(r'^(?:plan|todo|to-do|remind me to|mujhe|मुझे)\s*:?\s*', caseSensitive: false),
          '',
        )
        .replaceFirst(
          RegExp(r'^(?:ko|ki|ke|for|to)\s+', caseSensitive: false),
          '',
        )
        .trim();
    // Strip trailing boilerplate only when preceded by a verb/noun.
    for (final cue in _tomorrowCues) {
      if (out.toLowerCase() == cue.trim()) return '';
    }
    return out.isEmpty ? '' : _capitalize(out);
  }

  static String _capitalize(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '';
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }

  static List<String> _dedupe(List<String> items) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in items) {
      final clean = item.trim();
      final key = normalizeJournalItemKey(clean);
      if (clean.isEmpty || key.isEmpty || !seen.add(key)) continue;
      out.add(clean);
    }
    return out;
  }
}
