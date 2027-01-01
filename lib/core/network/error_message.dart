import 'dart:async';

import 'package:dio/dio.dart';

/// What to tell the user about a failed request.
String errorMessage(Object error) {
  const unreachable =
      "Can't reach Twofold. Check your connection and try again.";
  if (error is TimeoutException) return unreachable;
  if (error is DioException) {
    final response = error.response;
    if (response == null) return unreachable;
    final data = response.data;
    final detail = data is Map ? data['detail'] : null;
    if (detail is String && detail.isNotEmpty) return detail;
    if (detail case [{'msg': final String message}, ...]) return message;
  }
  return 'Something went wrong. Try again.';
}
