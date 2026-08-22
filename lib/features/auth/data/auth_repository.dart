import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/models.dart';

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<TokenResponse> register(String email, String password) async {
    try {
      final response = await _dio.post(
        '/auth/register',
        data: {'email': email, 'password': password},
      );
      final tokenResponse = TokenResponse.fromJson(Map<String, dynamic>.from(response.data as Map));
      await _saveTokens(tokenResponse);
      return tokenResponse;
    } on DioException catch (err) {
      throw Exception(_messageFromDioError(err));
    }
  }

  Future<TokenResponse> login(String email, String password) async {
    try {
      final response = await _dio.post(
        '/auth/login',
        data: {'email': email, 'password': password},
      );
      final tokenResponse = TokenResponse.fromJson(Map<String, dynamic>.from(response.data as Map));
      await _saveTokens(tokenResponse);
      return tokenResponse;
    } on DioException catch (err) {
      throw Exception(_messageFromDioError(err));
    }
  }

  Future<void> logout() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('access_token');
    await prefs.remove('refresh_token');
    await prefs.remove('user_id');
  }

  Future<bool> isAuthenticated() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('access_token') != null;
  }

  Future<void> _saveTokens(TokenResponse response) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('access_token', response.accessToken);
    await prefs.setString('refresh_token', response.refreshToken);
    await prefs.setInt('user_id', response.userId);
  }

  String _messageFromDioError(DioException err) {
    final data = err.response?.data;
    if (data is Map) {
      final detail = data['detail'];
      if (detail is List && detail.isNotEmpty) {
        final first = detail.first;
        if (first is Map && first['msg'] is String) {
          return first['msg'] as String;
        }
      }
      if (detail is String && detail.isNotEmpty) {
        return detail;
      }
    }
    return err.message ?? 'Request failed';
  }
}

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(ref.watch(apiClientProvider));
});
