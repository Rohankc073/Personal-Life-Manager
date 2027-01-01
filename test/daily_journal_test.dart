import 'dart:convert';

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_life_manager/core/ai/intent_fallback.dart';
import 'package:personal_life_manager/core/database/app_database.dart';
import 'package:personal_life_manager/core/notifications/notification_service.dart';
import 'package:personal_life_manager/features/daily_journal/data/journal_repository.dart';
import 'package:personal_life_manager/features/daily_journal/data/journal_service.dart';
import 'package:personal_life_manager/features/daily_journal/domain/journal_extractor.dart';
import 'package:personal_life_manager/features/daily_journal/domain/journal_insights_calculator.dart';
import 'package:personal_life_manager/features/daily_journal/domain/journal_models.dart';
import 'package:personal_life_manager/features/daily_journal/presentation/journal_entry_sheet.dart';
import 'package:personal_life_manager/features/daily_journal/presentation/journal_insights_tab.dart';
import 'package:personal_life_manager/features/daily_journal/presentation/journal_screen.dart';
import 'package:personal_life_manager/features/reminders/data/reminder_repository.dart';
import 'package:personal_life_manager/features/reminders/data/reminder_service.dart';

class _FakeJournalLlm implements JournalLlmExtractor {
  const _FakeJournalLlm(this.result, {this.shouldFail = false});

  final JournalExtraction? result;
  final bool shouldFail;

  @override
  Future<JournalExtraction?> extract(String transcript) async {
    if (shouldFail) throw Exception('LLM failed');
    return result;
  }
}

class _FakeNotificationService extends NotificationService {
  final List<({int id, String title, DateTime at, bool isAlarm})> scheduled =
      [];
  final List<int> cancelled = [];

  @override
  Future<void> init() async {}

  @override
  Future<void> schedule(
    int id,
    String title,
    DateTime at, {
    String? repeatRule,
    bool isAlarm = false,
  }) async {
    scheduled.add((id: id, title: title, at: at, isAlarm: isAlarm));
  }

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
  }
}

void main() {
  group('JournalExtractor', () {
    test('extracts events, wins, mood, energy, and tomorrow plans offline', () {
      const extractor = JournalExtractor();
      final result = extractor.extractOffline(
        'Aaj maine Ramesh ki madad ki. Mood happy tha, energy 4/5. '
        'Kal subah gym jana hai. Tomorrow buy milk.',
      );

      expect(result.mood, JournalMood.happy);
      expect(result.energyScore, 4);
      expect(result.goodDeeds.any((w) => w.contains('Ramesh')), isTrue);
      expect(result.events, isNotEmpty);
      expect(result.nextDayPlan, containsAll(['Gym jana hai', 'Buy milk']));
    });

    test('handles Devanagari moods, wins, and tomorrow items', () {
      const extractor = JournalExtractor();
      final result = extractor.extractOffline(
        'आज बहुत थकान थी। मैंने दोस्त की मदद की। कल दवाई लेना है।',
      );

      expect(result.mood, JournalMood.tired);
      expect(result.goodDeeds, isNotEmpty);
      expect(result.nextDayPlan, contains('दवाई लेना है'));
    });

    test('does not false-match kal inside nikal or अंकल', () {
      const extractor = JournalExtractor();
      final result = extractor.extractOffline(
        'Aaj main jaldi nikal gaya. आज अंकल घर आए।',
      );

      expect(result.nextDayPlan, isEmpty);
    });

    test('does not drop English tomorrow plan containing "the"', () {
      const extractor = JournalExtractor();
      final result = extractor.extractOffline(
        'Tomorrow I need to review the PR.',
      );

      expect(result.nextDayPlan, isNotEmpty);
      expect(result.nextDayPlan.single.toLowerCase(), contains('review the pr'));
    });

    test('prefers non-empty AI lists, falls back on empty, reports error', () async {
      const fake = _FakeJournalLlm(
        JournalExtraction(
          rawTranscript: 'test',
          events: ['Met client'],
          goodDeeds: ['Helped junior'],
          mood: JournalMood.productive,
          energyScore: 5,
          nextDayPlan: ['Send invoice'],
          usedLlm: true,
        ),
      );
      const extractor = JournalExtractor(llmExtractor: fake);
      final merged = await extractor.extractWithFallback(
        'Aaj client se mila. Kal report bhejna hai.',
        useLlm: true,
      );
      expect(merged.usedLlm, isTrue);
      expect(merged.mood, JournalMood.productive);
      expect(merged.energyScore, 5);
      expect(merged.goodDeeds, ['Helped junior']);
      // Non-empty AI plan replaces raw rule split to prevent fuzzy duplicates.
      expect(merged.nextDayPlan, ['Send invoice']);

      // When AI returns empty lists, offline rules fill the gaps.
      const emptyPlanLlm = _FakeJournalLlm(
        JournalExtraction(
          rawTranscript: 'test',
          mood: JournalMood.calm,
          usedLlm: true,
        ),
      );
      const gapFiller = JournalExtractor(llmExtractor: emptyPlanLlm);
      final filled = await gapFiller.extractWithFallback(
        'Aaj office gaya. Kal gym jana hai.',
        useLlm: true,
      );
      expect(filled.usedLlm, isTrue);
      expect(filled.mood, JournalMood.calm);
      expect(filled.nextDayPlan, ['Gym jana hai']);

      Object? capturedError;
      const failing = JournalExtractor(
        llmExtractor: _FakeJournalLlm(null, shouldFail: true),
      );
      final fallback = await failing.extractWithFallback(
        'Feeling calm today. Tomorrow meditate.',
        useLlm: true,
        onLlmError: (e) => capturedError = e,
      );
      expect(capturedError, isNotNull);
      expect(fallback.usedLlm, isFalse);
      expect(fallback.mood, JournalMood.calm);
      expect(fallback.nextDayPlan, contains('Meditate'));
    });
  });

  group('QwenIntentFallback.parseJournalJson', () {
    test('maps strict Qwen JSON fields and clamps energy to 1..5', () {
      final parsed = QwenIntentFallback.parseJournalJson({
        'events': ['Kaam khatam hua'],
        'good_deed': 'Helped mom',
        'mood': 'stressed',
        'energy': 9,
        'next_day_plan': ['Yoga'],
        'confidence': 0.9,
      });

      expect(parsed?.usedLlm, isTrue);
      expect(parsed?.mood, JournalMood.stressed);
      expect(parsed?.energyScore, 5);
      expect(parsed?.events, ['Kaam khatam hua']);
      expect(parsed?.goodDeeds, ['Helped mom']);
      expect(parsed?.nextDayPlan, ['Yoga']);
    });
  });

  group('JournalInsightsCalculator', () {
    test('computes streak, wins, mood trend, and caps upcoming at tomorrow', () {
      final now = DateTime(2026, 12, 30, 9);
      DailyJournal j(String id, String date, String mood, List<String> wins) =>
          DailyJournal(
            id: id,
            createdAt: now,
            updatedAt: now,
            isDeleted: false,
            syncStatus: 'pending',
            entryDate: date,
            rawTranscript: 'note $id',
            moodTag: mood,
            energyScore: 4,
            goodDeedsJson: JournalExtraction.encodeStringList(wins),
          );

      TasksReminder t(String id, DateTime due, bool done) => TasksReminder(
        id: id,
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        title: 'Task $id',
        sourceType: 'journal',
        dueAt: due,
        isCompleted: done,
      );

      final insights = JournalInsightsCalculator.compute(
        now: now,
        periodDays: 7,
        journals: [
          j('1', '2026-12-29', 'happy', ['Win 1', 'Win 2']),
          j('2', '2026-12-28', 'happy', ['Win 3']),
          j('3', '2026-12-27', 'calm', []),
          j('4', '2026-12-10', 'tired', ['Old win']),
        ],
        journalTasks: [
          t('a', DateTime(2026, 12, 29, 8), true), // completed
          t('b', DateTime(2026, 12, 28, 8), false), // carried over
          t('c', DateTime(2026, 12, 31, 8), false), // upcoming (tomorrow)
          t('d', DateTime(2027, 1, 5, 8), false), // far future -> excluded
        ],
      );

      expect(insights.streakDays, 3);
      expect(insights.totalEntries, 3);
      expect(insights.totalWins, 3);
      expect(insights.dominantMood, JournalMood.happy);
      expect(insights.moodTrend.length, 3);
      expect(insights.completedPlans, 1);
      expect(insights.carriedOverPlans, 1);
      expect(insights.upcomingPlans, 1);
      expect(insights.completionRate, 0.5);
    });
  });

  group('JournalRepository + JournalService (in-memory Drift)', () {
    late AppDatabase db;
    late JournalRepository repo;
    late _FakeNotificationService notifications;
    late JournalService service;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = JournalRepository(db);
      notifications = _FakeNotificationService();
      service = JournalService(repo, notifications, const JournalExtractor());
    });

    tearDown(() async {
      await db.close();
    });

    test('merges same-day reflections, preserves completed tasks, writes entry_date', () async {
      final day = DateTime.now().add(const Duration(days: 2));

      final first = await service.saveWithNextDayPlans(
        extraction: const JournalExtraction(
          rawTranscript: 'Morning note',
          events: ['Standup'],
          goodDeeds: ['Helped peer'],
          mood: JournalMood.calm,
          energyScore: 3,
          nextDayPlan: ['Buy milk', 'Gym'],
        ),
        entryDate: day,
        scheduleMorningNotification: true,
      );
      expect(first.wasMerged, isFalse);
      expect(first.addedTodos, 2);
      expect(notifications.scheduled.length, 2);
      expect(notifications.scheduled.every((n) => !n.isAlarm), isTrue);

      // Mark "Buy milk" completed before adding the second reflection.
      final milkTask = (await (db.select(db.tasksReminders)
                ..where((t) => t.title.equals('Buy milk')))
              .get())
          .single;
      await (db.update(db.tasksReminders)
            ..where((t) => t.id.equals(milkTask.id)))
          .write(const TasksRemindersCompanion(isCompleted: Value(true)));

      // Second reflection same day: null mood keeps calm, energy updates to 5,
      // "buy milk" dedupes and stays completed, "Call mom" is added.
      final second = await service.saveWithNextDayPlans(
        extraction: const JournalExtraction(
          rawTranscript: 'Evening note',
          events: ['standup', 'Shipped feature'],
          goodDeeds: ['Helped peer', 'Cooked dinner'],
          mood: null,
          energyScore: 5,
          nextDayPlan: ['buy milk', 'Call mom'],
        ),
        entryDate: day,
        scheduleMorningNotification: true,
      );
      expect(second.wasMerged, isTrue);
      expect(second.journalId, first.journalId);
      expect(second.addedTodos, 1);
      expect(second.removedTodos, 0);

      final journals = await (db.select(db.dailyJournals)
            ..where((j) => j.isDeleted.equals(false)))
          .get();
      expect(journals.length, 1);
      expect(journals.single.rawTranscript, 'Morning note\n\nEvening note');
      expect(journals.single.moodTag, 'calm');
      expect(journals.single.energyScore, 5);
      expect(
        JournalExtraction.decodeStringList(journals.single.summaryEvents),
        ['Standup', 'Shipped feature'],
      );
      expect(
        JournalExtraction.decodeStringList(journals.single.goodDeedsJson),
        ['Helped peer', 'Cooked dinner'],
      );

      final tasks = await (db.select(db.tasksReminders)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      expect(tasks.length, 3);
      expect(
        tasks.firstWhere((t) => t.id == milkTask.id).isCompleted,
        isTrue,
      );

      final syncRows = await (db.select(db.syncQueue)
            ..where((s) => s.targetTable.equals('daily_journals')))
          .get();
      expect(syncRows, isNotEmpty);
      final payload = jsonDecode(syncRows.last.payloadJson) as Map<String, dynamic>;
      expect(payload['entry_date'], formatJournalDate(day));
    });

    test('edit mode updates mood/fields and soft-deletes + cancels removed plans', () async {
      final day = DateTime.now().add(const Duration(days: 2));
      final saved = await service.saveWithNextDayPlans(
        extraction: const JournalExtraction(
          rawTranscript: 'Initial',
          mood: JournalMood.happy,
          energyScore: 4,
          nextDayPlan: ['Keep task', 'Remove task'],
        ),
        entryDate: day,
        scheduleMorningNotification: true,
      );

      final removeTask = (await (db.select(db.tasksReminders)
                ..where((t) => t.title.equals('Remove task')))
              .get())
          .single;

      final edited = await service.saveWithNextDayPlans(
        extraction: const JournalExtraction(
          rawTranscript: 'Edited text',
          mood: JournalMood.stressed,
          energyScore: 2,
          nextDayPlan: ['Keep task', 'New task'],
        ),
        entryDate: day,
        scheduleMorningNotification: true,
        replaceExisting: true,
      );

      expect(edited.journalId, saved.journalId);
      expect(edited.wasMerged, isTrue);
      expect(edited.addedTodos, 1);
      expect(edited.removedTodos, 1);
      expect(notifications.cancelled, contains(removeTask.alarmId ?? reminderAlarmId(removeTask.id)));

      final activeTasks = await (db.select(db.tasksReminders)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      expect(activeTasks.map((t) => t.title).toSet(), {'Keep task', 'New task'});

      final deletedSync = await (db.select(db.syncQueue)
            ..where(
              (s) =>
                  s.targetTable.equals('tasks_reminders') &
                  s.recordId.equals(removeTask.id) &
                  s.operation.equals('DELETE'),
            ))
          .get();
      expect(deletedSync.length, 1);

      final row = await repo.getById(saved.journalId);
      expect(row?.moodTag, 'stressed');
      expect(row?.energyScore, 2);
      expect(row?.rawTranscript, 'Edited text');
    });

    test('deleteJournal soft-deletes journal + linked tasks and cancels alarms', () async {
      final day = DateTime.now().add(const Duration(days: 2));
      final saved = await service.saveWithNextDayPlans(
        extraction: const JournalExtraction(
          rawTranscript: 'To delete',
          nextDayPlan: ['Task 1'],
        ),
        entryDate: day,
        scheduleMorningNotification: true,
      );

      final task = (await db.select(db.tasksReminders).get()).single;
      await service.deleteJournal(saved.journalId);

      expect(await repo.getById(saved.journalId), isNull);
      final remaining = await (db.select(db.tasksReminders)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      expect(remaining, isEmpty);
      expect(notifications.cancelled, contains(task.alarmId ?? reminderAlarmId(task.id)));

      final delRows = await (db.select(db.syncQueue)
            ..where((s) => s.operation.equals('DELETE')))
          .get();
      expect(delRows.map((r) => r.targetTable).toSet(), {
        'daily_journals',
        'tasks_reminders',
      });
    });

    test('folds legacy duplicate same-day rows and re-links tasks', () async {
      final day = DateTime(2026, 12, 30, 12);
      final key = formatJournalDate(day);
      await db.into(db.dailyJournals).insert(
            DailyJournalsCompanion.insert(
              id: 'legacy-1',
              entryDate: key,
              rawTranscript: const Value('First'),
              moodTag: const Value('happy'),
              nextDayPlanJson: Value(JournalExtraction.encodeStringList(['A'])),
              createdAt: Value(DateTime(2026, 12, 30, 8).toUtc()),
            ),
          );
      await db.into(db.dailyJournals).insert(
            DailyJournalsCompanion.insert(
              id: 'legacy-2',
              entryDate: key,
              rawTranscript: const Value('Second'),
              moodTag: const Value('productive'),
              nextDayPlanJson: Value(JournalExtraction.encodeStringList(['B'])),
              createdAt: Value(DateTime(2026, 12, 30, 18).toUtc()),
            ),
          );
      await db.into(db.tasksReminders).insert(
            TasksRemindersCompanion.insert(
              id: 't-legacy-2',
              title: 'B',
              sourceType: 'journal',
              sourceId: const Value('legacy-2'),
              dueAt: DateTime(2026, 12, 31, 8).toUtc(),
            ),
          );

      final result = await repo.upsertDayWithPlans(
        const JournalExtraction(rawTranscript: 'Third', nextDayPlan: ['C']),
        entryDate: day,
      );

      expect(result.journalId, 'legacy-1');
      expect(result.wasMerged, isTrue);

      final activeJournals = await (db.select(db.dailyJournals)
            ..where((j) => j.isDeleted.equals(false)))
          .get();
      expect(activeJournals.length, 1);
      expect(activeJournals.single.rawTranscript, 'First\n\nSecond\n\nThird');
      expect(activeJournals.single.moodTag, 'productive');

      final relinked = await (db.select(db.tasksReminders)
            ..where((t) => t.id.equals('t-legacy-2')))
          .getSingle();
      expect(relinked.sourceId, 'legacy-1');
    });

    test('date-scoped SQL streams isolate records to the requested local day', () async {
      final target = DateTime(2026, 12, 30);
      final targetMorning = DateTime(2026, 12, 30, 0, 5).toUtc();
      final prevNight = DateTime(2026, 12, 29, 23, 55).toUtc();
      final nextMorning = DateTime(2026, 12, 31, 0, 5).toUtc();

      await db.into(db.dailyJournals).insert(
            DailyJournalsCompanion.insert(
              id: 'j-in',
              entryDate: '2026-12-30',
              rawTranscript: const Value('today'),
            ),
          );
      await db.into(db.dailyJournals).insert(
            DailyJournalsCompanion.insert(
              id: 'j-out',
              entryDate: '2026-12-29',
              rawTranscript: const Value('yesterday'),
            ),
          );

      await db.into(db.ledgerEntries).insert(
            LedgerEntriesCompanion.insert(
              id: 'l-in',
              contactName: 'In',
              entryType: 'expense',
              amount: 1000,
              txnDate: targetMorning,
            ),
          );
      await db.into(db.ledgerEntries).insert(
            LedgerEntriesCompanion.insert(
              id: 'l-out',
              contactName: 'Out',
              entryType: 'expense',
              amount: 1000,
              txnDate: prevNight,
            ),
          );

      await db.into(db.vaultDocuments).insert(
            VaultDocumentsCompanion.insert(
              id: 'v-in',
              title: 'Today Bill',
              docType: 'bill',
              encryptedFilePath: '/a',
              createdAt: Value(targetMorning),
            ),
          );
      await db.into(db.vaultDocuments).insert(
            VaultDocumentsCompanion.insert(
              id: 'v-out',
              title: 'Next Bill',
              docType: 'bill',
              encryptedFilePath: '/b',
              createdAt: Value(nextMorning),
            ),
          );

      await db.into(db.decisions).insert(
            DecisionsCompanion.insert(
              id: 'd-in',
              title: 'Today Decision',
              dilemmaText: 'x',
              optionsJson: '[]',
              criteriaWeightsJson: '{}',
              scoresMatrixJson: '{}',
              status: const Value('open'),
              createdAt: Value(targetMorning),
            ),
          );
      await db.into(db.decisions).insert(
            DecisionsCompanion.insert(
              id: 'd-out',
              title: 'Prev Decision',
              dilemmaText: 'y',
              optionsJson: '[]',
              criteriaWeightsJson: '{}',
              scoresMatrixJson: '{}',
              status: const Value('open'),
              createdAt: Value(prevNight),
            ),
          );

      await db.into(db.tasksReminders).insert(
            TasksRemindersCompanion.insert(
              id: 't-in',
              title: 'Due today',
              sourceType: 'journal',
              dueAt: targetMorning,
            ),
          );
      await db.into(db.tasksReminders).insert(
            TasksRemindersCompanion.insert(
              id: 't-out',
              title: 'Due tomorrow',
              sourceType: 'journal',
              dueAt: nextMorning,
            ),
          );

      expect((await repo.watchJournalsForDay(target).first).map((e) => e.id), ['j-in']);
      expect((await repo.watchLedgerForDay(target).first).map((e) => e.id), ['l-in']);
      expect((await repo.watchVaultDocsForDay(target).first).map((e) => e.id), ['v-in']);
      expect((await repo.watchDecisionsForDay(target).first).map((e) => e.id), ['d-in']);
      expect((await repo.watchJournalTasksForDay(target).first).map((e) => e.id), ['t-in']);
    });
  });

  group('JournalRepository.buildTimelineForDay', () {
    test('merges journal, ledger, bill, decision, and todo chronologically', () {
      final day = DateTime(2026, 12, 30);
      final items = JournalRepository.buildTimelineForDay(
        day: day,
        journals: [
          DailyJournal(
            id: 'j1',
            createdAt: DateTime(2026, 12, 30, 21),
            updatedAt: DateTime(2026, 12, 30, 21),
            isDeleted: false,
            syncStatus: 'pending',
            entryDate: '2026-12-30',
            rawTranscript: 'Evening wrap-up',
            moodTag: 'calm',
            energyScore: 4,
          ),
        ],
        ledgerEntries: [
          LedgerEntry(
            id: 'l1',
            createdAt: DateTime(2026, 12, 30, 10),
            updatedAt: DateTime(2026, 12, 30, 10),
            isDeleted: false,
            syncStatus: 'pending',
            contactName: 'Ramesh',
            entryType: 'expense',
            amount: 50000,
            txnDate: DateTime(2026, 12, 30, 10),
          ),
        ],
        vaultDocs: [
          VaultDocument(
            id: 'v1',
            createdAt: DateTime(2026, 12, 30, 13),
            updatedAt: DateTime(2026, 12, 30, 13),
            isDeleted: false,
            syncStatus: 'pending',
            title: 'Electricity Bill',
            docType: 'bill',
            encryptedFilePath: '/enc/bill.enc',
          ),
        ],
        decisions: [
          Decision(
            id: 'd1',
            createdAt: DateTime(2026, 12, 30, 16),
            updatedAt: DateTime(2026, 12, 30, 16),
            isDeleted: false,
            syncStatus: 'pending',
            title: 'Buy laptop',
            dilemmaText: 'Mac vs Linux',
            optionsJson: '[]',
            criteriaWeightsJson: '{}',
            scoresMatrixJson: '{}',
            status: 'open',
          ),
        ],
        journalTasks: [
          TasksReminder(
            id: 't1',
            createdAt: DateTime(2026, 12, 29, 22),
            updatedAt: DateTime(2026, 12, 29, 22),
            isDeleted: false,
            syncStatus: 'pending',
            title: 'Morning jog',
            sourceType: 'journal',
            dueAt: DateTime(2026, 12, 30, 8),
            isCompleted: true,
          ),
        ],
      );

      expect(
        items.map((i) => i.type).toList(),
        [
          TimelineItemType.todo,
          TimelineItemType.expense,
          TimelineItemType.bill,
          TimelineItemType.decision,
          TimelineItemType.journal,
        ],
      );
    });
  });

  group('Journal widget tests', () {
    testWidgets('JournalScreen shows explicit error and empty states across tabs', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            unifiedTimelineProvider.overrideWithValue(
              AsyncError(Exception('db boom'), StackTrace.current),
            ),
            journalTasksProvider.overrideWith((ref) => Stream.value(const [])),
            journalEntriesProvider.overrideWith((ref) => Stream.value(const [])),
            journalInsightsProvider(7).overrideWithValue(
              const AsyncData(
                JournalInsights(
                  periodDays: 7,
                  streakDays: 2,
                  totalEntries: 2,
                  totalWins: 3,
                  dominantMood: JournalMood.happy,
                  moodCounts: {JournalMood.happy: 2},
                  moodTrend: [],
                  completedPlans: 1,
                  carriedOverPlans: 0,
                  upcomingPlans: 1,
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: JournalScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.textContaining('Timeline error:'), findsOneWidget);

      await tester.tap(find.text('Next Day'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No next-day plans yet.'), findsOneWidget);

      await tester.tap(find.text('Insights'));
      await tester.pumpAndSettle();
      expect(find.text('Days'), findsOneWidget);
      expect(find.text('2d'), findsOneWidget);
      expect(
        find.text('Log mood tags in your reflections to see trends here.'),
        findsOneWidget,
      );
    });

    testWidgets('JournalInsightsTab toggles Weekly (7d) and Monthly (30d)', (tester) async {
      const empty = JournalInsights(
        periodDays: 7,
        streakDays: 0,
        totalEntries: 0,
        totalWins: 0,
        dominantMood: null,
        moodCounts: {},
        moodTrend: [],
        completedPlans: 0,
        carriedOverPlans: 0,
        upcomingPlans: 0,
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            journalInsightsProvider(7).overrideWithValue(const AsyncData(empty)),
            journalInsightsProvider(30).overrideWithValue(
              const AsyncData(
                JournalInsights(
                  periodDays: 30,
                  streakDays: 5,
                  totalEntries: 12,
                  totalWins: 9,
                  dominantMood: JournalMood.calm,
                  moodCounts: {JournalMood.calm: 12},
                  moodTrend: [],
                  completedPlans: 4,
                  carriedOverPlans: 1,
                  upcomingPlans: 2,
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: Scaffold(body: JournalInsightsTab())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('0d'), findsOneWidget);

      await tester.tap(find.text('Monthly (30d)'));
      await tester.pumpAndSettle();
      expect(find.text('5d'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
    });

    testWidgets('JournalEntrySheet parses rules and opens in edit mode', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            journalExtractorProvider.overrideWithValue(const JournalExtractor()),
          ],
          child: MaterialApp(
            home: Scaffold(
              body: JournalEntrySheet(
                existing: TimelineItem(
                  id: 'journal_j1',
                  rawId: 'j1',
                  type: TimelineItemType.journal,
                  timestamp: DateTime(2026, 12, 30, 20),
                  title: 'Aaj kaam khatam hua. Kal gym jana hai.',
                  mood: JournalMood.productive,
                  energyScore: 4,
                  events: const ['Office'],
                  goodDeeds: const ['Finished task'],
                  nextDayPlan: const ['Old plan'],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Edit Day Reflection'), findsOneWidget);
      expect(find.text('Update day card'), findsOneWidget);
      expect(find.textContaining('Notification time:'), findsOneWidget);

      await tester.tap(find.text('Parse (rules)'));
      await tester.pumpAndSettle();
      expect(find.text('Extracted with offline rules.'), findsOneWidget);
      expect(find.text('Gym jana hai'), findsOneWidget);
    });
  });

  group('Reminder alarm vs journal notification behavior', () {
    test('reminders auto-set app-owned alarms; journal todos only push notifications', () async {
      final db = AppDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final notifications = _FakeNotificationService();
      final reminderService = ReminderService(
        ReminderRepository(db),
        notifications,
      );
      final due = DateTime.now().add(const Duration(hours: 3));

      // Regular reminder auto-sets an app-owned ringing alarm.
      final reminderId = await reminderService.create(
        title: 'Take medicine',
        dueAt: due,
      );
      expect(notifications.scheduled.single.isAlarm, isTrue);

      // Updating and completing/un-completing keep it as an alarm and cancel cleanly.
      await reminderService.update(
        id: reminderId,
        title: 'Take medicine now',
        dueAt: due.add(const Duration(minutes: 15)),
        repeatRule: 'none',
      );
      expect(notifications.scheduled.last.isAlarm, isTrue);
      await reminderService.setCompleted(reminderId, true);
      await reminderService.setCompleted(reminderId, false);
      expect(notifications.scheduled.last.isAlarm, isTrue);

      final alarmId = reminderAlarmId(reminderId);
      await reminderService.delete(reminderId);
      expect(notifications.cancelled, contains(alarmId));

      // Journal to-do defaults to push notification only, never an alarm.
      final journalTodoId = await reminderService.create(
        title: 'Buy milk',
        dueAt: due,
        sourceType: 'journal',
      );
      expect(notifications.scheduled.last.isAlarm, isFalse);

      // Completing then un-completing keeps journal to-do as notification only.
      await reminderService.setCompleted(journalTodoId, true);
      await reminderService.setCompleted(journalTodoId, false);
      expect(notifications.scheduled.last.isAlarm, isFalse);
    });
  });
}
