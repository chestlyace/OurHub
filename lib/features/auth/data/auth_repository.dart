import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/models.dart';

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<TokenResponse> register(String email, String password) =>
      _signIn('/auth/register', {'email': email.trim(), 'password': password});

  Future<TokenResponse> login(String email, String password) =>
      _signIn('/auth/login', {'email': email.trim(), 'password': password});

  /// Chooses a new password with the recovery code, which then changes too.
  Future<TokenResponse> resetPassword({
    required String email,
    required String recoveryCode,
    required String password,
  }) =>
      _signIn('/auth/reset', {
        'email': email.trim(),
        'recovery_code': recoveryCode.trim(),
        'new_password': password,
      });

  Future<TokenResponse> _signIn(String path, Map<String, String> body) async =>
      _keep(await _dio.post(path, data: body));

  /// Signs out every other device. Returns the new recovery code.
  Future<String> changePassword({
    required String current,
    required String next,
  }) async =>
      (await _keep(await _dio.put('/auth/password',
              data: {'current_password': current, 'new_password': next})))
          .recoveryCode!;

  /// A new recovery code. The last one stops working.
  Future<String> newRecoveryCode(String password) async {
    final response =
        await _dio.post('/auth/recovery-code', data: {'password': password});
    return (response.data as Map)['recovery_code'] as String;
  }

  Future<Object?> exportData() async => (await _dio.get('/auth/export',
          options: Options(receiveTimeout: const Duration(minutes: 2))))
      .data;

  Future<void> deleteAccount(String password) =>
      _dio.post('/auth/delete', data: {'password': password});

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    await prefs.remove('user_id');
  }

  Future<TokenResponse> _keep(Response<dynamic> response) async {
    final session =
        TokenResponse.fromJson(Map<String, dynamic>.from(response.data as Map));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', session.accessToken);
    await prefs.setString('refresh_token', session.refreshToken);
    await prefs.setInt('user_id', session.userId);
    return session;
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});

/// A recovery code that its owner has yet to write down. It is kept here
/// because signing up replaces the screen it came from, and nowhere else.
final newRecoveryCodeProvider = StateProvider<String?>((ref) => null);
