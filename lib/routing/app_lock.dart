import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Keeps every screen behind the login and PIN checks, including when a
/// browser opens or refreshes a deep link.
///
/// The state lives in memory only, so a page refresh locks the app again.
class AppLock {
  AppLock({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  /// Long enough to pick a photo or sign in to Google.
  static const _grace = Duration(minutes: 2);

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
  DateTime? _hiddenAt;

  bool get isUnlocked => _unlocked;

  /// Whether the unlocked app is in front of the user.
  ValueListenable<bool> get inUse => _inUse;
  final _inUse = ValueNotifier(false);

  /// Called by the auth gate once it has checked the session.
  void passGate() => _gatePassed = true;

  /// Called after a correct PIN. Returns the screen to reopen, if any.
  String? unlock() {
    _unlocked = true;
    _inUse.value = true;
    final returnTo = _returnTo;
    _returnTo = null;
    return returnTo;
  }

  void hidden() {
    _hiddenAt = _now();
    _inUse.value = false;
  }

  /// Locks the app again if it was away for a while. Returns whether it did.
  bool shown() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (!_unlocked || hiddenAt == null) return false;
    if (_now().difference(hiddenAt) < _grace) {
      _inUse.value = true;
      return false;
    }
    _unlocked = false;
    return true;
  }

  void signedOut() {
    _gatePassed = false;
    _unlocked = false;
    _inUse.value = false;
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
