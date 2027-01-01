import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/voice/voice_queue.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
import '../../ledger_khata/data/ledger_repository.dart';
import '../../reminders/data/reminder_service.dart';
import '../data/journal_repository.dart';
import '../data/journal_service.dart';
import '../domain/journal_models.dart';
import 'journal_entry_sheet.dart';
import 'journal_insights_tab.dart';

class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref.watch(voiceQueueCountProvider).asData?.value ?? 0;
    final hasAnyJournal =
        ref.watch(journalEntriesProvider).value?.isNotEmpty ?? false;

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Daily Journal'),
          actions: [
            IconButton(
              tooltip: 'Write reflection',
              icon: const Icon(Icons.edit_note_rounded),
              onPressed: () => showJournalEntrySheet(
                context,
                entryDate: ref.read(selectedJournalDayProvider),
              ),
            ),
            IconButton(
              tooltip: 'Delete all journals',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: !hasAnyJournal
                  ? null
                  : () async {
                      final confirmed = await showDeleteConfirmDialog(
                        context,
                        title: 'Delete all journals?',
                        message:
                            'This deletes every journal reflection and all '
                            'linked next-day to-dos, and cancels their '
                            'notifications.',
                        confirmLabel: 'Delete all',
                      );
                      if (!confirmed || !context.mounted) return;
                      final messenger = ScaffoldMessenger.maybeOf(context);
                      try {
                        await ref
                            .read(journalServiceProvider)
                            .deleteAllJournals();
                        messenger?.showSnackBar(
                          const SnackBar(
                            content: Text('All journals deleted.'),
                          ),
                        );
                      } catch (_) {
                        messenger?.showSnackBar(
                          const SnackBar(
                            content: Text('Could not delete all journals.'),
                          ),
                        );
                      }
                    },
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Timeline'),
              Tab(text: 'Next Day'),
              Tab(text: 'Insights'),
            ],
          ),
        ),
        body: Column(
          children: [
            if (pending > 0)
              Container(
                margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.goldContainer,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  border: Border.all(
                    color: AppTheme.gold.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.lock_clock,
                      size: 18,
                      color: AppTheme.slate,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '$pending encrypted voice note'
                        '${pending == 1 ? '' : 's'} waiting for speech model.',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            const Expanded(
              child: TabBarView(
                children: [
                  _TimelineTab(),
                  _NextDayPlannerTab(),
                  JournalInsightsTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TimelineTab extends ConsumerWidget {
  const _TimelineTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selectedDay = ref.watch(selectedJournalDayProvider);
    final dayNotifier = ref.read(selectedJournalDayProvider.notifier);
    final itemsAsync = ref.watch(unifiedTimelineProvider);
    final now = DateTime.now();
    final isToday = selectedDay.year == now.year &&
        selectedDay.month == now.month &&
        selectedDay.day == now.day;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Previous day',
                    icon: const Icon(Icons.chevron_left_rounded),
                    onPressed: dayNotifier.previousDay,
                  ),
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: selectedDay,
                          firstDate: DateTime(now.year - 3),
                          lastDate: DateTime(now.year + 1),
                        );
                        if (picked != null) dayNotifier.setDay(picked);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              DateFormat('EEE, dd MMM yyyy')
                                  .format(selectedDay),
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            if (!isToday) ...[
                              const SizedBox(width: 8),
                              GestureDetector(
                                onTap: () => dayNotifier.setDay(now),
                                child: const StatusPill(
                                  label: 'Today',
                                  color: AppTheme.slate,
                                  backgroundColor: AppTheme.goldContainer,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next day',
                    icon: const Icon(Icons.chevron_right_rounded),
                    onPressed: dayNotifier.nextDay,
                  ),
                ],
              ),
            ),
          ),
        ),
        Expanded(
          child: itemsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Timeline error: $e')),
            data: (items) {
              if (items.isEmpty) {
                return EmptyStateView(
                  icon: Icons.menu_book_outlined,
                  title: 'Nothing logged for this day yet',
                  subtitle:
                      'Tap "Speak anything" below to record your day, '
                      'or write a reflection.',
                  action: OutlinedButton.icon(
                    onPressed: () =>
                        showJournalEntrySheet(context, entryDate: selectedDay),
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Write reflection'),
                  ),
                );
              }

              final journals = items
                  .where((i) => i.type == TimelineItemType.journal)
                  .toList();
              final others = items
                  .where((i) => i.type != TimelineItemType.journal)
                  .toList();

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  for (final journal in journals) ...[
                    _JournalHeroCard(
                      item: journal,
                      selectedDay: selectedDay,
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (others.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                      child: Text(
                        'Day Activity (${others.length})',
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ),
                    Card(
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          for (var i = 0; i < others.length; i++) ...[
                            if (i > 0) const Divider(indent: 58),
                            _ActivityRow(item: others[i]),
                          ],
                        ],
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _JournalHeroCard extends ConsumerWidget {
  const _JournalHeroCard({
    required this.item,
    required this.selectedDay,
  });

  final TimelineItem item;
  final DateTime selectedDay;

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref) async {
    final id = item.rawId;
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete day reflection?'),
        content: const Text(
          'This removes the journal card and its linked next-day to-dos.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await ref.read(journalServiceProvider).deleteJournal(id);
      messenger?.showSnackBar(
        const SnackBar(content: Text('Journal card deleted.')),
      );
    } catch (_) {
      messenger?.showSnackBar(
        const SnackBar(content: Text('Could not delete journal card.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final timeStr = DateFormat('hh:mm a').format(item.timestamp);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const StatusPill(
                  label: 'Journal',
                  icon: Icons.menu_book_rounded,
                  color: AppTheme.slate,
                  backgroundColor: AppTheme.goldContainer,
                ),
                const SizedBox(width: 8),
                Text(timeStr, style: theme.textTheme.bodySmall),
                const Spacer(),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Edit day card',
                  icon: const Icon(Icons.edit_outlined, size: 19),
                  onPressed: () => showJournalEntrySheet(
                    context,
                    entryDate: selectedDay,
                    existing: item,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Delete day card',
                  icon: const Icon(
                    Icons.delete_outline,
                    size: 19,
                    color: AppTheme.mutedText,
                  ),
                  onPressed: () => _confirmDelete(context, ref),
                ),
              ],
            ),
            if (item.mood != null || item.energyScore != null) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (item.mood != null)
                    StatusPill(
                      label: item.mood!.label,
                      icon: item.mood!.icon,
                      color: item.mood!.color,
                      backgroundColor: item.mood!.color.withValues(alpha: 0.12),
                    ),
                  if (item.energyScore != null)
                    _EnergyDots(score: item.energyScore!),
                ],
              ),
            ],
            const SizedBox(height: 12),
            Text(
              item.title,
              style: theme.textTheme.bodyLarge?.copyWith(height: 1.5),
            ),
            if (item.events.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 10),
              _BulletSection(
                label: 'Events',
                items: item.events,
                dotColor: AppTheme.slate,
              ),
            ],
            if (item.goodDeeds.isNotEmpty) ...[
              const SizedBox(height: 10),
              _BulletSection(
                label: 'Good deeds & wins',
                items: item.goodDeeds,
                dotColor: AppTheme.receivable,
              ),
            ],
            if (item.nextDayPlan.isNotEmpty) ...[
              const SizedBox(height: 10),
              _BulletSection(
                label: 'Tomorrow\'s plan',
                items: item.nextDayPlan,
                dotColor: AppTheme.gold,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EnergyDots extends StatelessWidget {
  const _EnergyDots({required this.score});

  final int score;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Energy',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(width: 6),
        for (var i = 1; i <= 5; i++)
          Container(
            width: 8,
            height: 8,
            margin: const EdgeInsets.only(right: 3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i <= score ? AppTheme.gold : AppTheme.border,
            ),
          ),
        const SizedBox(width: 2),
        Text(
          '$score/5',
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _BulletSection extends StatelessWidget {
  const _BulletSection({
    required this.label,
    required this.items,
    required this.dotColor,
  });

  final String label;
  final List<String> items;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.7,
            color: dotColor,
          ),
        ),
        const SizedBox(height: 5),
        for (final entry in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 8),
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    entry,
                    style: const TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ActivityRow extends ConsumerWidget {
  const _ActivityRow({required this.item});

  final TimelineItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timeStr = DateFormat('hh:mm a').format(item.timestamp);
    final (icon, color, bg, badge) = switch (item.type) {
      TimelineItemType.expense => (
        Icons.currency_rupee_rounded,
        AppTheme.receivable,
        AppTheme.receivableBg,
        'Khata',
      ),
      TimelineItemType.bill => (
        Icons.receipt_long_outlined,
        AppTheme.accentBlue,
        AppTheme.accentBlueBg,
        'Vault Bill',
      ),
      TimelineItemType.decision => (
        Icons.balance_outlined,
        AppTheme.accentPurple,
        AppTheme.accentPurpleBg,
        'Faisla',
      ),
      TimelineItemType.todo => (
        item.isCompleted == true
            ? Icons.check_circle_rounded
            : Icons.radio_button_unchecked_rounded,
        item.isCompleted == true ? AppTheme.receivable : AppTheme.gold,
        item.isCompleted == true
            ? AppTheme.receivableBg
            : AppTheme.goldContainer,
        'Plan',
      ),
      TimelineItemType.journal => (
        Icons.menu_book_outlined,
        AppTheme.slate,
        AppTheme.goldContainer,
        'Journal',
      ),
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 17, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    decoration: item.isCompleted == true
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    item.subtitle!,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusPill(label: badge, color: color, backgroundColor: bg),
              const SizedBox(height: 4),
              Text(timeStr, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          if (item.rawId != null &&
              (item.type == TimelineItemType.expense ||
                  item.type == TimelineItemType.todo))
            IconButton(
              visualDensity: VisualDensity.compact,
              tooltip: 'Delete item',
              icon: const Icon(
                Icons.close_rounded,
                size: 17,
                color: AppTheme.mutedText,
              ),
              onPressed: () async {
                final messenger = ScaffoldMessenger.maybeOf(context);
                try {
                  if (item.type == TimelineItemType.expense) {
                    await ref
                        .read(ledgerRepositoryProvider)
                        .deleteEntry(item.rawId!);
                  } else {
                    await ref.read(reminderServiceProvider).delete(item.rawId!);
                  }
                } catch (_) {
                  messenger?.showSnackBar(
                    const SnackBar(content: Text('Could not delete item.')),
                  );
                }
              },
            ),
        ],
      ),
    );
  }
}

/// One unified bullet-point list card for all journal-generated next-day plans.
class _NextDayPlannerTab extends ConsumerWidget {
  const _NextDayPlannerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(journalTasksProvider);
    final reminderService = ref.read(reminderServiceProvider);
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);
    final theme = Theme.of(context);

    return tasksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Planner error: $e')),
      data: (tasks) {
        if (tasks.isEmpty) {
          return const EmptyStateView(
            icon: Icons.checklist_rounded,
            title: 'No next-day plans yet.',
            subtitle:
                'Mention "kal ..." or "tomorrow ..." in your journal '
                'reflection to add bullet-point To-Dos automatically.',
          );
        }

        final doneCount = tasks.where((t) => t.isCompleted).length;
        final progress = tasks.isEmpty ? 0.0 : doneCount / tasks.length;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.format_list_bulleted_rounded,
                              size: 20,
                              color: AppTheme.slate,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Next-Day To-Do List',
                              style: theme.textTheme.titleMedium,
                            ),
                            const Spacer(),
                            Text(
                              '$doneCount/${tasks.length}',
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: AppTheme.mutedText,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 6,
                            backgroundColor: AppTheme.border,
                            valueColor: const AlwaysStoppedAnimation(
                              AppTheme.receivable,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(),
                  for (var i = 0; i < tasks.length; i++) ...[
                    if (i > 0) const Divider(indent: 50),
                    Builder(
                      builder: (context) {
                        final task = tasks[i];
                        final due = task.dueAt.toLocal();
                        final carriedOver =
                            !task.isCompleted && due.isBefore(todayStart);

                        return InkWell(
                          onTap: () async {
                            final messenger =
                                ScaffoldMessenger.maybeOf(context);
                            try {
                              await reminderService.setCompleted(
                                task.id,
                                !task.isCompleted,
                              );
                            } catch (_) {
                              messenger?.showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Could not update plan status.',
                                  ),
                                ),
                              );
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(
                                    top: 2,
                                    right: 12,
                                  ),
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: task.isCompleted
                                          ? AppTheme.receivable
                                          : Colors.transparent,
                                      border: Border.all(
                                        color: task.isCompleted
                                            ? AppTheme.receivable
                                            : (carriedOver
                                                  ? AppTheme.payable
                                                  : AppTheme.slate),
                                        width: 2,
                                      ),
                                    ),
                                    child: task.isCompleted
                                        ? const Icon(
                                            Icons.check_rounded,
                                            size: 14,
                                            color: Colors.white,
                                          )
                                        : Center(
                                            child: Container(
                                              width: 5,
                                              height: 5,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: carriedOver
                                                    ? AppTheme.payable
                                                    : AppTheme.gold,
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        task.title,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: task.isCompleted
                                              ? AppTheme.mutedText
                                              : AppTheme.slate,
                                          decoration: task.isCompleted
                                              ? TextDecoration.lineThrough
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(height: 5),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            DateFormat(
                                              'EEE, dd MMM · hh:mm a',
                                            ).format(due),
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                                  color: carriedOver
                                                      ? AppTheme.payable
                                                      : AppTheme.mutedText,
                                                ),
                                          ),
                                          if (carriedOver)
                                            const StatusPill(
                                              label: 'Carried over',
                                              color: AppTheme.payable,
                                              backgroundColor:
                                                  AppTheme.payableBg,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Delete plan',
                                  icon: const Icon(
                                    Icons.close_rounded,
                                    size: 18,
                                    color: AppTheme.mutedText,
                                  ),
                                  onPressed: () async {
                                    final messenger =
                                        ScaffoldMessenger.maybeOf(context);
                                    try {
                                      await reminderService.delete(task.id);
                                    } catch (_) {
                                      messenger?.showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Could not delete plan.',
                                          ),
                                        ),
                                      );
                                    }
                                  },
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
