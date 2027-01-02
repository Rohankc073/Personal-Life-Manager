import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ai/intent_fallback.dart';
import '../../../core/ai/intent_router.dart';
import '../../../core/database/app_database.dart';
import '../../../core/notifications/notification_service.dart';
import '../../reminders/data/reminder_repository.dart';
import '../domain/decision_advisor.dart';
import '../domain/decision_models.dart';
import '../domain/decision_parser.dart';
import 'decision_repository.dart';

/// Bridges [QwenIntentFallback] into the pluggable [DecisionLlmParser] seam.
/// To test another model later (e.g., Qwen3-4B or cloud), swap here only.
class QwenDecisionLlmParser implements DecisionLlmParser {
  const QwenDecisionLlmParser(this._fallback);

  final QwenIntentFallback _fallback;

  @override
  Future<ParsedDecisionIntake?> parse(String dilemma) async {
    final json = await _fallback
        .generateJson(IntentType.decision, dilemma)
        .timeout(const Duration(seconds: 60));
    if (json == null) return null;

    List<String> listOf(Object? raw) {
      if (raw is List) {
        return [
          for (final item in raw)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }
      return const [];
    }

    final rawTitle = json['title'];
    final title = rawTitle is String && rawTitle.trim().toLowerCase() != 'null'
        ? rawTitle.trim()
        : '';
    final options = listOf(json['options']);
    final criteria = listOf(json['criteria']);
    if (title.isEmpty && options.isEmpty && criteria.isEmpty) return null;

    return ParsedDecisionIntake(
      title: title,
      options: options,
      criteria: criteria,
      usedLlm: true,
    );
  }
}

/// Orchestrates decision blind-spot refresh, atomic Drift persistence, and
/// best-effort follow-up **push notifications** (`isAlarm: false`, never alarms).
class DecisionService {
  DecisionService(this._repository, this._notifications, this._advisor);

  final DecisionRepository _repository;
  final NotificationService _notifications;
  final DecisionAdvisor _advisor;

  Future<DecisionDraft> saveDecision(DecisionDraft draft) async {
    final refreshed = draft.copyWith(
      blindSpots: _advisor.detectBlindSpots(draft),
    );
    final result = await _repository.upsert(refreshed);

    for (final old in result.removedTasks) {
      await _cancelSafe(old);
    }
    final scheduled = result.scheduledTask;
    if (scheduled != null) {
      await _scheduleSafe(scheduled);
    }
    return result.savedDraft;
  }

  Future<void> updateStatus(String id, DecisionStatus status) =>
      _repository.updateStatus(id, status);

  Future<void> deleteDecision(String id) async {
    final removed = await _repository.deleteWithLinkedTasks(id);
    for (final task in removed) {
      await _cancelSafe(task);
    }
  }

  Future<void> deleteAllDecisions() async {
    final removed = await _repository.deleteAllWithLinkedTasks();
    for (final task in removed) {
      await _cancelSafe(task);
    }
  }

  Future<void> _scheduleSafe(TasksReminder task) async {
    final notificationId = task.alarmId ?? reminderAlarmId(task.id);
    final when = task.dueAt.toLocal();
    if (!when.isAfter(DateTime.now())) return;
    try {
      await _notifications.schedule(
        notificationId,
        task.title,
        when,
        isAlarm: false,
      );
    } catch (_) {
      // Decision is already committed atomically; ignore OS refusal.
    }
  }

  Future<void> _cancelSafe(TasksReminder task) async {
    final notificationId = task.alarmId ?? reminderAlarmId(task.id);
    try {
      await _notifications.cancel(notificationId);
    } catch (_) {
      // Best-effort cancellation.
    }
  }
}

final decisionParserProvider = Provider<DecisionParser>(
  (ref) => DecisionParser(
    llmParser: QwenDecisionLlmParser(ref.watch(qwenIntentFallbackProvider)),
  ),
);

final decisionAdvisorProvider = Provider<DecisionAdvisor>(
  (ref) => const OfflineRuleDecisionAdvisor(),
);

final decisionServiceProvider = Provider<DecisionService>(
  (ref) => DecisionService(
    ref.watch(decisionRepositoryProvider),
    ref.watch(notificationServiceProvider),
    ref.watch(decisionAdvisorProvider),
  ),
);
