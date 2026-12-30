import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/capture_sheet.dart';
import '../data/reminder_repository.dart';
import '../data/reminder_service.dart';

class RemindersScreen extends ConsumerWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminders = ref.watch(remindersProvider);
    final service = ref.read(reminderServiceProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Say a reminder',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Example: kal subah 8 baje doodh lana hai. '
                      'The alarm is set on this phone.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => showCaptureSheet(context),
                      icon: const Icon(Icons.mic),
                      label: const Text('Speak a reminder'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: reminders.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Reminder error: $e')),
              data: (items) => items.isEmpty
                  ? const Center(child: Text('No reminders yet. Tap the mic.'))
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final reminder = items[index];
                        final due = reminder.dueAt.toLocal();
                        return ListTile(
                          leading: Checkbox(
                            value: reminder.isCompleted,
                            onChanged: (value) async {
                              final ok = value ?? false;
                              try {
                                await service.setCompleted(reminder.id, ok);
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not update reminder.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                          title: Text(
                            reminder.title,
                            style: reminder.isCompleted
                                ? const TextStyle(
                                    decoration: TextDecoration.lineThrough,
                                  )
                                : null,
                          ),
                          subtitle: Text(
                            '${_formatDue(due)}'
                            '${reminder.repeatRule == null ? '' : ' · ${reminder.repeatRule}'}',
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Set in Clock app',
                                icon: const Icon(Icons.alarm_add_outlined),
                                onPressed: () async {
                                  final messenger = ScaffoldMessenger.maybeOf(
                                    context,
                                  );
                                  final res = await service.openInClockApp(
                                    reminder,
                                  );
                                  messenger?.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        res.ok
                                            ? 'Opened Clock alarm for ${reminder.title}.'
                                            : (res.reason ??
                                                  'Could not open Clock app.'),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              IconButton(
                                tooltip: 'Delete reminder',
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () async {
                                  try {
                                    await service.delete(reminder.id);
                                  } catch (_) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Could not delete reminder.',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  static String _formatDue(DateTime due) {
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(due.day)}/${two(due.month)}/${due.year} '
        '${two(due.hour)}:${two(due.minute)}';
  }
}
