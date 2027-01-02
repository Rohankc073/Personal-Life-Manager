import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Extracts offline models bundled inside flavor APK assets (`lite` / `fast`)
/// into `<appSupport>/models/` on first launch via streaming native I/O.
///
/// No-ops immediately for the `none` flavor, non-Android platforms, unit tests,
/// and subsequent launches where extracted file sizes already match.
abstract final class BundledModelExtractor {
  static const _channel = MethodChannel(
    'com.anmolkhatiwada.personal_life_manager/bundled_models',
  );

  static Future<List<String>>? _inFlight;
  static bool _completedOnce = false;

  /// Ensures any bundled models in this APK are extracted before native C/C++
  /// runtimes open them by file path. Safe to call concurrently.
  static Future<List<String>> ensureExtracted() {
    if (!Platform.isAndroid || _completedOnce) {
      return Future.value(const []);
    }
    return _inFlight ??= _run().whenComplete(() => _inFlight = null);
  }

  static Future<List<String>> _run() async {
    try {
      final hasModels = await _channel.invokeMethod<bool>('hasBundledModels');
      if (hasModels != true) {
        _completedOnce = true;
        return const [];
      }
      final support = await getApplicationSupportDirectory();
      final extracted = await _channel.invokeListMethod<String>(
        'extractBundledModels',
        {'targetRoot': support.path},
      );
      _completedOnce = true;
      return extracted ?? const [];
    } on MissingPluginException {
      // Tests, desktop, or older host embeddings without the channel.
      _completedOnce = true;
      return const [];
    } on PlatformException {
      // Leave _completedOnce false so the user can retry after freeing space.
      rethrow;
    }
  }
}
