import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/database/app_database.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/app_components.dart';
import '../data/reminder_repository.dart';
import '../data/reminder_service.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(remindersProvider);
    final service = ref.read(reminderServiceProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reminders & To-Do'),
        actions: [
          IconButton(
            tooltip: 'Delete all reminders',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: (reminders.value?.isEmpty ?? true)
                ? null
                : () async {
                    final confirmed = await showDeleteConfirmDialog(
                      context,
                      title: 'Delete all reminders & to-dos?',
                      message:
                          'This deletes every reminder, alarm, and to-do and '
                          'cancels all scheduled notifications.',
                      confirmLabel: 'Delete all',
                    );
                    if (!confirmed || !context.mounted) return;
                    final messenger = ScaffoldMessenger.maybeOf(context);
                    try {
                      await service.deleteAll();
                      messenger?.showSnackBar(
                        const SnackBar(
                          content: Text('All reminders & to-dos deleted.'),
                        ),
                      );
                    } catch (_) {
                      messenger?.showSnackBar(
                        const SnackBar(
                          content: Text('Could not delete all reminders.'),
                        ),
                      );
                    }
                  },
          ),
        ],
      ),
      body: reminders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Reminder error: $e')),
        data: (items) {
          if (items.isEmpty) {
            return const EmptyStateView(
              icon: Icons.checklist_rounded,
              title: 'Nothing on your list yet',
              subtitle:
                  'Tap "Speak anything" below and say something like '
                  '"Kal subah 8 baje doodh lana hai".',
            );
          }

          final completed = items.where((r) => r.isCompleted).length;
          final active = items.length - completed;
          final progress = items.isEmpty ? 0.0 : completed / items.length;
          final todayStart = DateTime(
            DateTime.now().year,
            DateTime.now().month,
            DateTime.now().day,
          );

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              // Compact summary bar
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            '$active active',
                            style: theme.textTheme.titleMedium,
                          ),
                          const Spacer(),
                          Text(
                            '$completed of ${items.length} done',
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(999),
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 7,
                          backgroundColor: AppTheme.border,
                          valueColor: const AlwaysStoppedAnimation(
                            AppTheme.receivable,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // One unified bullet-point list card
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.format_list_bulleted_rounded,
                            size: 18,
                            color: AppTheme.slate,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'All Tasks & Alarms',
                            style: theme.textTheme.titleSmall,
                          ),
                        ],
                      ),
                    ),
                    const Divider(),
                    for (var i = 0; i < items.length; i++) ...[
                      if (i > 0) const Divider(indent: 52),
                      _BulletReminderRow(
                        reminder: items[i],
                        todayStart: todayStart,
                        onToggle: (done) async {
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          try {
                            await service.setCompleted(items[i].id, done);
                          } catch (_) {
                            messenger?.showSnackBar(
                              const SnackBar(
                                content: Text('Could not update reminder.'),
                              ),
                            );
                          }
                        },
                        onDelete: () async {
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          try {
                            await service.delete(items[i].id);
                          } catch (_) {
                            messenger?.showSnackBar(
                              const SnackBar(
                                content: Text('Could not delete reminder.'),
                              ),
                            );
                          }
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _BulletReminderRow extends StatelessWidget {
  const _BulletReminderRow({
    required this.reminder,
    required this.todayStart,
    required this.onToggle,
    required this.onDelete,
  });

  final TasksReminder reminder;
  final DateTime todayStart;
  final ValueChanged<bool> onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final due = reminder.dueAt.toLocal();
    final isJournal = reminder.sourceType == 'journal';
    final overdue = !reminder.isCompleted && due.isBefore(todayStart);

    return InkWell(
      onTap: () => onToggle(!reminder.isCompleted),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              checked: reminder.isCompleted,
              label: 'Mark ${reminder.title} done',
              child: Padding(
                padding: const EdgeInsets.only(top: 2, right: 10, left: 4),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: reminder.isCompleted
                        ? AppTheme.receivable
                        : Colors.transparent,
                    border: Border.all(
                      color: reminder.isCompleted
                          ? AppTheme.receivable
                          : (overdue ? AppTheme.payable : AppTheme.slate),
                      width: 2,
                    ),
                  ),
                  child: reminder.isCompleted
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
                              color: overdue
                                  ? AppTheme.payable
                                  : AppTheme.slate.withValues(alpha: 0.45),
                            ),
                          ),
                        ),
                ),
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    reminder.title,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: reminder.isCompleted
                          ? AppTheme.mutedText
                          : AppTheme.slate,
                      decoration: reminder.isCompleted
                          ? TextDecoration.lineThrough
                          : null,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        DateFormat('EEE, dd MMM · hh:mm a').format(due),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: overdue
                              ? AppTheme.payable
                              : AppTheme.mutedText,
                          fontWeight: overdue
                              ? FontWeight.w600
                              : FontWeight.w500,
                        ),
                      ),
                      StatusPill(
                        label: isJournal ? 'Notification' : 'Alarm',
                        icon: isJournal
                            ? Icons.notifications_outlined
                            : Icons.alarm_rounded,
                        color: isJournal
                            ? AppTheme.accentBlue
                            : AppTheme.slate,
                        backgroundColor: isJournal
                            ? AppTheme.accentBlueBg
                            : AppTheme.goldContainer,
                      ),
                      if (reminder.repeatRule != null &&
                          reminder.repeatRule != 'none')
                        StatusPill(
                          label: reminder.repeatRule!,
                          color: AppTheme.mutedText,
                          backgroundColor: AppTheme.offWhite,
                        ),
                      if (overdue)
                        const StatusPill(
                          label: 'Overdue',
                          color: AppTheme.payable,
                          backgroundColor: AppTheme.payableBg,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Delete reminder',
              icon: const Icon(
                Icons.close_rounded,
                size: 18,
                color: AppTheme.mutedText,
              ),
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
