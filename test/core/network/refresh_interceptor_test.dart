import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
// ignore: depend_on_referenced_packages
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:ourhub/core/network/api_client.dart';

/// Accepts only the access token "new"; [refresh] answers the refresh request.
class _Server implements HttpClientAdapter {
  _Server(this.refresh, {this.afterRefresh = 200});

  final ResponseBody Function() refresh;
  final int afterRefresh;
  int refreshes = 0;
  final sentTokens = <String, Object?>{};

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    sentTokens[options.path] = options.headers['Authorization'];
    if (options.path == '/auth/refresh') {
      refreshes++;
      return refresh();
    }
    return options.headers['Authorization'] == 'Bearer new'
        ? _json(afterRefresh)
        : _json(401);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(int status, [Object body = const {}]) =>
    ResponseBody.fromString(jsonEncode(body), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });

ResponseBody _newTokens() =>
    _json(200, {'access_token': 'new', 'refresh_token': 'new-refresh'});

void main() {
  late int expired;

  Dio client(_Server server) =>
      createApiDio(onSessionExpired: () => expired++)
        ..httpClientAdapter = server;

  Future<String?> stored(String key) async =>
      (await SharedPreferences.getInstance()).getString(key);

  setUp(() {
    expired = 0;
    SharedPreferences.setMockInitialValues(
        {'access_token': 'old', 'refresh_token': 'old-refresh', 'user_id': 1});
  });

  test('requests that fail together share one refresh', () async {
    final server = _Server(_newTokens);
    final dio = client(server);

    final responses =
        await Future.wait([dio.get('/a'), dio.get('/b'), dio.get('/c')]);

    expect(responses.map((r) => r.statusCode), everyElement(200));
    expect(server.refreshes, 1);
    expect(await stored('refresh_token'), 'new-refresh');
  });

  test('losing the connection during a refresh keeps the session', () async {
    final dio = client(_Server(() => throw const FormatException('offline')));

    await expectLater(
        dio.get('/a'),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', isNot(401))));

    expect(await stored('refresh_token'), 'old-refresh');
    expect(expired, 0);
  });

  test('a rejected refresh ends the session', () async {
    final dio = client(_Server(() => _json(401)));

    await expectLater(
        dio.get('/a'),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 401)));

    expect(await stored('access_token'), isNull);
    expect(await stored('refresh_token'), isNull);
    expect(expired, 1);
  });

  test('a session that ended in the background ends here too', () async {
    final dio = client(_Server(_newTokens));
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('refresh_token');
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 1);

    // Without a session there is none to end.
    await prefs.remove('access_token');
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(expired, 1);
  });

  test('signing out elsewhere during a refresh is not undone', () async {
    final dio = client(_Server(() {
      // What another isolate does shows up only after a reload.
      SharedPreferencesStorePlatform.instance.remove('flutter.refresh_token');
      SharedPreferencesStorePlatform.instance.remove('flutter.access_token');
      return _newTokens();
    }));
    await expectLater(dio.get('/a'), throwsA(isA<DioException>()));
    expect(await stored('refresh_token'), isNull);
    expect(await stored('access_token'), isNull);
  });

  test('an error after refreshing is passed on and keeps the session',
      () async {
    final dio = client(_Server(_newTokens, afterRefresh: 500));

    await expectLater(
        dio.get('/a'),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 500)));

    expect(await stored('access_token'), 'new');
    expect(expired, 0);
  });

  test('only signing in goes without the session', () async {
    final server = _Server(_newTokens);
    final dio = client(server);
    for (final path in ['/auth/login', '/auth/register', '/auth/reset']) {
      await expectLater(dio.post(path), throwsA(isA<DioException>()));
      expect(server.sentTokens[path], isNull);
    }
    expect(server.refreshes, 0);
    expect(expired, 0);

    // The account's own requests are renewed like any other.
    await dio.put('/auth/password', data: {'current_password': 'x'});
    expect(server.sentTokens['/auth/password'], 'Bearer new');
    for (final path in ['/auth/recovery-code', '/auth/export', '/auth/delete']) {
      await dio.post(path);
      expect(server.sentTokens[path], 'Bearer new');
    }
    expect(server.refreshes, 1);
  });

  test('a wrong password is not an expired session', () async {
    SharedPreferences.setMockInitialValues(
        {'access_token': 'new', 'refresh_token': 'r', 'user_id': 1});
    final server = _Server(_newTokens, afterRefresh: 403);
    await expectLater(
        client(server).post('/auth/delete'),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 403)));
    expect(server.refreshes, 0);
    expect(expired, 0);
    expect(await stored('refresh_token'), 'r');
  });

  test('a new password during a refresh keeps the new session', () async {
    final dio = client(_Server(() {
      SharedPreferencesStorePlatform.instance
        ..setValue('String', 'flutter.refresh_token', 'newer-refresh')
        ..setValue('String', 'flutter.access_token', 'new');
      return _json(401);
    }));
    expect((await dio.get('/a')).statusCode, 200);
    expect(await stored('refresh_token'), 'newer-refresh');
    expect(expired, 0);
  });

  test('requests do not wait forever', () {
    final options = client(_Server(_newTokens)).options;
    expect(options.connectTimeout, isNotNull);
    expect(options.receiveTimeout, isNotNull);
    final files = createFileDio().options;
    expect(files.connectTimeout, isNotNull);
    expect(files.sendTimeout, isNotNull);
    expect(files.receiveTimeout, isNotNull);
  });
}
