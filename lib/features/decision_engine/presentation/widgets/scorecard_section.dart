import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/app_components.dart';
import '../../domain/decision_models.dart';

/// Interactive weighted scorecard with optional budget/cost auto-scoring and
/// calm option comparisons ("Stronger fit" / "Balanced fit" / "Higher trade-off")
/// with detailed criterion and budget explanations.
class ScorecardSection extends StatelessWidget {
  const ScorecardSection({
    super.key,
    required this.draft,
    required this.budgetController,
    required this.onBudgetChanged,
    required this.onOptionCostChanged,
    required this.onAutoScoreMoney,
    required this.onWeightChanged,
    required this.onScoreChanged,
    required this.onAddCriterion,
    required this.onRemoveCriterion,
    required this.onAddOption,
    required this.onRemoveOption,
    required this.onChooseOption,
  });

  final DecisionDraft draft;
  final TextEditingController budgetController;
  final ValueChanged<String> onBudgetChanged;
  final void Function(String option, String rawCost) onOptionCostChanged;
  final VoidCallback onAutoScoreMoney;
  final void Function(String criterion, double value) onWeightChanged;
  final void Function(String option, String criterion, double value)
  onScoreChanged;
  final ValueChanged<String> onAddCriterion;
  final ValueChanged<String> onRemoveCriterion;
  final ValueChanged<String> onAddOption;
  final ValueChanged<String> onRemoveOption;
  final ValueChanged<String> onChooseOption;

  Future<void> _promptAdd(
    BuildContext context, {
    required String title,
    required String hint,
    required ValueChanged<String> onSubmit,
  }) async {
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(hintText: hint),
          onSubmitted: (v) => Navigator.of(dialogContext).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (value != null && value.isNotEmpty) onSubmit(value);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final evaluations = draft.evaluateOptions();
    final normalized = draft.normalizedScores();
    final criteria = draft.weights.keys.toList();
    final hasBudgetAndCosts =
        (draft.budgetAvailable ?? 0) > 0 && draft.optionCosts.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Calm option comparison with explanations (no winner/loser language)
        if (evaluations.isNotEmpty) ...[
          Card(
            color: AppTheme.slate,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.analytics_outlined,
                        size: 18,
                        color: AppTheme.gold,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'OPTION COMPARISON (OFFLINE MATH)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.8,
                          color: Colors.white.withValues(alpha: 0.85),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  for (var i = 0; i < evaluations.length; i++) ...[
                    if (i > 0) const SizedBox(height: 10),
                    _EvaluationCard(
                      evaluation: evaluations[i],
                      isChosen: draft.chosenOption == evaluations[i].option,
                      onSelect: () => onChooseOption(evaluations[i].option),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ] else ...[
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Add at least 1 option and set weights above 0 to compare '
                'options objectively.',
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Optional Budget / Savings input for objective Money auto-scoring
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Budget / savings (optional)',
                  style: theme.textTheme.titleMedium,
                ),
                Text(
                  'Apna available paisa aur har option ka estimated kharch '
                  'likho — Money score formula se calculate ho jayega.',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: budgetController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Available budget / savings (₹)',
                    hintText: 'e.g. 500000',
                  ),
                  onChanged: onBudgetChanged,
                ),
                if (draft.options.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  for (final option in draft.options) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _CostInputRow(
                        option: option,
                        initialCost: draft.optionCosts[option],
                        onChanged: (raw) => onOptionCostChanged(option, raw),
                      ),
                    ),
                  ],
                  if (hasBudgetAndCosts)
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton.icon(
                        onPressed: onAutoScoreMoney,
                        icon: const Icon(Icons.calculate_outlined, size: 17),
                        label: const Text('Auto-score Money'),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Criteria Weights
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Criteria importance (0–10)',
                            style: theme.textTheme.titleMedium,
                          ),
                          Text(
                            'Aapke liye sabse zaroori kya hai?',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _promptAdd(
                        context,
                        title: 'Add criterion',
                        hint: 'e.g. Freedom, Health, Learning',
                        onSubmit: onAddCriterion,
                      ),
                      icon: const Icon(Icons.add, size: 17),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final criterion in criteria) ...[
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          criterion,
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${(draft.weights[criterion] ?? 0).round()}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppTheme.slate,
                        ),
                      ),
                      if (criteria.length > 1)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Remove $criterion',
                          icon: const Icon(
                            Icons.close_rounded,
                            size: 16,
                            color: AppTheme.mutedText,
                          ),
                          onPressed: () => onRemoveCriterion(criterion),
                        ),
                    ],
                  ),
                  Slider(
                    value: (draft.weights[criterion] ?? 5).clamp(0, 10),
                    min: 0,
                    max: 10,
                    divisions: 10,
                    activeColor: AppTheme.gold,
                    onChanged: (v) => onWeightChanged(criterion, v),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),

        // Score each option
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Text(
                'Score each option (${draft.options.length})',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppTheme.mutedText,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: () => _promptAdd(
                  context,
                  title: 'Add option',
                  hint: 'e.g. Hybrid path, Wait 3 months',
                  onSubmit: onAddOption,
                ),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Option'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        for (final option in draft.options) ...[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(option, style: theme.textTheme.titleMedium),
                      ),
                      if (draft.chosenOption == option)
                        const StatusPill(
                          label: 'Selected',
                          icon: Icons.check_circle_rounded,
                          color: AppTheme.receivable,
                          backgroundColor: AppTheme.receivableBg,
                        ),
                      if (draft.options.length > 1)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Remove $option',
                          icon: const Icon(
                            Icons.delete_outline,
                            size: 18,
                            color: AppTheme.mutedText,
                          ),
                          onPressed: () => onRemoveOption(option),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  for (final criterion in criteria) ...[
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            criterion,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppTheme.slate,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                        Text(
                          '${(normalized[option]?[criterion] ?? 5).round()}/10',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: (normalized[option]?[criterion] ?? 5).clamp(0, 10),
                      min: 0,
                      max: 10,
                      divisions: 10,
                      activeColor: AppTheme.slate,
                      onChanged: (v) => onScoreChanged(option, criterion, v),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _CostInputRow extends StatefulWidget {
  const _CostInputRow({
    required this.option,
    required this.initialCost,
    required this.onChanged,
  });

  final String option;
  final double? initialCost;
  final ValueChanged<String> onChanged;

  @override
  State<_CostInputRow> createState() => _CostInputRowState();
}

class _CostInputRowState extends State<_CostInputRow> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialCost == null
          ? ''
          : widget.initialCost!.round().toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            widget.option,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 130,
          child: TextField(
            controller: _controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              isDense: true,
              prefixText: '₹ ',
              hintText: 'Cost',
            ),
            onChanged: widget.onChanged,
          ),
        ),
      ],
    );
  }
}

class _EvaluationCard extends StatelessWidget {
  const _EvaluationCard({
    required this.evaluation,
    required this.isChosen,
    required this.onSelect,
  });

  final OptionEvaluation evaluation;
  final bool isChosen;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final isStrong = evaluation.fitLabel == 'Stronger fit';
    final pillColor = isStrong
        ? AppTheme.gold
        : (evaluation.fitLabel == 'Higher trade-off'
              ? const Color(0xFFFFB4AB)
              : Colors.white);

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onSelect,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: isChosen ? 0.22 : 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isChosen
                ? AppTheme.gold
                : Colors.white.withValues(alpha: 0.14),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    evaluation.option,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                StatusPill(
                  label: evaluation.fitLabel,
                  color: pillColor,
                  backgroundColor: Colors.white.withValues(alpha: 0.14),
                ),
                const SizedBox(width: 8),
                Text(
                  '${evaluation.score.toStringAsFixed(1)}/10',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: isStrong ? AppTheme.gold : Colors.white,
                  ),
                ),
                if (isChosen) ...[
                  const SizedBox(width: 6),
                  const Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: AppTheme.gold,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: (evaluation.score / 10).clamp(0.0, 1.0),
                minHeight: 5,
                backgroundColor: Colors.white.withValues(alpha: 0.15),
                valueColor: AlwaysStoppedAnimation(
                  isStrong ? AppTheme.gold : Colors.white70,
                ),
              ),
            ),
            if (evaluation.strengths.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                'Strengths: ${evaluation.strengths.join(' · ')}',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.90),
                ),
              ),
            ],
            if (evaluation.tradeOffs.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(
                'Trade-offs: ${evaluation.tradeOffs.join(' · ')}',
                style: const TextStyle(
                  fontSize: 12,
                  color: Color(0xFFFFCFC9),
                ),
              ),
            ],
            if (evaluation.budgetNote != null) ...[
              const SizedBox(height: 3),
              Text(
                'Budget: ${evaluation.budgetNote}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.gold,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
