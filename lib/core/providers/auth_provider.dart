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

  Future<void> refresh() async {
    state = AuthState.loading();
    await _load();
  }
}
