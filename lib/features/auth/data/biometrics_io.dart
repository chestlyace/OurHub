import 'dart:io';

import 'package:local_auth/local_auth.dart';

import 'biometrics.dart';

Biometrics createBiometrics() => _PhoneBiometrics();

class _PhoneBiometrics implements Biometrics {
  final _auth = LocalAuthentication();

  @override
  Future<bool> get available async {
    if (!Platform.isAndroid && !Platform.isIOS) return false;
    try {
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<BiometricResult> check() async {
    try {
      final passed = await _auth.authenticate(
        localizedReason: 'Open Twofold',
        biometricOnly: true,
        // Without an extra button to press after a face was recognized.
        sensitiveTransaction: false,
      );
      return passed ? BiometricResult.passed : BiometricResult.dismissed;
    } on LocalAuthException catch (e) {
      return switch (e.code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback ||
        LocalAuthExceptionCode.authInProgress =>
          BiometricResult.dismissed,
        _ => BiometricResult.unavailable,
      };
    } catch (_) {
      return BiometricResult.unavailable;
    }
  }
}
