import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router/app_router.dart';
import 'shared/theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ProviderScope(child: PlmApp()));
}

class PlmApp extends ConsumerWidget {
  const PlmApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: 'Personal Life Manager',
      theme: AppTheme.light,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
