import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/voice/stt_preferences.dart';
import '../../features/daily_journal/presentation/journal_screen.dart';
import '../../features/decision_engine/presentation/decision_screen.dart';
import '../../features/document_vault/presentation/vault_screen.dart';
import '../../features/ledger_khata/presentation/ledger_screen.dart';
import '../../features/reminders/presentation/reminders_screen.dart';
import '../../shared/theme/app_theme.dart';
import '../../shared/widgets/capture_sheet.dart';
import '../../shared/widgets/mic_fab.dart';
import '../../shared/widgets/stt_script_picker.dart';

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
          branch('/reminders', const RemindersScreen()),
          branch('/vault', const VaultScreen()),
          branch('/decisions', const DecisionScreen()),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class _Shell extends ConsumerStatefulWidget {
  const _Shell(this.shell);

  final StatefulNavigationShell shell;

  @override
  ConsumerState<_Shell> createState() => _ShellState();
}

class _ShellState extends ConsumerState<_Shell> {
  bool _promptedScript = false;

  @override
  Widget build(BuildContext context) {
    ref.listen<AsyncValue<SttSettings>>(sttPreferencesProvider, (_, next) {
      if (_promptedScript) return;
      final settings = next.value;
      if (settings != null && !settings.hasChosenScript) {
        _promptedScript = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            showSttScriptPickerDialog(context, barrierDismissible: false);
          }
        });
      }
    });

    final current = ref.watch(sttPreferencesProvider).value;
    if (!_promptedScript && current != null && !current.hasChosenScript) {
      _promptedScript = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          showSttScriptPickerDialog(context, barrierDismissible: false);
        }
      });
    }

    return Scaffold(
      body: widget.shell,
      // Docked inside bottomNavigationBar + SafeArea so the mic button NEVER
      // overlaps screen content, buttons, or Android system navigation keys.
      bottomNavigationBar: ColoredBox(
        color: AppTheme.cardWhite,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                child: SizedBox(
                  width: double.infinity,
                  child: MicFab(onPressed: () => showCaptureSheet(context)),
                ),
              ),
              NavigationBar(
                selectedIndex: widget.shell.currentIndex,
                onDestinationSelected: widget.shell.goBranch,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    selectedIcon: Icon(Icons.menu_book_rounded),
                    label: 'Journal',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                    label: 'Khata',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.checklist_outlined),
                    selectedIcon: Icon(Icons.checklist_rounded),
                    label: 'Reminders',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.folder_outlined),
                    selectedIcon: Icon(Icons.folder_rounded),
                    label: 'Vault',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.balance_outlined),
                    selectedIcon: Icon(Icons.balance_rounded),
                    label: 'Faisla',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
