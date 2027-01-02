import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/network/error_message.dart';
import '../../../core/network/unreachable.dart';
import '../../../core/services/device_time_zone.dart';
import '../domain/models.dart';
import 'biometrics.dart';
import 'offline_pin.dart';

class CoupleRepository {
  CoupleRepository(this._dio, this._offlinePin);

  static const _cacheKey = 'couple';

  final Dio _dio;
  final OfflinePin _offlinePin;
  bool _cacheUsed = false;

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
        'timezone': ?timeZone,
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

  /// What [getMine] last returned, so the app opens without waiting for the
  /// server. Null after the first call, when fresh data is wanted.
  Future<CoupleWithUser?> takeCached() async {
    if (_cacheUsed) return null;
    _cacheUsed = true;
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(_cacheKey);
    if (cached == null) return null;
    final couple =
        CoupleWithUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
    return couple.user.id == prefs.getInt('user_id') ? couple : null;
  }

  Future<CoupleWithUser?> getMine() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final response = await _dio.get('/couples/me');
      final data = Map<String, dynamic>.from(response.data as Map);
      await prefs.setString(_cacheKey, jsonEncode(data));
      return CoupleWithUser.fromJson(data);
    } on DioException catch (err) {
      if (err.response?.statusCode == 404) {
        await prefs.remove(_cacheKey);
        return null;
      }
      rethrow;
    }
  }

  /// Without [about] or [photo] they stay as they are. An empty [about], or a
  /// [photo] without a ref, removes it.
  Future<CoupleWithUser> updateProfile({
    required String name,
    String? favoriteColor,
    String? about,
    ({String? ref})? photo,
  }) async {
    final response = await _dio.patch(
      '/couples/me/profile',
      data: {
        'name': name,
        'favorite_color': favoriteColor,
        'about': ?about,
        if (photo != null) 'photo_ref': photo.ref,
      },
    );
    return CoupleWithUser.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  /// Throws unless the PIN is right. Only when the server can't be reached,
  /// this device checks it.
  Future<void> verifyPin(String pin) async {
    try {
      await _dio.post('/couples/me/pin/verify',
          data: {'pin_hash': _hash(pin)}).timeout(const Duration(seconds: 5));
    } catch (e) {
      if (!isUnreachable(e)) rethrow;
      switch (await _offlinePin.check(pin)) {
        case OfflinePinResult.correct:
          return;
        case OfflinePinResult.wrong:
          throw const WrongPinException();
        case OfflinePinResult.unavailable:
          rethrow;
      }
    }
    await _offlinePin.remember(pin);
  }

  Future<void> changePin({required String current, required String next}) async {
    await _dio.put('/couples/me/pin', data: {
      'current_pin_hash': _hash(current),
      'new_pin_hash': _hash(next),
    });
    await _offlinePin.remember(next);
  }

  /// For a forgotten PIN: the account's password stands in for it.
  Future<void> resetPin({
    required String password,
    required String next,
  }) async {
    await _dio.put('/couples/me/pin/reset',
        data: {'password': password, 'new_pin_hash': _hash(next)});
    await _offlinePin.remember(next);
  }

  Future<void> leaveCouple() async {
    await _dio.delete('/couples/me');
    await forgetDevice();
  }

  /// Removes what this device keeps for opening the app without the server or
  /// the PIN.
  Future<void> forgetDevice() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_cacheKey);
    await prefs.remove(biometricUserKey);
    await _offlinePin.forget();
  }

  String _hash(String pin) => sha256.convert(utf8.encode(pin)).toString();
}

class WrongPinException implements Exception {
  const WrongPinException();
}

bool isWrongPin(Object error) => switch (error) {
      WrongPinException() => true,
      DioException(response: Response(statusCode: 403)) => true,
      _ => false,
    };

String pinErrorMessage(Object error) => switch (error) {
      _ when isWrongPin(error) => 'Incorrect PIN',
      DioException(response: Response(statusCode: 429)) =>
        'Too many tries. Wait a few minutes and try again.',
      _ => errorMessage(error),
    };

final coupleRepositoryProvider = Provider<CoupleRepository>((ref) {
  return CoupleRepository(
      ref.watch(apiClientProvider), ref.watch(offlinePinProvider));
});
