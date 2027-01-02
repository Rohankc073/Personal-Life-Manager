import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/widgets/app_components.dart';
import '../../domain/decision_models.dart';

/// Blind-Spot & Risk Radar + Worst-case mitigation plan + check-in date.
class BlindSpotSection extends StatelessWidget {
  const BlindSpotSection({
    super.key,
    required this.flags,
    required this.mitigationController,
    required this.status,
    required this.reviewDueAt,
    required this.chosenOption,
    required this.topOption,
    this.topEvaluation,
    required this.onStatusChanged,
    required this.onPickReviewDate,
    required this.onClearReviewDate,
  });

  final List<DecisionBlindSpot> flags;
  final TextEditingController mitigationController;
  final DecisionStatus status;
  final DateTime? reviewDueAt;
  final String? chosenOption;
  final ({String option, double score})? topOption;
  final OptionEvaluation? topEvaluation;
  final ValueChanged<DecisionStatus> onStatusChanged;
  final VoidCallback onPickReviewDate;
  final VoidCallback onClearReviewDate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final selected = chosenOption ?? topOption?.option;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Decision summary banner
        if (selected != null) ...[
          Card(
            color: AppTheme.receivableBg,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              side: const BorderSide(color: AppTheme.receivableBorder),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_outlined,
                    color: AppTheme.receivable,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          chosenOption != null
                              ? 'Your selected option'
                              : 'Stronger fit (based on your inputs)',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.receivable,
                          ),
                        ),
                        Text(
                          topOption != null && topOption!.option == selected
                              ? '$selected (${topOption!.score.toStringAsFixed(1)}/10)'
                              : selected,
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppTheme.receivable,
                          ),
                        ),
                        if (topEvaluation != null &&
                            topEvaluation!.option == selected) ...[
                          if (topEvaluation!.strengths.isNotEmpty)
                            Text(
                              'Strengths: ${topEvaluation!.strengths.join(' · ')}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.slate,
                              ),
                            ),
                          if (topEvaluation!.tradeOffs.isNotEmpty)
                            Text(
                              'Trade-offs: ${topEvaluation!.tradeOffs.join(' · ')}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.payable,
                              ),
                            ),
                          if (topEvaluation!.budgetNote != null)
                            Text(
                              'Budget: ${topEvaluation!.budgetNote}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.slate,
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Radar header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Blind-Spot & Risk Radar (${flags.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              color: AppTheme.mutedText,
            ),
          ),
        ),
        const SizedBox(height: 8),
        if (flags.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline,
                    color: AppTheme.receivable,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'No major cognitive biases or blind spots flagged.',
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (var i = 0; i < flags.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            _BiasCard(flag: flags[i]),
          ],
        const SizedBox(height: 14),

        // Worst-case mitigation
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Worst-case mitigation plan',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 2),
                Text(
                  'Agar sabse bura scenario ho jaye, toh aapka backup plan kya hai?',
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: mitigationController,
                  maxLines: 3,
                  minLines: 2,
                  decoration: const InputDecoration(
                    hintText:
                        'e.g. 6 mahine ka emergency fund alag rakhunga aur 90 '
                        'days baad review karunga…',
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Status + optional check-in notification
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Decision status', style: theme.textTheme.titleSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final s in [
                      DecisionStatus.open,
                      DecisionStatus.decided,
                    ])
                      ChoiceChip(
                        label: Text(s.label),
                        selected: status == s,
                        onSelected: (_) => onStatusChanged(s),
                      ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Check-in reminder (optional)',
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(
                            reviewDueAt == null
                                ? 'Sends a push notification to review later (no alarm).'
                                : 'Review on ${DateFormat('EEE, dd MMM yyyy').format(reviewDueAt!)}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (reviewDueAt != null)
                      IconButton(
                        tooltip: 'Clear review date',
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: onClearReviewDate,
                      ),
                    OutlinedButton.icon(
                      onPressed: onPickReviewDate,
                      icon: const Icon(Icons.event_outlined, size: 16),
                      label: Text(reviewDueAt == null ? 'Set date' : 'Change'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _BiasCard extends StatelessWidget {
  const _BiasCard({required this.flag});

  final DecisionBlindSpot flag;

  @override
  Widget build(BuildContext context) {
    final (color, bg, icon) = switch (flag.severity) {
      BiasSeverity.high => (
        AppTheme.payable,
        AppTheme.payableBg,
        Icons.warning_amber_rounded,
      ),
      BiasSeverity.medium => (
        const Color(0xFF9A6700),
        AppTheme.goldContainer,
        Icons.visibility_outlined,
      ),
      BiasSeverity.low => (
        AppTheme.accentBlue,
        AppTheme.accentBlueBg,
        Icons.lightbulb_outline_rounded,
      ),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                StatusPill(
                  label: flag.severity.label,
                  icon: icon,
                  color: color,
                  backgroundColor: bg,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    flag.title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            if (flag.subtitle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                flag.subtitle,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: AppTheme.slate,
                ),
              ),
            ],
            if (flag.explanation.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                flag.explanation,
                style: const TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
            if (flag.mitigationPrompt.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.offWhite,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Ask yourself: ${flag.mitigationPrompt}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.slate,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
