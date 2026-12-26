import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 256-bit keys kept in Android Keystore / iOS Keychain backed storage.
class KeyManager {
  KeyManager([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  /// Returns the hex key called [name], creating it on first use.
  Future<String> hexKey(String name) async {
    final existing = await _storage.read(key: name);
    if (existing != null) return existing;
    final random = Random.secure();
    final key = List.generate(
      32,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    await _storage.write(key: name, value: key);
    return key;
  }
}
