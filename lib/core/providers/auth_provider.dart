import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AuthState {
  const AuthState({
    required this.isAuthenticated,
    required this.isLoading,
    this.userId,
  });

  final bool isAuthenticated;
  final bool isLoading;
  final int? userId;

  factory AuthState.loading() => const AuthState(
        isAuthenticated: false,
        isLoading: true,
      );
}

final authStateProvider = StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  return AuthNotifier();
});

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(AuthState.loading()) {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    state = AuthState(
      isAuthenticated: prefs.getString('access_token') != null,
      isLoading: false,
      userId: prefs.getInt('user_id'),
    );
  }

  /// Notices when someone signed out or in elsewhere, such as in another tab.
  Future<void> recheck() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    if (!state.isAuthenticated || prefs.getInt('user_id') == state.userId) {
      return;
    }
    // First signs out, so nothing of the last person stays open.
    state = const AuthState(isAuthenticated: false, isLoading: false);
    await refresh();
  }

  Future<void> refresh() async {
    // Keeps the user, whose data is still shown, until the answer is known.
    state = AuthState(
        isAuthenticated: false, isLoading: true, userId: state.userId);
    await _load();
  }
}
