import 'dart:convert';

import 'scorecard.dart';

/// Default scorecard criteria specified for Faisla.
const List<String> kDefaultDecisionCriteria = [
  'Money',
  'Peace of Mind',
  'Family Stability',
  'Career Growth',
  'Time',
];

enum DecisionStatus {
  open,
  decided,
  archived;

  static DecisionStatus fromRaw(String? raw) => switch (raw?.toLowerCase()) {
    'decided' => DecisionStatus.decided,
    'archived' => DecisionStatus.archived,
    _ => DecisionStatus.open,
  };

  String get label => switch (this) {
    DecisionStatus.open => 'Open',
    DecisionStatus.decided => 'Decided',
    DecisionStatus.archived => 'Archived',
  };
}

enum DecisionDomain {
  career,
  finance,
  purchase,
  relationship,
  health,
  general;

  String get label => switch (this) {
    DecisionDomain.career => 'Career',
    DecisionDomain.finance => 'Money / Invest',
    DecisionDomain.purchase => 'Big Purchase',
    DecisionDomain.relationship => 'Family / Relation',
    DecisionDomain.health => 'Health',
    DecisionDomain.general => 'Life Choice',
  };
}

enum BiasSeverity {
  low,
  medium,
  high;

  static BiasSeverity fromRaw(String? raw) => switch (raw?.toLowerCase()) {
    'high' => BiasSeverity.high,
    'medium' => BiasSeverity.medium,
    _ => BiasSeverity.low,
  };

  String get label => switch (this) {
    BiasSeverity.high => 'High risk',
    BiasSeverity.medium => 'Watch out',
    BiasSeverity.low => 'Check',
  };
}

class ClarifyingQa {
  const ClarifyingQa({
    required this.question,
    required this.subtitle,
    this.answer = '',
  });

  /// Primary Hinglish prompt shown to the user.
  final String question;

  /// Short English subtitle for clarity.
  final String subtitle;

  final String answer;

  ClarifyingQa copyWith({String? question, String? subtitle, String? answer}) =>
      ClarifyingQa(
        question: question ?? this.question,
        subtitle: subtitle ?? this.subtitle,
        answer: answer ?? this.answer,
      );

  Map<String, dynamic> toJson() => {
    'q': question,
    'sub': subtitle,
    'a': answer,
  };

  factory ClarifyingQa.fromJson(Map<String, dynamic> json) => ClarifyingQa(
    question: (json['q'] ?? '').toString(),
    subtitle: (json['sub'] ?? '').toString(),
    answer: (json['a'] ?? '').toString(),
  );
}

class DecisionBlindSpot {
  const DecisionBlindSpot({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.explanation,
    required this.mitigationPrompt,
    required this.severity,
  });

  final String id;

  /// Hinglish / short recognizable badge title.
  final String title;

  /// Clear English name (e.g., "Sunk-Cost Fallacy").
  final String subtitle;

  final String explanation;
  final String mitigationPrompt;
  final BiasSeverity severity;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'explanation': explanation,
    'mitigation_prompt': mitigationPrompt,
    'severity': severity.name,
  };

  factory DecisionBlindSpot.fromJson(Map<String, dynamic> json) =>
      DecisionBlindSpot(
        id: (json['id'] ?? '').toString(),
        title: (json['title'] ?? '').toString(),
        subtitle: (json['subtitle'] ?? '').toString(),
        explanation: (json['explanation'] ?? '').toString(),
        mitigationPrompt: (json['mitigation_prompt'] ?? '').toString(),
        severity: BiasSeverity.fromRaw(json['severity'] as String?),
      );
}

class DecisionHorizon {
  const DecisionHorizon({
    this.todayNote = '',
    this.tenMinNote = '',
    this.tenMonthNote = '',
    this.tenYearNote = '',
    this.oneYearNote = '',
    this.fiveYearNote = '',
  });

  final String todayNote;
  final String tenMinNote;
  final String tenMonthNote;
  final String tenYearNote;
  final String oneYearNote;
  final String fiveYearNote;

  bool get hasAny =>
      todayNote.trim().isNotEmpty ||
      tenMinNote.trim().isNotEmpty ||
      tenMonthNote.trim().isNotEmpty ||
      tenYearNote.trim().isNotEmpty ||
      oneYearNote.trim().isNotEmpty ||
      fiveYearNote.trim().isNotEmpty;

  DecisionHorizon copyWith({
    String? todayNote,
    String? tenMinNote,
    String? tenMonthNote,
    String? tenYearNote,
    String? oneYearNote,
    String? fiveYearNote,
  }) => DecisionHorizon(
    todayNote: todayNote ?? this.todayNote,
    tenMinNote: tenMinNote ?? this.tenMinNote,
    tenMonthNote: tenMonthNote ?? this.tenMonthNote,
    tenYearNote: tenYearNote ?? this.tenYearNote,
    oneYearNote: oneYearNote ?? this.oneYearNote,
    fiveYearNote: fiveYearNote ?? this.fiveYearNote,
  );
}

/// Structured explanation for one option (no "winner/loser" framing).
class OptionEvaluation {
  const OptionEvaluation({
    required this.option,
    required this.score,
    required this.fitLabel,
    required this.strengths,
    required this.tradeOffs,
    this.budgetNote,
  });

  final String option;
  final double score;

  /// Calm relative label: "Stronger fit", "Balanced fit", or "Higher trade-off".
  final String fitLabel;
  final List<String> strengths;
  final List<String> tradeOffs;
  final String? budgetNote;
}

/// Pure offline Money score (0..10) based on share of available budget used.
double suggestedMoneyScore(double budgetAvailable, double estimatedCost) {
  if (budgetAvailable <= 0) return 5.0;
  if (estimatedCost <= 0) return 10.0;
  if (estimatedCost > budgetAvailable) return 0.0;
  final ratio = estimatedCost / budgetAvailable;
  if (ratio <= 0.15) return 9.0;
  if (ratio <= 0.30) return 8.0;
  if (ratio <= 0.50) return 6.0;
  if (ratio <= 0.70) return 4.0;
  if (ratio <= 0.90) return 2.0;
  return 1.0;
}

String _formatInrCompact(double amount) {
  final rounded = amount.round();
  final digits = rounded.abs().toString();
  final prefix = rounded < 0 ? '-₹' : '₹';
  if (digits.length <= 3) return '$prefix$digits';
  final last3 = digits.substring(digits.length - 3);
  var rest = digits.substring(0, digits.length - 3);
  final buf = StringBuffer();
  while (rest.length > 2) {
    buf.write(',${rest.substring(rest.length - 2)}');
    rest = rest.substring(0, rest.length - 2);
  }
  return '$prefix$rest${buf.toString()},$last3';
}

/// Extra structured metadata stored in `decisions.blind_spots_json` so zero DB
/// migration is required. Decodes legacy JSON lists (`[]` or `["flag"]`) cleanly.
class DecisionMetadata {
  const DecisionMetadata({
    this.flags = const [],
    this.mitigationPlan = '',
    this.chosenOption,
    this.todayNote = '',
    this.tenMinNote = '',
    this.tenMonthNote = '',
    this.tenYearNote = '',
    this.clarifyingQa = const [],
    this.budgetAvailable,
    this.optionCosts = const {},
  });

  final List<DecisionBlindSpot> flags;
  final String mitigationPlan;
  final String? chosenOption;
  final String todayNote;
  final String tenMinNote;
  final String tenMonthNote;
  final String tenYearNote;
  final List<ClarifyingQa> clarifyingQa;
  final double? budgetAvailable;
  final Map<String, double> optionCosts;

  String toJsonString() => jsonEncode({
    'flags': [for (final f in flags) f.toJson()],
    'mitigation': mitigationPlan,
    'chosen_option': chosenOption,
    'today_note': todayNote,
    'ten_min': tenMinNote,
    'ten_month': tenMonthNote,
    'ten_year': tenYearNote,
    'clarifying_qa': [for (final qa in clarifyingQa) qa.toJson()],
    'budget_available': budgetAvailable,
    'option_costs': optionCosts,
  });

  factory DecisionMetadata.fromJsonString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const DecisionMetadata();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        // Legacy format: simple list of flag strings.
        return DecisionMetadata(
          flags: [
            for (var i = 0; i < decoded.length; i++)
              if (decoded[i] is String &&
                  (decoded[i] as String).trim().isNotEmpty)
                DecisionBlindSpot(
                  id: 'legacy_$i',
                  title: (decoded[i] as String).trim(),
                  subtitle: 'Saved note',
                  explanation: '',
                  mitigationPrompt: '',
                  severity: BiasSeverity.medium,
                ),
          ],
        );
      }
      if (decoded is Map<String, dynamic>) {
        final rawFlags = decoded['flags'];
        final rawQa = decoded['clarifying_qa'];
        final rawBudget = decoded['budget_available'];
        final rawCosts = decoded['option_costs'];
        return DecisionMetadata(
          flags: [
            if (rawFlags is List)
              for (final item in rawFlags)
                if (item is Map)
                  DecisionBlindSpot.fromJson(
                    item.map((k, v) => MapEntry(k.toString(), v)),
                  ),
          ],
          mitigationPlan: (decoded['mitigation'] ?? '').toString(),
          chosenOption: decoded['chosen_option'] is String &&
                  (decoded['chosen_option'] as String).trim().isNotEmpty
              ? (decoded['chosen_option'] as String).trim()
              : null,
          todayNote: (decoded['today_note'] ?? '').toString(),
          tenMinNote: (decoded['ten_min'] ?? '').toString(),
          tenMonthNote: (decoded['ten_month'] ?? '').toString(),
          tenYearNote: (decoded['ten_year'] ?? '').toString(),
          clarifyingQa: [
            if (rawQa is List)
              for (final item in rawQa)
                if (item is Map)
                  ClarifyingQa.fromJson(
                    item.map((k, v) => MapEntry(k.toString(), v)),
                  ),
          ],
          budgetAvailable: rawBudget is num && rawBudget >= 0
              ? rawBudget.toDouble()
              : null,
          optionCosts: rawCosts is Map
              ? {
                  for (final e in rawCosts.entries)
                    if (e.value is num && (e.value as num) >= 0)
                      e.key.toString(): (e.value as num).toDouble(),
                }
              : const {},
        );
      }
    } catch (_) {
      // Corrupt metadata falls back safely instead of crashing the list.
    }
    return const DecisionMetadata();
  }
}

/// Complete domain view of a Faisla decision draft or persisted record.
class DecisionDraft {
  const DecisionDraft({
    this.id,
    this.title = '',
    this.dilemmaText = '',
    this.options = const [],
    this.weights = const {},
    this.scores = const {},
    this.horizon = const DecisionHorizon(),
    this.blindSpots = const [],
    this.mitigationPlan = '',
    this.clarifyingQa = const [],
    this.chosenOption,
    this.status = DecisionStatus.open,
    this.reviewDueAt,
    this.usedLlm = false,
    this.budgetAvailable,
    this.optionCosts = const {},
  });

  final String? id;
  final String title;
  final String dilemmaText;
  final List<String> options;
  final Map<String, double> weights;
  final Map<String, Map<String, double>> scores;
  final DecisionHorizon horizon;
  final List<DecisionBlindSpot> blindSpots;
  final String mitigationPlan;
  final List<ClarifyingQa> clarifyingQa;
  final String? chosenOption;
  final DecisionStatus status;
  final DateTime? reviewDueAt;
  final bool usedLlm;
  final double? budgetAvailable;
  final Map<String, double> optionCosts;

  /// Creates default equal weights (5/10) across the 5 standard criteria.
  static Map<String, double> defaultWeights() => {
    for (final c in kDefaultDecisionCriteria) c: 5.0,
  };

  /// Ensures every option has a complete 0..10 score entry for every criterion.
  Map<String, Map<String, double>> normalizedScores() {
    final out = <String, Map<String, double>>{};
    for (final option in options) {
      final cleanOption = option.trim();
      if (cleanOption.isEmpty) continue;
      final existing = scores[cleanOption] ?? const <String, double>{};
      out[cleanOption] = {
        for (final criterion in weights.keys)
          criterion: (existing[criterion] ?? 5.0).clamp(0.0, 10.0),
      };
    }
    return out;
  }

  /// Safely delegates weighted ranking to [rankOptions] in `scorecard.dart`.
  /// Returns an empty list if options or positive weights are missing.
  List<({String option, double score})> rankedOptions() {
    final cleanOptions = options
        .map((o) => o.trim())
        .where((o) => o.isNotEmpty)
        .toList();
    if (cleanOptions.isEmpty || weights.isEmpty) return const [];
    final totalWeight = weights.values.fold(0.0, (a, b) => a + b);
    if (totalWeight <= 0) return const [];
    return rankOptions(weights, normalizedScores());
  }

  /// Evaluates each option calmly (Stronger fit / Balanced fit / Higher
  /// trade-off) with criterion strengths, trade-offs, and optional budget note.
  List<OptionEvaluation> evaluateOptions() {
    final ranked = rankedOptions();
    if (ranked.isEmpty) return const [];
    final normalized = normalizedScores();
    final topScore = ranked.first.score;
    final bottomScore = ranked.last.score;

    return [
      for (final item in ranked)
        () {
          final byCrit = normalized[item.option] ?? const <String, double>{};
          final contributions = <({String criterion, double pts, double score, double weight})>[
            for (final e in weights.entries)
              if (e.value > 0)
                (
                  criterion: e.key,
                  pts: e.value * (byCrit[e.key] ?? 5.0),
                  score: byCrit[e.key] ?? 5.0,
                  weight: e.value,
                ),
          ]..sort((a, b) => b.pts.compareTo(a.pts));

          final strengths = [
            for (final c in contributions.take(2))
              if (c.score >= 6) '${c.criterion} (${c.score.round()}/10)',
          ];
          final tradeOffs = [
            for (final c in contributions.reversed)
              if (c.weight >= 5 && c.score <= 4)
                '${c.criterion} (${c.score.round()}/10)',
          ].take(2).toList();

          String? budgetNote;
          final budget = budgetAvailable;
          final cost = optionCosts[item.option];
          if (budget != null && budget > 0 && cost != null && cost >= 0) {
            if (cost > budget) {
              budgetNote =
                  'Exceeds ${_formatInrCompact(budget)} budget by '
                  '${_formatInrCompact(cost - budget)}';
            } else {
              final pct = ((cost / budget) * 100).round();
              final left = budget - cost;
              budgetNote =
                  'Uses $pct% of ${_formatInrCompact(budget)} '
                  '(leaves ${_formatInrCompact(left)} buffer)';
            }
          }

          final String fitLabel;
          if (ranked.length == 1) {
            fitLabel = 'Baseline';
          } else if ((topScore - bottomScore) < 0.4) {
            fitLabel = 'Close fit';
          } else if (item.score >= topScore - 0.35) {
            fitLabel = 'Stronger fit';
          } else if (item.score <= bottomScore + 0.35) {
            fitLabel = 'Higher trade-off';
          } else {
            fitLabel = 'Balanced fit';
          }

          return OptionEvaluation(
            option: item.option,
            score: item.score,
            fitLabel: fitLabel,
            strengths: strengths,
            tradeOffs: tradeOffs,
            budgetNote: budgetNote,
          );
        }(),
    ];
  }

  String encodeOptions() => jsonEncode(
    options.map((o) => o.trim()).where((o) => o.isNotEmpty).toList(),
  );

  String encodeWeights() => jsonEncode(weights);

  String encodeScores() => jsonEncode(normalizedScores());

  String encodeMetadata() => DecisionMetadata(
    flags: blindSpots,
    mitigationPlan: mitigationPlan.trim(),
    chosenOption: chosenOption,
    todayNote: horizon.todayNote.trim(),
    tenMinNote: horizon.tenMinNote.trim(),
    tenMonthNote: horizon.tenMonthNote.trim(),
    tenYearNote: horizon.tenYearNote.trim(),
    clarifyingQa: clarifyingQa,
    budgetAvailable: budgetAvailable,
    optionCosts: optionCosts,
  ).toJsonString();

  static List<String> decodeOptions(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return [
          for (final item in decoded)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }
    } catch (_) {}
    return const [];
  }

  static Map<String, double> decodeWeights(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return {
          for (final e in decoded.entries)
            if (e.value is num)
              e.key.toString(): (e.value as num).toDouble().clamp(0.0, 10.0),
        };
      }
    } catch (_) {}
    return const {};
  }

  static Map<String, Map<String, double>> decodeScores(String? raw) {
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return {
          for (final optionEntry in decoded.entries)
            if (optionEntry.value is Map)
              optionEntry.key.toString(): {
                for (final c in (optionEntry.value as Map).entries)
                  if (c.value is num)
                    c.key.toString():
                        (c.value as num).toDouble().clamp(0.0, 10.0),
              },
        };
      }
    } catch (_) {}
    return const {};
  }

  static const _unset = Object();

  DecisionDraft copyWith({
    Object? id = _unset,
    String? title,
    String? dilemmaText,
    List<String>? options,
    Map<String, double>? weights,
    Map<String, Map<String, double>>? scores,
    DecisionHorizon? horizon,
    List<DecisionBlindSpot>? blindSpots,
    String? mitigationPlan,
    List<ClarifyingQa>? clarifyingQa,
    Object? chosenOption = _unset,
    DecisionStatus? status,
    Object? reviewDueAt = _unset,
    bool? usedLlm,
    Object? budgetAvailable = _unset,
    Map<String, double>? optionCosts,
  }) => DecisionDraft(
    id: identical(id, _unset) ? this.id : id as String?,
    title: title ?? this.title,
    dilemmaText: dilemmaText ?? this.dilemmaText,
    options: options ?? this.options,
    weights: weights ?? this.weights,
    scores: scores ?? this.scores,
    horizon: horizon ?? this.horizon,
    blindSpots: blindSpots ?? this.blindSpots,
    mitigationPlan: mitigationPlan ?? this.mitigationPlan,
    clarifyingQa: clarifyingQa ?? this.clarifyingQa,
    chosenOption: identical(chosenOption, _unset)
        ? this.chosenOption
        : chosenOption as String?,
    status: status ?? this.status,
    reviewDueAt: identical(reviewDueAt, _unset)
        ? this.reviewDueAt
        : reviewDueAt as DateTime?,
    usedLlm: usedLlm ?? this.usedLlm,
    budgetAvailable: identical(budgetAvailable, _unset)
        ? this.budgetAvailable
        : budgetAvailable as double?,
    optionCosts: optionCosts ?? this.optionCosts,
  );
}
