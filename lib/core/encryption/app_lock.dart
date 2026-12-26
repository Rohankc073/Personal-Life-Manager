import 'package:local_auth/local_auth.dart';

/// Biometric / device PIN prompt. Not yet placed in front of any screen.
class AppLock {
  final _auth = LocalAuthentication();

  Future<bool> unlock() =>
      _auth.authenticate(localizedReason: 'Unlock Personal Life Manager');
}
