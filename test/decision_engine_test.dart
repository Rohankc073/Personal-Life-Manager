import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_life_manager/core/database/app_database.dart';
import 'package:personal_life_manager/core/notifications/notification_service.dart';
import 'package:personal_life_manager/features/decision_engine/data/decision_repository.dart';
import 'package:personal_life_manager/features/decision_engine/data/decision_service.dart';
import 'package:personal_life_manager/features/decision_engine/domain/decision_advisor.dart';
import 'package:personal_life_manager/features/decision_engine/domain/decision_models.dart';
import 'package:personal_life_manager/features/decision_engine/domain/decision_parser.dart';
import 'package:personal_life_manager/features/decision_engine/presentation/decision_flow_screen.dart';
import 'package:personal_life_manager/features/decision_engine/presentation/decision_screen.dart';
import 'package:personal_life_manager/shared/theme/app_theme.dart';

class _FakeNotifications extends NotificationService {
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
  Future<void> cancel(int id) async => cancelled.add(id);
}

class _FakeDecisionLlm implements DecisionLlmParser {
  const _FakeDecisionLlm(this.result, {this.shouldFail = false});

  final ParsedDecisionIntake? result;
  final bool shouldFail;

  @override
  Future<ParsedDecisionIntake?> parse(String dilemma) async {
    if (shouldFail) throw Exception('LLM down');
    return result;
  }
}

void main() {
  group('DecisionModels & DecisionMetadata', () {
    test('round-trips metadata JSON and handles legacy list format', () {
      const meta = DecisionMetadata(
        flags: [
          DecisionBlindSpot(
            id: 'fomo',
            title: 'FOMO',
            subtitle: 'Peer pressure',
            explanation: 'Watch out',
            mitigationPrompt: 'Wait 48h',
            severity: BiasSeverity.medium,
          ),
        ],
        mitigationPlan: 'Keep 6m fund',
        chosenOption: 'Mutual Fund',
        todayNote: 'Feels urgent',
        tenMinNote: 'Relieved',
        tenMonthNote: 'Steady',
        tenYearNote: 'Compounded',
        clarifyingQa: [
          ClarifyingQa(
            question: 'Backup?',
            subtitle: 'Fallback',
            answer: 'Emergency FD',
          ),
        ],
      );

      final decoded = DecisionMetadata.fromJsonString(meta.toJsonString());
      expect(decoded.flags.single.id, 'fomo');
      expect(decoded.mitigationPlan, 'Keep 6m fund');
      expect(decoded.chosenOption, 'Mutual Fund');
      expect(decoded.tenYearNote, 'Compounded');
      expect(decoded.clarifyingQa.single.answer, 'Emergency FD');

      // Legacy list format should never crash.
      final legacy = DecisionMetadata.fromJsonString('["Old risk"]');
      expect(legacy.flags.single.title, 'Old risk');
      expect(legacy.flags.single.severity, BiasSeverity.medium);
    });

    test('rankedOptions uses scorecard math safely with defaults', () {
      final draft = DecisionDraft(
        title: 'Laptop',
        options: const ['MacBook', 'Linux'],
        weights: const {'Money': 8, 'Career Growth': 2},
        scores: const {
          'MacBook': {'Money': 4, 'Career Growth': 9},
          'Linux': {'Money': 9, 'Career Growth': 8},
        },
      );

      final ranked = draft.rankedOptions();
      expect(ranked.first.option, 'Linux');
      expect(ranked.first.score, closeTo(8.8, 0.01));
      expect(ranked.last.option, 'MacBook');
      expect(ranked.last.score, closeTo(5.0, 0.01));

      // Zero weights returns empty instead of throwing.
      final emptyWeights = draft.copyWith(weights: const {'Money': 0});
      expect(emptyWeights.rankedOptions(), isEmpty);
    });

    test('suggestedMoneyScore and evaluateOptions explain budget, strengths, and trade-offs', () {
      expect(suggestedMoneyScore(500000, 0), 10.0);
      expect(suggestedMoneyScore(500000, 100000), 8.0);
      expect(suggestedMoneyScore(500000, 400000), 2.0);
      expect(suggestedMoneyScore(500000, 600000), 0.0);

      final draft = DecisionDraft(
        title: 'Car vs Cab vs Wait',
        options: const ['Buy Car', 'Take Cab', 'Wait 1 yr'],
        budgetAvailable: 500000,
        optionCosts: const {
          'Buy Car': 600000, // over budget
          'Take Cab': 400000, // 80% -> thin buffer
          'Wait 1 yr': 0,
        },
        weights: const {'Money': 8, 'Family Stability': 6, 'Time': 5},
        scores: const {
          'Buy Car': {'Money': 0, 'Family Stability': 9, 'Time': 8},
          'Take Cab': {'Money': 2, 'Family Stability': 6, 'Time': 5},
          'Wait 1 yr': {'Money': 10, 'Family Stability': 6, 'Time': 4},
        },
      );

      final evals = draft.evaluateOptions();
      expect(evals.first.option, 'Wait 1 yr');
      expect(evals.first.fitLabel, 'Stronger fit');
      expect(evals.first.strengths.any((s) => s.contains('Money')), isTrue);
      expect(evals.first.budgetNote, contains('Uses 0%'));

      final carEval = evals.firstWhere((e) => e.option == 'Buy Car');
      expect(carEval.tradeOffs.any((t) => t.contains('Money')), isTrue);
      expect(carEval.budgetNote, contains('Exceeds'));

      // Metadata round-trips budget & optionCosts.
      final roundTrip = DecisionMetadata.fromJsonString(draft.encodeMetadata());
      expect(roundTrip.budgetAvailable, 500000);
      expect(roundTrip.optionCosts['Buy Car'], 600000);

      // Advisor flags over_budget cleanly.
      final flags = const OfflineRuleDecisionAdvisor().detectBlindSpots(draft);
      expect(flags.any((f) => f.id == 'over_budget'), isTrue);
    });
  });

  group('DecisionParser', () {
    test('parses Hinglish, English, and Devanagari dilemmas offline', () {
      const parser = DecisionParser();

      final hi = parser.parseOffline(
        'Job badlu ya startup karu, salary aur stability important hai',
      );
      expect(hi.options, ['Job badlu', 'Startup']);
      expect(hi.criteria.take(3).toSet(), {
        'Money',
        'Family Stability',
        'Career Growth',
      });
      expect(hi.criteria.length, kDefaultDecisionCriteria.length);

      final en = parser.parseOffline(
        'Buy MacBook vs Linux laptop for coding, price and battery matter',
      );
      expect(en.options, ['MacBook', 'Linux laptop']);
      expect(en.title, 'MacBook vs Linux laptop');

      final dev = parser.parseOffline('कार खरीदूं या बचत करूं');
      expect(dev.options.length, 2);
      expect(dev.criteria, contains('Money'));

      // Multi-sentence Romanized Hinglish dilemma should scan past the intro sentence.
      final multiRoman = parser.parseOffline(
        'Mere paas 5 lakh savings hain. Family ke liye car lu ya mutual fund me invest karu?',
      );
      expect(multiRoman.options.length, 2);
      expect(multiRoman.criteria, contains('Money'));

      // Mixed Hinglish (Devanagari + English, AksharSTT v4 output style).
      final mixed = parser.parseOffline(
        'मेरे पास 5 lakh savings है. Job बदलूं या startup करूं, salary और family ज़रूरी है।',
      );
      expect(mixed.options.length, 2);
      expect(mixed.criteria, containsAll(['Money', 'Family Stability', 'Career Growth']));
    });

    test('supports pluggable LLM fallback and reports errors', () async {
      const parser = DecisionParser(
        llmParser: _FakeDecisionLlm(
          ParsedDecisionIntake(
            title: 'Job vs Startup',
            options: ['Keep Job', 'Launch Startup'],
            criteria: ['Money', 'Freedom'],
            usedLlm: true,
          ),
        ),
      );
      final refined = await parser.parseWithFallback(
        'Job badlu ya startup karu',
        useLlm: true,
      );
      expect(refined.usedLlm, isTrue);
      expect(refined.title, 'Job vs Startup');
      expect(refined.options, ['Keep Job', 'Launch Startup']);
      expect(refined.criteria, containsAll(['Money', 'Freedom']));

      Object? err;
      const failing = DecisionParser(
        llmParser: _FakeDecisionLlm(null, shouldFail: true),
      );
      final fallback = await failing.parseWithFallback(
        'MacBook or Linux',
        useLlm: true,
        onLlmError: (e) => err = e,
      );
      expect(err, isNotNull);
      expect(fallback.usedLlm, isFalse);
      expect(fallback.options, ['MacBook', 'Linux']);
    });
  });

  group('OfflineRuleDecisionAdvisor', () {
    const advisor = OfflineRuleDecisionAdvisor();

    test('detects domains and returns 5 Hinglish clarifying questions', () {
      expect(
        advisor.detectDomain('Job switch karu ya startup start karu'),
        DecisionDomain.career,
      );
      expect(
        advisor.detectDomain('Should I invest 5 lakh in mutual fund or FD'),
        DecisionDomain.finance,
      );
      expect(
        advisor.detectDomain('Buy second-hand car or new bike'),
        DecisionDomain.purchase,
      );
      expect(
        advisor.detectDomain('सुबह जिम जाऊं या शाम को योग करूं, समय और स्वास्थ्य ज़रूरी है।'),
        DecisionDomain.health,
      );
      expect(
        advisor.detectDomain('मेरे पास 5 lakh है. नई car लूं या savings बचाऊं?'),
        DecisionDomain.finance,
      );

      final qs = advisor.generateClarifyingQuestions(
        'Job switch karu ya startup karu',
        existing: const [
          ClarifyingQa(
            question: 'Is faisle se 2 saal baad aap kya seekh ya kama chuke honge?',
            subtitle: 'sub',
            answer: 'Better leadership skills',
          ),
        ],
      );
      expect(qs.length, 5);
      expect(qs.first.answer, 'Better leadership skills');
    });

    test('flags cognitive biases, financial stretch, tunnel vision, and missing 5yr/mitigation', () {
      final draft = DecisionDraft(
        title: 'Startup vs Job',
        dilemmaText:
            'Itne saal laga chuka hoon, sab log startup kar rahe hain. '
            'Urgent decision hai aaj hi, sab paisa savings aur loan laga du? '
            'Change karne se dar lag raha hai.',
        options: const ['Startup', 'Job'],
        weights: const {'Money': 9, 'Peace of Mind': 1, 'Time': 1},
        horizon: const DecisionHorizon(oneYearNote: 'Tough year'),
        mitigationPlan: '',
      );

      final ids = advisor.detectBlindSpots(draft).map((b) => b.id).toSet();
      expect(
        ids,
        containsAll([
          'sunk_cost',
          'fomo',
          'urgency',
          'financial_stretch',
          'status_quo',
          'tunnel_vision',
          'missing_5yr',
          'no_mitigation',
        ]),
      );
    });

    test('parses comma 3-option lists, canonicalizes AI criteria, and handles Devanagari biases', () async {
      const parser = DecisionParser();

      final rom3 = parser.parseOffline(
        'Naukri chhodkar startup karu, freelance karu, ya abhi wali job continue karu?',
      );
      expect(rom3.options.length, 3);

      final eng3 = parser.parseOffline(
        'Should I buy a new MacBook, get a refurbished laptop, or keep my old one?',
      );
      expect(eng3.options.length, 3);

      final gym3 = parser.parseOffline(
        'Should I pay for a gym trainer, follow a home workout plan, or get a doctor consultation first?',
      );
      expect(gym3.options.first, 'Pay for a gym trainer');
      expect(gym3.options.length, 3);

      final dev3 = parser.parseOffline(
        'क्या मुझे नई कार खरीदनी चाहिए, पुरानी गाड़ी लेनी चाहिए, या एक साल रुकना चाहिए?',
      );
      expect(dev3.options.length, 3);
      expect(dev3.options.every((o) => !o.contains('चाहिए')), isTrue);

      // Canonicalization merges synonyms and drops >2 word LLM noise.
      const canonParser = DecisionParser(
        llmParser: _FakeDecisionLlm(
          ParsedDecisionIntake(
            title: 'FD vs MF',
            options: ['Mutual Fund', 'FD'],
            criteria: ['Budget', 'Peace', 'Bajat', 'Health', 'Offer ends soon'],
            usedLlm: true,
          ),
        ),
      );
      final merged = await canonParser.parseWithFallback('MF ya FD', useLlm: true);
      expect(merged.criteria, containsAll(['Money', 'Peace of Mind', 'Health']));
      expect(merged.criteria, isNot(contains('Budget')));
      expect(merged.criteria, isNot(contains('Bajat')));
      expect(merged.criteria, isNot(contains('Offer ends soon')));

      // Devanagari bias detection + avoiding ghar/home/abhi false positives.
      expect(
        advisor.detectDomain('क्या मुझे दूसरे शहर शिफ्ट होना चाहिए या परिवार के साथ यहीं घर पर रहना चाहिए?'),
        DecisionDomain.relationship,
      );
      expect(
        advisor.detectDomain('छुट्टी में पहाड़ घूमने जाऊं या घर पर आराम करूं?'),
        DecisionDomain.general,
      );
      expect(
        advisor.detectDomain('Weekend par dosto ke saath trip par jau ya ghar par rest karu? Paisa bachana hai.'),
        DecisionDomain.general,
      );

      final devBiases = advisor.detectBlindSpots(
        const DecisionDraft(
          title: 'Test',
          dilemmaText: 'पहले से 4 साल लगा चुका हूँ। सारा पैसा और लोन लगेगा। सब दोस्त ले रहे हैं। डर लग रहा है।',
          options: ['A', 'B'],
        ),
      ).map((b) => b.id).toSet();
      expect(
        devBiases,
        containsAll(['sunk_cost', 'financial_stretch', 'fomo', 'status_quo']),
      );

      final shaadiBiases = advisor.detectBlindSpots(
        const DecisionDraft(
          title: 'Shaadi',
          dilemmaText: 'Shaadi abhi karu ya 2 saal wait karu?',
          options: ['Shaadi abhi', '2 saal wait'],
        ),
      ).map((b) => b.id).toSet();
      expect(shaadiBiases, isNot(contains('urgency')));
    });
  });

  group('DecisionRepository + DecisionService (in-memory Drift)', () {
    late AppDatabase db;
    late DecisionRepository repo;
    late _FakeNotifications notifications;
    late DecisionService service;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      repo = DecisionRepository(db);
      notifications = _FakeNotifications();
      service = DecisionService(
        repo,
        notifications,
        const OfflineRuleDecisionAdvisor(),
      );
    });

    tearDown(() async => db.close());

    test('saves decision with blind spots, sync_queue UPSERT, and push-only review notification', () async {
      final reviewAt = DateTime.now().add(const Duration(days: 7));
      final saved = await service.saveDecision(
        DecisionDraft(
          title: 'MacBook vs Linux',
          dilemmaText: 'Buy MacBook or Linux laptop with all savings',
          options: const ['MacBook', 'Linux'],
          weights: const {'Money': 8, 'Career Growth': 2},
          scores: const {
            'MacBook': {'Money': 4, 'Career Growth': 9},
            'Linux': {'Money': 9, 'Career Growth': 8},
          },
          horizon: const DecisionHorizon(
            todayNote: 'Need coding machine',
            oneYearNote: 'Fast dev loop',
            fiveYearNote: 'Upgraded once',
          ),
          mitigationPlan: 'Keep emergency fund untouched',
          reviewDueAt: reviewAt,
        ),
      );

      expect(saved.id, isNotNull);
      expect(notifications.scheduled.single.isAlarm, isFalse);
      expect(notifications.scheduled.single.title, 'Check-in: MacBook vs Linux');

      final row = await repo.getById(saved.id!);
      expect(row, isNotNull);
      final roundTrip = DecisionRepository.toDraft(row!);
      expect(roundTrip.rankedOptions().first.option, 'Linux');
      expect(
        roundTrip.blindSpots.map((b) => b.id),
        containsAll(['financial_stretch', 'tunnel_vision']),
      );
      expect(roundTrip.horizon.todayNote, 'Need coding machine');
      expect(roundTrip.mitigationPlan, 'Keep emergency fund untouched');

      final syncRows = await (db.select(db.syncQueue)
            ..where((s) => s.targetTable.equals('decisions')))
          .get();
      expect(syncRows.length, 1);
      final payload =
          jsonDecode(syncRows.single.payloadJson) as Map<String, dynamic>;
      expect(payload['title'], 'MacBook vs Linux');
      expect(payload['status'], 'open');

      // Updating without reviewDueAt cancels previous notification and removes task.
      await service.saveDecision(roundTrip.copyWith(reviewDueAt: null));
      expect(notifications.cancelled.length, 1);
      final activeTasks = await (db.select(db.tasksReminders)
            ..where((t) => t.isDeleted.equals(false)))
          .get();
      expect(activeTasks, isEmpty);
    });

    test('updateStatus, deleteDecision, and deleteAllDecisions stay atomic and cancel notifications', () async {
      final reviewAt = DateTime.now().add(const Duration(days: 3));
      final first = await service.saveDecision(
        DecisionDraft(
          title: 'Choice A',
          dilemmaText: 'A ya B',
          options: const ['A', 'B'],
          weights: DecisionDraft.defaultWeights(),
          reviewDueAt: reviewAt,
        ),
      );
      final second = await service.saveDecision(
        DecisionDraft(
          title: 'Choice B',
          dilemmaText: 'C ya D',
          options: const ['C', 'D'],
          weights: DecisionDraft.defaultWeights(),
          reviewDueAt: reviewAt,
        ),
      );

      await service.updateStatus(first.id!, DecisionStatus.decided);
      expect(
        DecisionStatus.fromRaw((await repo.getById(first.id!))?.status),
        DecisionStatus.decided,
      );

      await service.deleteDecision(first.id!);
      expect(await repo.getById(first.id!), isNull);
      expect(notifications.cancelled.length, 1);

      await service.deleteAllDecisions();
      expect(await repo.watchAll().first, isEmpty);
      expect(notifications.cancelled.length, 2);
      final delQueue = await (db.select(db.syncQueue)
            ..where((s) => s.operation.equals('DELETE')))
          .get();
      expect(delQueue.map((e) => e.recordId), containsAll([first.id, second.id]));
    });
  });

  group('Decision widget tests', () {
    testWidgets('DecisionScreen renders error state and filters Open/Decided', (
      tester,
    ) async {
      final now = DateTime.now();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            decisionsProvider.overrideWith(
              (ref) => Stream.error(Exception('db fail')),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const DecisionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Decision error:'), findsOneWidget);

      final openRow = Decision(
        id: 'd1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        title: 'Job vs Startup',
        dilemmaText: 'Job ya startup',
        optionsJson: '["Job","Startup"]',
        criteriaWeightsJson: '{"Money":5}',
        scoresMatrixJson: '{"Job":{"Money":7},"Startup":{"Money":5}}',
        status: 'open',
      );
      final decidedRow = Decision(
        id: 'd2',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        title: 'Buy Laptop',
        dilemmaText: 'Mac vs Linux',
        optionsJson: '["Mac","Linux"]',
        criteriaWeightsJson: '{"Money":5}',
        scoresMatrixJson: '{"Mac":{"Money":4},"Linux":{"Money":9}}',
        status: 'decided',
      );

      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey('decisions_data'),
          overrides: [
            decisionsProvider.overrideWith(
              (ref) => Stream.value([openRow, decidedRow]),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const DecisionScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Job vs Startup'), findsOneWidget);
      expect(find.text('Buy Laptop'), findsOneWidget);

      await tester.tap(find.widgetWithText(ChoiceChip, 'Decided'));
      await tester.pumpAndSettle();
      expect(find.text('Buy Laptop'), findsOneWidget);
      expect(find.text('Job vs Startup'), findsNothing);
    });

    testWidgets('DecisionFlowScreen navigates all 4 steps and flags blind spots', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            decisionParserProvider.overrideWithValue(const DecisionParser()),
            decisionAdvisorProvider.overrideWithValue(
              const OfflineRuleDecisionAdvisor(),
            ),
          ],
          child: MaterialApp(
            theme: AppTheme.light,
            home: const DecisionFlowScreen(
              initialDraft: DecisionDraft(
                title: 'Startup vs Job',
                dilemmaText:
                    'Itne saal laga chuka hoon, sab log startup kar rahe hain. '
                    'Urgent aaj hi faisla lena hai.',
                options: ['Startup', 'Job'],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Step 1: Intake & 5 Hinglish clarifying questions
      expect(find.text('What is the dilemma?'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.textContaining('5 Clarifying Questions'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.textContaining('5 Clarifying Questions'), findsOneWidget);
      await tester.drag(find.byType(ListView).first, const Offset(0, 400));
      await tester.pumpAndSettle();
      expect(find.text('Startup'), findsOneWidget);
      expect(find.text('Job'), findsOneWidget);

      // Step 2: Weighted Scorecard
      await tester.tap(find.text('2. Scorecard'));
      await tester.pumpAndSettle();
      expect(find.text('OPTION COMPARISON (OFFLINE MATH)'), findsOneWidget);
      expect(find.text('Money'), findsWidgets);

      // Step 3: Horizon
      await tester.tap(find.text('3. Horizon'));
      await tester.pumpAndSettle();
      expect(find.text('10-10-10 Rule (Quick Check)'), findsOneWidget);
      expect(find.text('Aaj (Today)'), findsOneWidget);
      expect(find.text('1 Saal Baad'), findsOneWidget);
      expect(find.text('5 Saal Baad'), findsOneWidget);

      // Step 4: Blind-Spot Radar
      await tester.tap(find.text('4. Radar'));
      await tester.pumpAndSettle();
      expect(find.text('Sunk-Cost Fallacy'), findsOneWidget);
      expect(find.text('FOMO & Social Pressure'), findsOneWidget);
      expect(find.text('Urgency / Impulse Bias'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
