import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'auth_interceptor.dart';

Dio createApiDio({required void Function() onSessionExpired}) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 30),
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ),
  );
  dio.interceptors.addAll([
    AuthInterceptor(),
    RefreshInterceptor(dio, onSessionExpired: onSessionExpired),
  ]);
  return dio;
}
