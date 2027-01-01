import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/network/error_message.dart';

void main() {
  DioException error(int status, Object? data) {
    final request = RequestOptions();
    return DioException(
      requestOptions: request,
      response:
          Response(requestOptions: request, statusCode: status, data: data),
    );
  }

  test('shows what the server says', () {
    expect(errorMessage(error(409, {'detail': 'Email already registered'})),
        'Email already registered');
    expect(
        errorMessage(error(422, {
          'detail': [
            {'msg': 'value is not a valid email address'}
          ]
        })),
        'value is not a valid email address');
  });

  test('explains a lost connection without technical details', () {
    expect(errorMessage(DioException(requestOptions: RequestOptions())),
        "Can't reach Twofold. Check your connection and try again.");
    expect(errorMessage(error(500, 'Internal Server Error')),
        'Something went wrong. Try again.');
  });
}
