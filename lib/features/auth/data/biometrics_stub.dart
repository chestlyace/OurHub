import 'biometrics.dart';

Biometrics createBiometrics() => _NoBiometrics();

class _NoBiometrics implements Biometrics {
  @override
  Future<bool> get available async => false;

  @override
  Future<BiometricResult> check() async => BiometricResult.unavailable;
}
