/// Deterministic weighted scoring. Runs fully offline.
///
/// [weights]: criterion -> importance (>= 0).
/// [scores]: option -> criterion -> score (0..10).
/// Returns options ranked best first, each with a 0..10 weighted average.
List<({String option, double score})> rankOptions(
  Map<String, double> weights,
  Map<String, Map<String, double>> scores,
) {
  if (weights.values.any((w) => w < 0)) {
    throw ArgumentError('Weights cannot be negative');
  }
  final total = weights.values.fold(0.0, (a, b) => a + b);
  if (total <= 0) throw ArgumentError('At least one weight must be above zero');

  final ranked = <({String option, double score})>[];
  for (final MapEntry(key: option, value: byCriterion) in scores.entries) {
    var sum = 0.0;
    for (final MapEntry(key: criterion, value: weight) in weights.entries) {
      final score = byCriterion[criterion];
      if (score == null || score < 0 || score > 10) {
        throw ArgumentError('$option needs a 0-10 score for $criterion');
      }
      sum += weight * score;
    }
    ranked.add((option: option, score: sum / total));
  }
  return ranked..sort((a, b) => b.score.compareTo(a.score));
}
