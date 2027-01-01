import 'dart:async';

import 'package:dio/dio.dart';

/// Whether [error] means that the server was not reached, rather than that it
/// refused the request.
bool isUnreachable(Object error) => switch (error) {
      TimeoutException() => true,
      DioException(response: null) => true,
      // Answers of the host while the server itself is down.
      DioException(response: Response(statusCode: 502 || 503 || 504)) => true,
      _ => false,
    };
