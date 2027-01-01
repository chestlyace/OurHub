import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// These start a session, so they neither need one nor end one.
const _signInPaths = {
  '/auth/register',
  '/auth/login',
  '/auth/refresh',
  '/auth/reset',
};

class AuthInterceptor extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (_signInPaths.contains(options.path)) {
      handler.next(options);
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('access_token');
    if (token != null) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }
}

/// Renews the access token when the server refuses it, then repeats the request.
class RefreshInterceptor extends Interceptor {
  RefreshInterceptor(this._dio, {required this.onSessionExpired});

  final Dio _dio;
  final void Function() onSessionExpired;

  static const _repeated = 'repeated_after_refresh';

  /// Shared by requests that are refused at the same time.
  Future<void>? _refreshing;

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) async {
    final request = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        _signInPaths.contains(request.path) ||
        request.extra[_repeated] == true) {
      return handler.next(err);
    }

    final prefs = await SharedPreferences.getInstance();
    // The background connection may have renewed it: see ChatBackground.
    await prefs.reload();
    final refreshToken = prefs.getString('refresh_token');
    if (refreshToken == null) {
      // The background connection found out that the session is over.
      if (request.headers.containsKey('Authorization')) onSessionExpired();
      return handler.next(err);
    }

    try {
      final current = 'Bearer ${prefs.getString('access_token')}';
      if (request.headers['Authorization'] == current) {
        await (_refreshing ??= _refresh(prefs, refreshToken)
            .whenComplete(() => _refreshing = null));
      }
      request.extra[_repeated] = true;
      handler.resolve(await _dio.fetch(request));
    } on DioException catch (failure) {
      handler.next(failure);
    }
  }

  Future<void> _refresh(SharedPreferences prefs, String refreshToken) async {
    try {
      final response = await _dio.post(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      // Signed out while waiting: don't sign back in.
      await prefs.reload();
      if (prefs.getString('refresh_token') != refreshToken) return;
      final data = response.data as Map;
      await prefs.setString('access_token', data['access_token'] as String);
      await prefs.setString('refresh_token', data['refresh_token'] as String);
    } on DioException catch (failure) {
      // Anything else, such as a lost connection, says nothing about the session.
      if (failure.response?.statusCode == 401) {
        // Replaced while waiting, such as by a new password.
        await prefs.reload();
        if (prefs.getString('refresh_token') case final now?
            when now != refreshToken) {
          return;
        }
        await prefs.remove('access_token');
        await prefs.remove('refresh_token');
        await prefs.remove('user_id');
        onSessionExpired();
      }
      rethrow;
    }
  }
}
