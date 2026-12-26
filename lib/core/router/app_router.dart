import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/daily_journal/presentation/journal_screen.dart';
import '../../features/decision_engine/presentation/decision_screen.dart';
import '../../features/document_vault/presentation/vault_screen.dart';
import '../../features/ledger_khata/presentation/ledger_screen.dart';
import '../../features/reminders/presentation/reminders_screen.dart';
import '../../shared/widgets/capture_sheet.dart';
import '../../shared/widgets/mic_fab.dart';

final routerProvider = Provider<GoRouter>((ref) {
  StatefulShellBranch branch(String path, Widget screen) => StatefulShellBranch(
    routes: [GoRoute(path: path, builder: (_, _) => screen)],
  );

  final router = GoRouter(
    initialLocation: '/journal',
    routes: [
      StatefulShellRoute.indexedStack(
        builder: (_, _, shell) => _Shell(shell),
        branches: [
          branch('/journal', const JournalScreen()),
          branch('/ledger', const LedgerScreen()),
          branch('/vault', const VaultScreen()),
          branch('/reminders', const RemindersScreen()),
          branch('/decisions', const DecisionScreen()),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _Shell extends StatelessWidget {
  const _Shell(this.shell);

  final StatefulNavigationShell shell;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: shell,
      floatingActionButton: MicFab(
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useRootNavigator: true,
          builder: (_) => const CaptureSheet(),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: shell.currentIndex,
        onDestinationSelected: shell.goBranch,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.book), label: 'Journal'),
          NavigationDestination(
            icon: Icon(Icons.currency_rupee),
            label: 'Khata',
          ),
          NavigationDestination(icon: Icon(Icons.folder), label: 'Vault'),
          NavigationDestination(icon: Icon(Icons.alarm), label: 'Reminders'),
          NavigationDestination(icon: Icon(Icons.balance), label: 'Faisla'),
        ],
      ),
    );
  }
}
