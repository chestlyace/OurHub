import 'package:dio/dio.dart';

/// What to tell the user about a failed request.
String errorMessage(Object error) {
  if (error is DioException) {
    final response = error.response;
    if (response == null) {
      return "Can't reach Twofold. Check your connection and try again.";
    }
    final data = response.data;
    final detail = data is Map ? data['detail'] : null;
    if (detail is String && detail.isNotEmpty) return detail;
    if (detail case [{'msg': final String message}, ...]) return message;
  }
  return 'Something went wrong. Try again.';
}
