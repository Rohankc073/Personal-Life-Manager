import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'core/ai/bundled_model_extractor.dart';
import 'core/nlp/language_pack.dart';
import 'core/notifications/notification_service.dart';
import 'core/router/app_router.dart';
import 'shared/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LanguagePack.loadFromAsset();
  await _ensureModelDirectories();
  final notifications = NotificationService();
  try {
    await notifications.init();
  } catch (_) {
    // Notification setup can fail on desktop or if permission is refused.
  }
  runApp(
    ProviderScope(
      overrides: [notificationServiceProvider.overrideWithValue(notifications)],
      child: const PlmApp(),
    ),
  );
  // Warm up flavor-bundled models in the background without blocking startup.
  unawaited(
    BundledModelExtractor.ensureExtracted().catchError((_) => const <String>[]),
  );
}

/// Creates the support model folders on first launch. The install helper
/// copies iOS models into this folder through the app's data container.
Future<void> _ensureModelDirectories() async {
  try {
    final support = await getApplicationSupportDirectory();
    await Directory(p.join(support.path, 'models', 'stt')).create(
      recursive: true,
    );
  } catch (_) {
    // The model locators still check Android's external files folder.
  }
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
