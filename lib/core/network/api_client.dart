import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'auth_interceptor.dart';

final Dio apiDio = _createApiDio();

Dio _createApiDio() {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      headers: const {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
      },
    ),
  );
  dio.interceptors.addAll([
    AuthInterceptor(),
    RefreshInterceptor(dio),
  ]);
  return dio;
}
