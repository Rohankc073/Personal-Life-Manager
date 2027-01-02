import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_life_manager/core/ai/intent_router.dart';
import 'package:personal_life_manager/core/database/app_database.dart';
import 'package:personal_life_manager/core/notifications/notification_service.dart';
import 'package:personal_life_manager/features/daily_journal/data/journal_repository.dart';
import 'package:personal_life_manager/features/daily_journal/data/journal_service.dart';
import 'package:personal_life_manager/features/daily_journal/domain/journal_extractor.dart';
import 'package:personal_life_manager/features/daily_journal/domain/journal_models.dart';
import 'package:personal_life_manager/features/decision_engine/data/decision_repository.dart';
import 'package:personal_life_manager/features/decision_engine/presentation/decision_screen.dart';
import 'package:personal_life_manager/features/document_vault/presentation/vault_screen.dart';
import 'package:personal_life_manager/features/ledger_khata/data/ledger_repository.dart';
import 'package:personal_life_manager/features/ledger_khata/presentation/ledger_screen.dart';
import 'package:personal_life_manager/features/reminders/data/reminder_repository.dart';
import 'package:personal_life_manager/features/reminders/data/reminder_service.dart';
import 'package:personal_life_manager/features/reminders/presentation/reminders_screen.dart';
import 'package:personal_life_manager/shared/theme/app_theme.dart';
import 'package:personal_life_manager/shared/widgets/mic_fab.dart';

class _NoopNotifications extends NotificationService {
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
  }) async {}

  @override
  Future<void> cancel(int id) async => cancelled.add(id);
}

void main() {
  testWidgets('LedgerScreen displays overall Lena (green) and Dena (red) cards', (
    tester,
  ) async {
    const summaries = [
      ContactSummary(
        id: 'c1',
        name: 'Ramesh',
        lenaPaise: 150000, // ₹1,500 Lena
        denaPaise: 0,
        expensePaise: 0,
        entryCount: 2,
      ),
      ContactSummary(
        id: 'c2',
        name: 'Sagar',
        lenaPaise: 0,
        denaPaise: 50000, // ₹500 Dena
        expensePaise: 20000,
        entryCount: 1,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactSummariesProvider.overrideWith(
            (ref) => Stream.value(summaries),
          ),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const LedgerScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LENA'), findsOneWidget);
    expect(find.text('DENA'), findsOneWidget);
    expect(find.text('You will receive'), findsOneWidget);
    expect(find.text('You need to pay'), findsOneWidget);
    expect(find.text('Ramesh'), findsOneWidget);
    expect(find.text('Sagar'), findsOneWidget);
    expect(find.text('People (2)'), findsOneWidget);
    expect(find.textContaining('Lena'), findsWidgets);
    // Whole contact card tinted green (Lena) vs red (Dena).
    final rameshMaterial = tester.widget<Material>(
      find.ancestor(
        of: find.text('Ramesh'),
        matching: find.byType(Material),
      ).first,
    );
    final sagarMaterial = tester.widget<Material>(
      find.ancestor(
        of: find.text('Sagar'),
        matching: find.byType(Material),
      ).first,
    );
    expect(rameshMaterial.color, AppTheme.receivable);
    expect(sagarMaterial.color, AppTheme.payable);
    // No duplicate screen-level mic button.
    expect(find.text('Speak an entry'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('RemindersScreen renders one unified bullet-point list', (
    tester,
  ) async {
    final now = DateTime.now();
    final tasks = [
      TasksReminder(
        id: 'r1',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        title: 'Take medicine',
        sourceType: 'voice',
        dueAt: now.add(const Duration(hours: 2)),
        repeatRule: 'daily',
        isCompleted: false,
      ),
      TasksReminder(
        id: 'r2',
        createdAt: now,
        updatedAt: now,
        isDeleted: false,
        syncStatus: 'pending',
        title: 'Buy milk',
        sourceType: 'journal',
        dueAt: now.add(const Duration(hours: 8)),
        isCompleted: true,
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          remindersProvider.overrideWith((ref) => Stream.value(tasks)),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          home: const RemindersScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('All Tasks & Alarms'), findsOneWidget);
    expect(find.text('1 active'), findsOneWidget);
    expect(find.text('1 of 2 done'), findsOneWidget);
    expect(find.text('Take medicine'), findsOneWidget);
    expect(find.text('Buy milk'), findsOneWidget);
    expect(find.text('Alarm'), findsOneWidget);
    expect(find.text('Notification'), findsOneWidget);
    expect(find.text('daily'), findsOneWidget);
    // No duplicate screen-level mic button.
    expect(find.text('Speak a reminder'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('VaultScreen shows coming soon and DecisionScreen shows Faisla', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const VaultScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('COMING SOON'), findsOneWidget);
    expect(find.text('Encrypted Document Vault'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          decisionsProvider.overrideWith((ref) => Stream.value(const [])),
        ],
        child: MaterialApp(theme: AppTheme.light, home: const DecisionScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('New Faisla'), findsOneWidget);
    expect(find.text('No decisions yet'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('MicFab renders single universal Speak anything button', (
    tester,
  ) async {
    var tapped = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          floatingActionButtonLocation:
              FloatingActionButtonLocation.centerFloat,
          floatingActionButton: MicFab(onPressed: () => tapped = true),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Speak anything'), findsOneWidget);
    await tester.tap(find.text('Speak anything'));
    expect(tapped, isTrue);
  });

  test('deleteAll and deleteContact clear Khata, reminders, and journals atomically', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final notifications = _NoopNotifications();

    final ledgerRepo = LedgerRepository(db);
    await ledgerRepo.add(
      contactName: 'Ramesh',
      type: EntryType.lena,
      amountPaise: 50000,
    );
    await ledgerRepo.add(
      contactName: 'Sagar',
      type: EntryType.dena,
      amountPaise: 20000,
    );
    final ramesh = (await ledgerRepo.watchSummaries().first).firstWhere(
      (c) => c.name == 'Ramesh',
    );
    await ledgerRepo.deleteContact(ramesh.id);
    expect((await ledgerRepo.watchSummaries().first).map((c) => c.name), ['Sagar']);
    expect(await ledgerRepo.deleteAll(), 1);
    expect(await ledgerRepo.watchSummaries().first, isEmpty);

    final reminderService = ReminderService(
      ReminderRepository(db),
      notifications,
    );
    final due = DateTime.now().add(const Duration(hours: 2));
    await reminderService.create(title: 'Gym', dueAt: due);
    await reminderService.create(title: 'Bills', dueAt: due);
    expect(await reminderService.deleteAll(), 2);
    expect(notifications.cancelled.length, 2);

    final journalService = JournalService(
      JournalRepository(db),
      notifications,
      const JournalExtractor(),
    );
    await journalService.saveWithNextDayPlans(
      extraction: const JournalExtraction(
        rawTranscript: 'Day 1',
        nextDayPlan: ['Walk'],
      ),
      entryDate: DateTime(2026, 12, 30),
    );
    await journalService.saveWithNextDayPlans(
      extraction: const JournalExtraction(
        rawTranscript: 'Day 2',
        nextDayPlan: ['Read'],
      ),
      entryDate: DateTime(2026, 12, 31),
    );
    await journalService.deleteAllJournals();
    final activeJournals = await (db.select(db.dailyJournals)
          ..where((j) => j.isDeleted.equals(false)))
        .get();
    final activeTasks = await (db.select(db.tasksReminders)
          ..where((t) => t.isDeleted.equals(false)))
        .get();
    expect(activeJournals, isEmpty);
    expect(activeTasks, isEmpty);
  });
}
