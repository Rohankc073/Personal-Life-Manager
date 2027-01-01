import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/intent_fallback.dart';
import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_service.dart';
import '../../reminders/data/reminder_repository.dart';
import '../domain/journal_extractor.dart';
import '../domain/journal_models.dart';
import 'journal_repository.dart';

/// Bridges [QwenIntentFallback] into the pluggable [JournalLlmExtractor] seam.
/// To test another model later, swap this implementation in one place.
class QwenJournalLlmExtractor implements JournalLlmExtractor {
  const QwenJournalLlmExtractor(this._fallback);

  final QwenIntentFallback _fallback;

  @override
  Future<JournalExtraction?> extract(String transcript) =>
      _fallback.parseJournal(transcript).timeout(const Duration(seconds: 60));
}

/// Orchestrates atomic same-day journal merging, To-Do reconciliation, and
/// best-effort local morning notification scheduling.
class JournalService {
  JournalService(
    this._journalRepo,
    this._notifications,
    this._extractor,
  );

  final JournalRepository _journalRepo;
  final NotificationService _notifications;
  final JournalExtractor _extractor;

  JournalExtractor get extractor => _extractor;

  /// Saves (or merges into the same day's card) atomically inside one DB
  /// transaction, then reconciles OS push notifications best-effort.
  /// Journal to-dos always use normal push notifications (`isAlarm: false`),
  /// never alarms.
  Future<({String journalId, bool wasMerged, int addedTodos, int removedTodos})>
  saveWithNextDayPlans({
    required JournalExtraction extraction,
    String? audioPath,
    DateTime? entryDate,
    bool scheduleMorningNotification = true,
    TimeOfDay morningTime = const TimeOfDay(hour: 8, minute: 0),
    bool replaceExisting = false,
  }) async {
    final baseDate = (entryDate ?? DateTime.now()).toLocal();
    final tomorrow = DateTime(
      baseDate.year,
      baseDate.month,
      baseDate.day,
      morningTime.hour,
      morningTime.minute,
    ).add(const Duration(days: 1));

    final result = await _journalRepo.upsertDayWithPlans(
      extraction,
      audioPath: audioPath,
      entryDate: baseDate,
      planDueAt: tomorrow,
      replaceExisting: replaceExisting,
    );

    // Cancel scheduled notifications for removed/superseded plans.
    for (final task in result.removedTasks) {
      await _cancelSafe(task);
    }

    // Schedule normal push notifications (never alarms) for newly added plans.
    if (scheduleMorningNotification) {
      for (final task in result.addedTasks) {
        await _scheduleSafe(task);
      }
    }

    return (
      journalId: result.journalId,
      wasMerged: result.wasMerged,
      addedTodos: result.addedTasks.length,
      removedTodos: result.removedTasks.length,
    );
  }

  /// Soft-deletes a day's journal entry + all linked next-day To-Dos and
  /// cancels their scheduled notifications.
  Future<void> deleteJournal(String journalId) async {
    final removedTasks = await _journalRepo.deleteWithLinkedTasks(journalId);
    for (final task in removedTasks) {
      await _cancelSafe(task);
    }
  }

  /// Soft-deletes every journal entry and all linked next-day To-Dos, and
  /// cancels their scheduled notifications.
  Future<void> deleteAllJournals() async {
    final removedTasks = await _journalRepo.deleteAllWithLinkedTasks();
    for (final task in removedTasks) {
      await _cancelSafe(task);
    }
  }

  Future<void> _scheduleSafe(TasksReminder task) async {
    final alarmId = task.alarmId ?? reminderAlarmId(task.id);
    final when = task.dueAt.toLocal();
    if (!when.isAfter(DateTime.now())) return;
    try {
      await _notifications.schedule(
        alarmId,
        task.title,
        when,
        isAlarm: false,
      );
    } catch (_) {
      // Data is already committed atomically; ignore OS scheduling refusal.
    }
  }

  Future<void> _cancelSafe(TasksReminder task) async {
    final alarmId = task.alarmId ?? reminderAlarmId(task.id);
    try {
      await _notifications.cancel(alarmId);
    } catch (_) {
      // Best-effort cancellation.
    }
  }
}

final journalExtractorProvider = Provider<JournalExtractor>(
  (ref) => JournalExtractor(
    llmExtractor: QwenJournalLlmExtractor(ref.watch(qwenIntentFallbackProvider)),
  ),
);

final journalServiceProvider = Provider<JournalService>(
  (ref) => JournalService(
    ref.watch(journalRepositoryProvider),
    ref.watch(notificationServiceProvider),
    ref.watch(journalExtractorProvider),
  ),
);
