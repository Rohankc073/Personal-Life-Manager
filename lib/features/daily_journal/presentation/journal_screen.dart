import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/voice/voice_queue.dart';
import '../../../shared/widgets/capture_sheet.dart';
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

    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Daily Journal'),
          actions: [
            IconButton(
              tooltip: 'Write reflection',
              icon: const Icon(Icons.edit_note_outlined),
              onPressed: () => showJournalEntrySheet(
                context,
                entryDate: ref.read(selectedJournalDayProvider),
              ),
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Timeline', icon: Icon(Icons.timeline_outlined)),
              Tab(text: 'Next Day', icon: Icon(Icons.checklist_outlined)),
              Tab(text: 'Insights', icon: Icon(Icons.insights_outlined)),
            ],
          ),
        ),
        body: Column(
          children: [
            if (pending > 0)
              ListTile(
                dense: true,
                leading: const Icon(Icons.lock_clock),
                title: Text(
                  '$pending encrypted voice note${pending == 1 ? '' : 's'} queued',
                ),
                subtitle: const Text('Waiting for offline speech model.'),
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

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Previous day',
                icon: const Icon(Icons.chevron_left),
                onPressed: dayNotifier.previousDay,
              ),
              Expanded(
                child: InkWell(
                  onTap: () async {
                    final now = DateTime.now();
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: selectedDay,
                      firstDate: DateTime(now.year - 3),
                      lastDate: DateTime(now.year + 1),
                    );
                    if (picked != null) dayNotifier.setDay(picked);
                  },
                  child: Center(
                    child: Text(
                      DateFormat('EEE, dd MMM yyyy').format(selectedDay),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next day',
                icon: const Icon(Icons.chevron_right),
                onPressed: dayNotifier.nextDay,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                onPressed: () => showCaptureSheet(context),
                icon: const Icon(Icons.mic),
                label: const Text('Speak your day'),
              ),
              OutlinedButton.icon(
                onPressed: () =>
                    showJournalEntrySheet(context, entryDate: selectedDay),
                icon: const Icon(Icons.edit_outlined),
                label: const Text('Write / add'),
              ),
            ],
          ),
        ),
        Expanded(
          child: itemsAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Timeline error: $e')),
            data: (items) => items.isEmpty
                ? const Center(
                    child: Text(
                      'Nothing logged for this day yet. Speak or write!',
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                    itemCount: items.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, index) => _TimelineCard(
                      item: items[index],
                      selectedDay: selectedDay,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _TimelineCard extends ConsumerWidget {
  const _TimelineCard({required this.item, required this.selectedDay});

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
    final timeStr = DateFormat('hh:mm a').format(item.timestamp);
    final (icon, color, badge) = switch (item.type) {
      TimelineItemType.journal => (
        Icons.menu_book_outlined,
        Theme.of(context).colorScheme.primary,
        'Journal',
      ),
      TimelineItemType.expense => (
        Icons.currency_rupee,
        Colors.teal.shade700,
        'Ledger',
      ),
      TimelineItemType.bill => (
        Icons.receipt_long_outlined,
        Colors.indigo,
        'Vault Bill',
      ),
      TimelineItemType.decision => (
        Icons.balance_outlined,
        Colors.deepPurple,
        'Decision',
      ),
      TimelineItemType.todo => (
        Icons.check_circle_outline,
        item.isCompleted == true
            ? Colors.green.shade700
            : Colors.orange.shade800,
        'Plan',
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
                Icon(icon, size: 18, color: color),
                const SizedBox(width: 6),
                Text(
                  badge,
                  style: TextStyle(fontWeight: FontWeight.w700, color: color),
                ),
                const Spacer(),
                Text(timeStr, style: Theme.of(context).textTheme.bodySmall),
                if (item.type == TimelineItemType.journal) ...[
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Edit day card',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: () => showJournalEntrySheet(
                      context,
                      entryDate: selectedDay,
                      existing: item,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: 'Delete day card',
                    icon: const Icon(Icons.delete_outline, size: 18),
                    onPressed: () => _confirmDelete(context, ref),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 6),
            Text(item.title, style: Theme.of(context).textTheme.bodyLarge),
            if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                item.subtitle!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (item.mood != null || item.energyScore != null) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (item.mood != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      avatar: Icon(
                        item.mood!.icon,
                        size: 15,
                        color: item.mood!.color,
                      ),
                      label: Text(item.mood!.label),
                    ),
                  if (item.energyScore != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      label: Text('Energy ${item.energyScore}/5'),
                    ),
                ],
              ),
            ],
            if (item.events.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Events: ${item.events.join(' · ')}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            if (item.goodDeeds.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Wins: ${item.goodDeeds.join(' · ')}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Colors.green.shade800,
                ),
              ),
            ],
            if (item.nextDayPlan.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Tomorrow: ${item.nextDayPlan.join(' · ')}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NextDayPlannerTab extends ConsumerWidget {
  const _NextDayPlannerTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(journalTasksProvider);
    final reminderService = ref.read(reminderServiceProvider);
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day);

    return tasksAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Planner error: $e')),
      data: (tasks) {
        if (tasks.isEmpty) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No next-day plans yet.\nMention "kal ..." or "tomorrow ..." '
                'in your journal reflection to create To-Do cards automatically.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          itemCount: tasks.length,
          separatorBuilder: (_, _) => const SizedBox(height: 6),
          itemBuilder: (context, index) {
            final task = tasks[index];
            final due = task.dueAt.toLocal();
            final carriedOver = !task.isCompleted && due.isBefore(todayStart);
            return Card(
              child: ListTile(
                leading: Checkbox(
                  value: task.isCompleted,
                  onChanged: (value) async {
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    try {
                      await reminderService.setCompleted(
                        task.id,
                        value ?? false,
                      );
                    } catch (_) {
                      messenger?.showSnackBar(
                        const SnackBar(
                          content: Text('Could not update plan status.'),
                        ),
                      );
                    }
                  },
                ),
                title: Text(
                  task.title,
                  style: task.isCompleted
                      ? const TextStyle(decoration: TextDecoration.lineThrough)
                      : null,
                ),
                subtitle: Text(
                  '${DateFormat('EEE, dd MMM · hh:mm a').format(due)}'
                  '${carriedOver ? ' · Carried over' : ''}',
                  style: carriedOver
                      ? TextStyle(color: Theme.of(context).colorScheme.error)
                      : null,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Set in Clock app',
                      icon: const Icon(Icons.alarm_add_outlined),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        final res = await reminderService.openInClockApp(task);
                        messenger?.showSnackBar(
                          SnackBar(
                            content: Text(
                              res.ok
                                  ? 'Opened Clock alarm for ${task.title}.'
                                  : (res.reason ?? 'Could not open Clock app.'),
                            ),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      tooltip: 'Delete plan',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.maybeOf(context);
                        try {
                          await reminderService.delete(task.id);
                        } catch (_) {
                          messenger?.showSnackBar(
                            const SnackBar(
                              content: Text('Could not delete plan.'),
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
        );
      },
    );
  }
}
