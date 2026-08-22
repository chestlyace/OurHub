import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/models.dart';

class CoupleRepository {
  CoupleRepository(this._dio);

  final Dio _dio;

  Future<Couple> create({
    required String name,
    required String accentColor,
    required String pinHash,
  }) async {
    final response = await _dio.post(
      '/couples',
      data: {
        'name': name,
        'accent_color': accentColor,
        'pin_hash': pinHash,
      },
    );
    return Couple.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<Couple> join({
    required String inviteCode,
    required String name,
  }) async {
    final response = await _dio.post(
      '/couples/join',
      data: {
        'invite_code': inviteCode,
        'name': name,
      },
    );
    return Couple.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<CoupleWithUser?> getMine() async {
    try {
      final response = await _dio.get('/couples/me');
      return CoupleWithUser.fromJson(Map<String, dynamic>.from(response.data as Map));
    } on DioException catch (err) {
      if (err.response?.statusCode == 404) {
        return null;
      }
      rethrow;
    }
  }

  Future<CoupleWithUser> updateProfile({
    required String name,
    String? favoriteColor,
  }) async {
    final response = await _dio.patch(
      '/couples/me/profile',
      data: {
        'name': name,
        'favorite_color': favoriteColor,
      },
    );
    return CoupleWithUser.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<CoupleWithUser> updateCoupleAccentColor({
    required String accentColor,
  }) async {
    final response = await _dio.patch(
      '/couples/me/couple',
      data: {
        'accent_color': accentColor,
      },
    );
    return CoupleWithUser.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> leaveCouple() async {
    await _dio.delete('/couples/me');
  }
}

final coupleRepositoryProvider = Provider<CoupleRepository>((ref) {
  return CoupleRepository(ref.watch(apiClientProvider));
});
