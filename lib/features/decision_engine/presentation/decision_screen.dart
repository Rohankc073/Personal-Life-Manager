import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
import '../data/decision_repository.dart';
import '../data/decision_service.dart';
import '../domain/decision_models.dart';
import 'decision_flow_screen.dart';

class DecisionScreen extends ConsumerStatefulWidget {
  const DecisionScreen({super.key});

  @override
  ConsumerState<DecisionScreen> createState() => _DecisionScreenState();
}

class _DecisionScreenState extends ConsumerState<DecisionScreen> {
  DecisionStatus? _filter;

  void _openFlow([DecisionDraft? draft]) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => DecisionFlowScreen(initialDraft: draft),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final decisionsAsync = ref.watch(decisionsProvider);
    final hasAny = decisionsAsync.value?.isNotEmpty ?? false;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Faisla'),
        actions: [
          IconButton(
            tooltip: 'Delete all decisions',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: !hasAny
                ? null
                : () async {
                    final confirmed = await showDeleteConfirmDialog(
                      context,
                      title: 'Delete all decisions?',
                      message:
                          'This deletes every saved Faisla and cancels their '
                          'review reminders.',
                      confirmLabel: 'Delete all',
                    );
                    if (!confirmed || !context.mounted) return;
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    try {
                      await ref
                          .read(decisionServiceProvider)
                          .deleteAllDecisions();
                      messenger?.showSnackBar(
                        const SnackBar(content: Text('All decisions deleted.')),
                      );
                    } catch (_) {
                      messenger?.showSnackBar(
                        const SnackBar(
                          content: Text('Could not delete decisions.'),
                        ),
                      );
                    }
                  },
          ),
        ],
      ),
      body: decisionsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Decision error: $e')),
        data: (rows) {
          final filtered = _filter == null
              ? rows
              : rows.where((r) => DecisionStatus.fromRaw(r.status) == _filter).toList();

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              // Primary CTA + filter row
              FilledButton.icon(
                onPressed: () => _openFlow(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('New Faisla'),
              ),
              if (rows.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text('All (${rows.length})'),
                      selected: _filter == null,
                      onSelected: (_) => setState(() => _filter = null),
                    ),
                    ChoiceChip(
                      label: const Text('Open'),
                      selected: _filter == DecisionStatus.open,
                      onSelected: (_) =>
                          setState(() => _filter = DecisionStatus.open),
                    ),
                    ChoiceChip(
                      label: const Text('Decided'),
                      selected: _filter == DecisionStatus.decided,
                      onSelected: (_) =>
                          setState(() => _filter = DecisionStatus.decided),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 14),
              if (rows.isEmpty)
                const EmptyStateView(
                  icon: Icons.balance_rounded,
                  title: 'No decisions yet',
                  subtitle:
                      'Tap "New Faisla" above or "Speak anything" below to '
                      'weigh a choice with sliders, 10-10-10 horizon, and '
                      'blind-spot checks.',
                )
              else if (filtered.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'No ${_filter?.label.toLowerCase() ?? ''} decisions.',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                )
              else
                for (var i = 0; i < filtered.length; i++) ...[
                  if (i > 0) const SizedBox(height: 10),
                  _DecisionCard(
                    row: filtered[i],
                    onOpen: () =>
                        _openFlow(DecisionRepository.toDraft(filtered[i])),
                    onDelete: () async {
                      final confirmed = await showDeleteConfirmDialog(
                        context,
                        title: 'Delete "${filtered[i].title}"?',
                        message:
                            'This removes the decision and cancels any linked '
                            'check-in reminder.',
                        confirmLabel: 'Delete',
                      );
                      if (!confirmed || !context.mounted) return;
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      try {
                        await ref
                            .read(decisionServiceProvider)
                            .deleteDecision(filtered[i].id);
                      } catch (_) {
                        messenger?.showSnackBar(
                          const SnackBar(
                            content: Text('Could not delete decision.'),
                          ),
                        );
                      }
                    },
                  ),
                ],
            ],
          );
        },
      ),
    );
  }
}

class _DecisionCard extends StatelessWidget {
  const _DecisionCard({
    required this.row,
    required this.onOpen,
    required this.onDelete,
  });

  final Decision row;
  final VoidCallback onOpen;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final draft = DecisionRepository.toDraft(row);
    final ranked = draft.rankedOptions();
    final winner = draft.chosenOption != null
        ? draft.chosenOption!
        : (ranked.isNotEmpty
              ? '${ranked.first.option} (${ranked.first.score.toStringAsFixed(1)}/10)'
              : null);
    final isDecided = draft.status == DecisionStatus.decided;
    final highRisks = draft.blindSpots
        .where((b) => b.severity == BiasSeverity.high)
        .length;
    final theme = Theme.of(context);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        StatusPill(
                          label: draft.status.label,
                          color: isDecided
                              ? AppTheme.receivable
                              : AppTheme.accentPurple,
                          backgroundColor: isDecided
                              ? AppTheme.receivableBg
                              : AppTheme.accentPurpleBg,
                        ),
                        if (highRisks > 0)
                          StatusPill(
                            label: '$highRisks high risk',
                            icon: Icons.warning_amber_rounded,
                            color: AppTheme.payable,
                            backgroundColor: AppTheme.payableBg,
                          )
                        else if (draft.blindSpots.isNotEmpty)
                          StatusPill(
                            label: '${draft.blindSpots.length} checks',
                            color: const Color(0xFF9A6700),
                            backgroundColor: AppTheme.goldContainer,
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      draft.title,
                      style: theme.textTheme.titleMedium,
                    ),
                    if (winner != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '${isDecided ? 'Selected' : 'Stronger fit'}: $winner',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.receivable,
                        ),
                      ),
                    ] else if (draft.dilemmaText.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        draft.dilemmaText,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                    const SizedBox(height: 6),
                    Text(
                      [
                        DateFormat('dd MMM yyyy').format(row.updatedAt.toLocal()),
                        if (draft.options.isNotEmpty)
                          '${draft.options.length} options',
                        if (draft.reviewDueAt != null)
                          'Review ${DateFormat('dd MMM').format(draft.reviewDueAt!)}',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Delete ${draft.title}',
                icon: const Icon(
                  Icons.delete_outline,
                  size: 19,
                  color: AppTheme.mutedText,
                ),
                onPressed: onDelete,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
