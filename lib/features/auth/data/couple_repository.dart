import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/network/error_message.dart';
import '../../../core/services/device_time_zone.dart';
import '../domain/models.dart';

class CoupleRepository {
  CoupleRepository(this._dio);

  final Dio _dio;

  Future<Couple> create({
    required String name,
    required String accentColor,
    required String pin,
  }) async {
    final timeZone = deviceTimeZone();
    final response = await _dio.post(
      '/couples',
      data: {
        'name': name,
        'accent_color': accentColor,
        'pin_hash': _hash(pin),
        if (timeZone != null) 'timezone': timeZone,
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

  Future<void> verifyPin(String pin) =>
      _dio.post('/couples/me/pin/verify', data: {'pin_hash': _hash(pin)});

  Future<void> changePin({required String current, required String next}) =>
      _dio.put('/couples/me/pin', data: {
        'current_pin_hash': _hash(current),
        'new_pin_hash': _hash(next),
      });

  Future<void> leaveCouple() async {
    await _dio.delete('/couples/me');
  }

  String _hash(String pin) => sha256.convert(utf8.encode(pin)).toString();
}

String pinErrorMessage(Object error) => switch (error) {
      DioException(response: Response(statusCode: 403)) => 'Incorrect PIN',
      DioException(response: Response(statusCode: 429)) =>
        'Too many tries. Wait a few minutes and try again.',
      _ => errorMessage(error),
    };

final coupleRepositoryProvider = Provider<CoupleRepository>((ref) {
  return CoupleRepository(ref.watch(apiClientProvider));
});
