import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers/auth_provider.dart';
import 'biometrics_stub.dart' if (dart.library.io) 'biometrics_io.dart';

enum BiometricResult {
  passed,

  /// The person chose not to.
  dismissed,

  /// Such as after too many tries.
  unavailable,
}

/// The fingerprint or face check of the phone.
abstract interface class Biometrics {
  /// Whether there is one, and it knows somebody.
  Future<bool> get available;

  Future<BiometricResult> check();
}

final biometricsProvider = Provider<Biometrics>((ref) => createBiometrics());

final biometricsAvailableProvider =
    FutureProvider<bool>((ref) => ref.watch(biometricsProvider).available);

/// Whose app the fingerprint or face opens. Somebody else who signs in here
/// has to turn it on again.
const biometricUserKey = 'biometric_user';

/// Whether a fingerprint or face may stand in for the PIN.
///
/// It proves who holds the phone, and opens only what that person is signed in
/// to. So it goes when they sign out or leave, but not when the other one
/// changes the PIN.
final biometricUnlockProvider =
    AsyncNotifierProvider<BiometricUnlock, bool>(BiometricUnlock.new);

class BiometricUnlock extends AsyncNotifier<bool> {
  @override
  Future<bool> build() async {
    final userId = ref.watch(authStateProvider.select((auth) => auth.userId));
    final available = await ref.watch(biometricsAvailableProvider.future);
    final prefs = await SharedPreferences.getInstance();
    return available &&
        userId != null &&
        prefs.getInt(biometricUserKey) == userId;
  }

  Future<void> set(bool on) async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getInt('user_id');
    if (on && userId != null) {
      await prefs.setInt(biometricUserKey, userId);
    } else {
      await prefs.remove(biometricUserKey);
    }
    ref.invalidateSelf();
    await future;
  }
}
