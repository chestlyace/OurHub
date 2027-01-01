import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How long the app may be away before it asks for the PIN again. Long enough
/// to pick a photo or sign in to Google.
const defaultLockDelay = Duration(minutes: 2);

/// Keeps every screen behind the login and PIN checks, including when a
/// browser opens or refreshes a deep link.
///
/// The state lives in memory only, so a page refresh locks the app again.
class AppLock {
  AppLock({DateTime Function()? now}) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  Duration delay = defaultLockDelay;

  static const _setupPaths = {
    '/pin-lock',
    '/pairing',
    '/onboarding/create',
    '/onboarding/join',
  };

  /// Screens that cannot be reopened from their address alone.
  static const _notRestorable = {'/home'};

  bool _gatePassed = false;
  bool _unlocked = false;
  String? _returnTo;
  DateTime? _hiddenAt;
  bool _onErrand = false;
  Duration _allowed = defaultLockDelay;
  bool _pinEntered = false;

  bool get isUnlocked => _unlocked;

  /// Whether the PIN itself was entered since the app was started.
  bool get pinEntered => _pinEntered;

  /// Whether the unlocked app is in front of the user.
  ValueListenable<bool> get inUse => _inUse;
  final _inUse = ValueNotifier(false);

  /// Called by the auth gate once it has checked the session.
  void passGate() => _gatePassed = true;

  /// Called after a correct PIN, or what stands in for it. Returns the screen
  /// to reopen, if any.
  String? unlock({bool byPin = true}) {
    _unlocked = true;
    _pinEntered |= byPin;
    _inUse.value = true;
    final returnTo = _returnTo;
    _returnTo = null;
    return returnTo;
  }

  /// Runs something that may hide the app although the user is still there,
  /// such as a question of the system. Even a short [delay] allows for that.
  Future<T> errand<T>(Future<T> Function() run) async {
    _onErrand = true;
    try {
      return await run();
    } finally {
      _onErrand = false;
    }
  }

  void hidden() {
    _hiddenAt = _now();
    _allowed = _onErrand && delay < defaultLockDelay ? defaultLockDelay : delay;
    _inUse.value = false;
  }

  /// Locks the app again if it was away for a while. Returns whether it did.
  bool shown() {
    final hiddenAt = _hiddenAt;
    _hiddenAt = null;
    if (!_unlocked || hiddenAt == null) return false;
    if (_now().difference(hiddenAt) < _allowed) {
      _inUse.value = true;
      return false;
    }
    _unlocked = false;
    return true;
  }

  void signedOut() {
    _gatePassed = false;
    _unlocked = false;
    _pinEntered = false;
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

final appLockProvider = Provider<AppLock>((ref) {
  final lock = AppLock();
  ref.listen(lockDelayProvider, (_, delay) => lock.delay = delay,
      fireImmediately: true);
  return lock;
});

/// The user's choice of [AppLock.delay], kept on this device.
final lockDelayProvider =
    StateNotifierProvider<LockDelay, Duration>((ref) => LockDelay());

class LockDelay extends StateNotifier<Duration> {
  LockDelay() : super(defaultLockDelay) {
    _load();
  }

  static const _key = 'lock_after_minutes';

  Future<void> _load() async {
    final minutes = (await SharedPreferences.getInstance()).getInt(_key);
    if (minutes != null && mounted) state = Duration(minutes: minutes);
  }

  Future<void> set(Duration delay) async {
    state = delay;
    await (await SharedPreferences.getInstance())
        .setInt(_key, delay.inMinutes);
  }
}
