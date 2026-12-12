import 'package:flutter/services.dart';
// App lock: uses the phone's own fingerprint, face or screen PIN/pattern
// (no separate app password to forget). Nothing leaves the phone.

import 'package:flutter/foundation.dart';
import 'package:local_auth/local_auth.dart';

class AppLock {
  AppLock._();

  static final _auth = LocalAuthentication();

  /// How long the app may sit in the background before it locks again.
  static const relockAfter = Duration(minutes: 1);

  /// Stand-ins for the phone's lock in tests.
  @visibleForTesting
  static Future<bool> Function()? debugAvailable;
  @visibleForTesting
  static Future<bool> Function()? debugUnlock;

  /// True if the phone has a fingerprint, face or screen lock set up.
  static Future<bool> available() async {
    if (debugAvailable != null) return debugAvailable!();
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      debugPrint('App lock check failed: $e');
      return false;
    }
  }

  /// Shows the phone's unlock prompt. True if the user unlocked.
  static Future<bool> unlock(String reason) async {
    if (debugUnlock != null) return debugUnlock!();
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        // Fingerprint/face, or the phone's PIN/pattern as a fallback.
        biometricOnly: false,
        persistAcrossBackgrounding: true,
      );
    } catch (e) {
      debugPrint('Unlock failed: $e');
      return false;
    }
  }

  /// Whether to lock again after being in the background since [pausedAt].
  static bool shouldRelock(DateTime? pausedAt, DateTime now) =>
      pausedAt != null && now.difference(pausedAt) >= relockAfter;
}


/// Hides the app's screen in "recent apps" (and blocks screenshots) while
/// the app lock is on.
Future<void> setScreenPrivacy(bool on) async {
  try {
    await const MethodChannel('homeroll/secure').invokeMethod('setSecure', on);
  } catch (_) {}
}
