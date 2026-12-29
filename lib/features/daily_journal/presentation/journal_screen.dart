import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/voice/voice_queue.dart';
import '../../../shared/widgets/capture_sheet.dart';
import '../data/journal_repository.dart';

class JournalScreen extends ConsumerWidget {
  const JournalScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(journalEntriesProvider);
    final pending = ref.watch(voiceQueueCountProvider).asData?.value ?? 0;

    return Scaffold(
      appBar: AppBar(title: const Text('Daily Journal')),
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
                      'Say what happened today',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Speak in Hindi, Hinglish or English. Typing is optional.',
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: () => showCaptureSheet(context),
                      icon: const Icon(Icons.mic),
                      label: const Text('Speak your day'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (pending > 0)
            ListTile(
              leading: const Icon(Icons.lock_clock),
              title: Text(
                '$pending voice note${pending == 1 ? '' : 's'} waiting for an '
                'offline speech model.',
              ),
              subtitle: const Text(
                'The audio is encrypted on this phone until it can be transcribed.',
              ),
            ),
          Expanded(
            child: entries.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Journal error: $e')),
              data: (items) => items.isEmpty
                  ? const Center(
                      child: Text('No journal entries yet. Tap the mic.'),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                      itemCount: items.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final entry = items[index];
                        return ListTile(
                          leading: const Icon(Icons.notes),
                          title: Text(
                            entry.rawTranscript?.trim().isNotEmpty == true
                                ? entry.rawTranscript!.trim()
                                : 'Voice note waiting for transcription',
                          ),
                          subtitle: Text(entry.entryDate),
                        );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
