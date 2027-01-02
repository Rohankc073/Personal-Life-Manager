import 'decision_models.dart';

/// Parsed intake fields from a spoken/typed dilemma.
class ParsedDecisionIntake {
  const ParsedDecisionIntake({
    required this.title,
    required this.options,
    required this.criteria,
    this.usedLlm = false,
  });

  final String title;
  final List<String> options;
  final List<String> criteria;
  final bool usedLlm;
}

/// Optional LLM seam for dilemma parsing (currently Qwen3-1.7B GGUF; swap to
/// Qwen3-4B / Phi-4-mini / cloud later without touching rules or UI).
abstract interface class DecisionLlmParser {
  Future<ParsedDecisionIntake?> parse(String dilemma);
}

/// Fast offline Hindi/Hinglish/English dilemma intake parser (<1 ms, 0 MB RAM).
class DecisionParser {
  const DecisionParser({this.llmParser});

  final DecisionLlmParser? llmParser;

  static final _choiceSplitter = RegExp(
    r'\s+(?:ya\s+phir|ya|or|vs\.?|versus|या\s+फिर|या)\s+',
    caseSensitive: false,
  );

  static final _leadingConnector = RegExp(
    r'^(?:ya\s+phir|ya|or|vs\.?|versus|या\s+फिर|या)\s+',
    caseSensitive: false,
  );

  static final _leadInStrip = RegExp(
    r'^(?:should\s+i|kya\s+mujhe|kya\s+main|mujhe|main|decide\s+between|'
    r'choose\s+between|confused\s+between|faisla|buy|क्या\s+मुझे|क्या\s+मैं|मुझे)\s+',
    caseSensitive: false,
  );

  static final _tailNoiseStrip = RegExp(
    r'(?:^|\s+)(?:karu|karun|lu|loon|kardu|chahiye|better\s+hai|behtar\s+hai|'
    r'kya\s+karu|decide|'
    r'(?:करना|करनी|लेना|लेनी|रखना|रखनी|होना|होनी|खरीदना|खरीदनी)\s+चाहिए|'
    r'चाहिए|करूं|करू|लूं|लू)\s*[?.!।]*$',
    caseSensitive: false,
  );

  static const _criterionAliases = <String, List<String>>{
    'Money': [
      'money', 'salary', 'paisa', 'paise', 'income', 'budget', 'bajat',
      'price', 'cost', 'savings', 'bachat', 'return', 'profit', 'emi',
      'पैसा', 'पैसे', 'सैलरी', 'बजट', 'बचत', 'खर्च',
    ],
    'Peace of Mind': [
      'peace', 'stress', 'mental', 'sukoon', 'shanti', 'tension', 'happy',
      'happiness', 'comfort', 'सुकून', 'शांति', 'टेंशन', 'तनाव',
    ],
    'Family Stability': [
      'family', 'parivar', 'parivaar', 'parents', 'kids', 'stability',
      'security', 'safe', 'shaadi', 'परिवार', 'सुरक्षा', 'शादी',
    ],
    'Career Growth': [
      'career', 'growth', 'job', 'startup', 'business', 'skill', 'learning',
      'promotion', 'future', 'करियर', 'नौकरी', 'बिज़नेस', 'बिजनेस',
    ],
    'Time': [
      'time', 'waqt', 'samay', 'hours', 'commute', 'balance', 'free time',
      'समय', 'वक्त',
    ],
  };

  /// Parses raw text offline into title, candidate options, and criteria.
  ParsedDecisionIntake parseOffline(String input) {
    final clean = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) {
      return const ParsedDecisionIntake(
        title: '',
        options: [],
        criteria: kDefaultDecisionCriteria,
      );
    }

    // Split by sentence ends first so comma-separated 3+ option lists
    // ("A, B, or C") stay intact before extracting options.
    final sentences = clean
        .split(
          RegExp(
            r'[;.!?।]+\s*|\s+(?:because|kyunki|since)\s+',
            caseSensitive: false,
          ),
        )
        .map((p) => p.trim())
        .where((p) => p.isNotEmpty)
        .toList();
    final choiceClause = sentences.firstWhere(
      (p) => _hasChoiceStructure(p.replaceFirst(_leadInStrip, '')),
      orElse: () => sentences.isNotEmpty ? sentences.first : clean,
    );

    final options = _extractOptions(choiceClause);
    final criteria = _detectCriteria(clean.toLowerCase());
    final title = options.length >= 2
        ? '${options[0]} vs ${options[1]}'
        : _buildTitle(choiceClause);

    return ParsedDecisionIntake(
      title: title,
      options: options,
      criteria: criteria,
    );
  }

  /// Runs offline rules first and optionally refines via [llmParser].
  Future<ParsedDecisionIntake> parseWithFallback(
    String input, {
    bool useLlm = false,
    void Function(Object error)? onLlmError,
  }) async {
    final offline = parseOffline(input);
    final llm = llmParser;
    if (!useLlm || llm == null || input.trim().isEmpty) return offline;
    try {
      final ai = await llm.parse(input.trim());
      if (ai == null) return offline;
      return ParsedDecisionIntake(
        title: ai.title.trim().isNotEmpty ? ai.title.trim() : offline.title,
        options: ai.options.isNotEmpty ? _dedupe(ai.options) : offline.options,
        criteria: ai.criteria.isNotEmpty
            ? _mergeCriteria(ai.criteria, offline.criteria)
            : offline.criteria,
        usedLlm: true,
      );
    } catch (error) {
      onLlmError?.call(error);
      return offline;
    }
  }

  static bool _hasChoiceStructure(String text) {
    if (_choiceSplitter.hasMatch(text)) return true;
    final segments = text
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    return segments.length >= 2 &&
        segments.skip(1).any((s) => _leadingConnector.hasMatch(s));
  }

  static List<String> _extractOptions(String clause) {
    final cleaned = clause.replaceFirst(_leadInStrip, '').trim();
    final commaParts = cleaned
        .split(',')
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty)
        .toList();

    // Case 1: Comma-separated option list like "A, B, or C" / "A, B, ya C".
    final connectorIdx = commaParts.indexWhere(
      (s) => _leadingConnector.hasMatch(s),
    );
    if (connectorIdx >= 1) {
      final listSegments = <String>[
        for (var i = 0; i <= connectorIdx; i++)
          i == connectorIdx
              ? commaParts[i].replaceFirst(_leadingConnector, '').trim()
              : commaParts[i],
      ];
      final out = <String>[];
      for (final segment in listSegments) {
        for (final piece in segment.split(_choiceSplitter)) {
          final option = _cleanOption(piece, stripPurpose: false);
          if (option.isNotEmpty) out.add(option);
        }
      }
      final deduped = _dedupe(out).take(4).toList();
      if (deduped.length >= 2) return deduped;
    }

    // Case 2: Single choice clause with trailing criteria hint after a comma.
    final choicePart = commaParts.firstWhere(
      (s) => _choiceSplitter.hasMatch(s),
      orElse: () => cleaned,
    );
    if (!_choiceSplitter.hasMatch(choicePart)) return const [];

    final raw = choicePart.split(_choiceSplitter);
    final out = <String>[];
    for (var i = 0; i < raw.length; i++) {
      final option = _cleanOption(raw[i], stripPurpose: i == raw.length - 1);
      if (option.isNotEmpty) out.add(option);
    }
    return _dedupe(out).take(4).toList();
  }

  static String _cleanOption(String raw, {bool stripPurpose = false}) {
    var out = raw
        .trim()
        .replaceFirst(_leadInStrip, '')
        .replaceFirst(_tailNoiseStrip, '');
    if (stripPurpose) {
      out = out.replaceFirst(RegExp(r'\s+for\s+.*$', caseSensitive: false), '');
    }
    out = out.replaceAll(RegExp(r'[?.!।,"]+$'), '').trim();
    if (out.isEmpty) return '';
    // Keep very short options clean; cap runaway clauses at 48 chars.
    if (out.length > 48) {
      out = out.split(' ').take(6).join(' ').trim();
    }
    return out[0].toUpperCase() + out.substring(1);
  }

  static String _buildTitle(String clause) {
    final cleaned = clause
        .replaceFirst(_leadInStrip, '')
        .replaceFirst(_tailNoiseStrip, '')
        .replaceAll(RegExp(r'[?.!।]+$'), '')
        .trim();
    if (cleaned.isEmpty) return 'New Faisla';
    final short = cleaned.length > 48
        ? '${cleaned.substring(0, 45).trim()}…'
        : cleaned;
    return short[0].toUpperCase() + short.substring(1);
  }

  static List<String> _detectCriteria(String lower) {
    final matched = <String>[];
    for (final entry in _criterionAliases.entries) {
      if (entry.value.any((kw) => lower.contains(kw))) {
        matched.add(entry.key);
      }
    }
    if (matched.isEmpty) return kDefaultDecisionCriteria;
    // Always keep the 5 core defaults available, with mentioned ones first.
    return _dedupe([...matched, ...kDefaultDecisionCriteria]);
  }

  static String? _canonicalizeCriterion(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    for (final entry in _criterionAliases.entries) {
      if (entry.key.toLowerCase() == lower ||
          entry.value.any((kw) => lower.contains(kw))) {
        return entry.key;
      }
    }
    // Keep compact custom criteria (1–2 words); drop noisy LLM sentence fragments.
    final words = clean.split(RegExp(r'\s+'));
    if (words.length > 2) return null;
    return clean;
  }

  static List<String> _mergeCriteria(List<String> ai, List<String> offline) {
    final mapped = <String>[];
    for (final item in ai) {
      final canonical = _canonicalizeCriterion(item);
      if (canonical != null) mapped.add(canonical);
    }
    return _dedupe([...mapped, ...offline]);
  }

  static List<String> _dedupe(List<String> items) {
    final seen = <String>{};
    final out = <String>[];
    for (final item in items) {
      final clean = item.trim();
      final key = clean.toLowerCase();
      if (clean.isEmpty || !seen.add(key)) continue;
      out.add(clean);
    }
    return out;
  }
}
