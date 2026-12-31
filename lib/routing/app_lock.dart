import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps every screen behind the login and PIN checks, including when a
/// browser opens or refreshes a deep link.
///
/// The state lives in memory only, so a page refresh locks the app again.
class AppLock {
  static const _setupPaths = {
    '/pin-lock',
    '/pairing',
    '/onboarding',
    '/onboarding/create',
    '/onboarding/join',
  };

  /// Screens that cannot be reopened from their address alone.
  static const _notRestorable = {'/home', '/goals/edit'};

  bool _gatePassed = false;
  bool _unlocked = false;
  String? _returnTo;

  /// Called by the auth gate once it has checked the session.
  void passGate() => _gatePassed = true;

  /// Called after a correct PIN. Returns the screen to reopen, if any.
  String? unlock() {
    _unlocked = true;
    final returnTo = _returnTo;
    _returnTo = null;
    return returnTo;
  }

  String? redirect(Uri uri) {
    if (uri.path == '/') return null;
    // The browser's Back button can lead back to the PIN screen.
    if (_unlocked) return uri.path == '/pin-lock' ? '/home' : null;
    if (_setupPaths.contains(uri.path)) return _gatePassed ? null : '/';
    if (!_notRestorable.contains(uri.path)) _returnTo = uri.toString();
    return '/';
  }
}

final appLockProvider = Provider<AppLock>((ref) => AppLock());
