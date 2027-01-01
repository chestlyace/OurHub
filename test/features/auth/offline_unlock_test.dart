import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/auth_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/data/couple_repository.dart';
import 'package:ourhub/features/auth/data/offline_pin.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Knows one couple, and answers every PIN with [pinStatus].
class _Server implements HttpClientAdapter {
  bool offline = false;
  int pinStatus = 204;
  String name = 'Ana';
  int asked = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (offline) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    if (options.path == '/couples/me/pin/verify') {
      return ResponseBody.fromString('', pinStatus);
    }
    asked++;
    return ResponseBody.fromString(
      jsonEncode({
        'couple': {
          'id': 1,
          'invite_code': 'ABC123',
          'accent_color': '#adc6ff',
          'created_at': '2026-01-01T00:00:00Z',
        },
        'user': {'id': 1, 'name': name, 'role': 'owner'},
        'partner': null,
      }),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _Server server;
  late CoupleRepository repo;

  Dio dio() => Dio()..httpClientAdapter = server;

  setUp(() {
    SharedPreferences.setMockInitialValues({'user_id': 1});
    server = _Server();
    repo = CoupleRepository(dio(), OfflinePin());
  });

  test('the PIN opens the app offline once the server has accepted it',
      () async {
    await repo.verifyPin('1234');
    server.offline = true;
    await repo.verifyPin('1234');
    await expectLater(
        repo.verifyPin('9999'), throwsA(isA<WrongPinException>()));
  });

  test('without an earlier unlock, being offline is the error', () async {
    server.offline = true;
    await expectLater(repo.verifyPin('1234'), throwsA(isA<DioException>()));
  });

  test('five wrong PINs offline end the tries, also after a restart',
      () async {
    await repo.verifyPin('1234');
    server.offline = true;
    for (var i = 0; i < 5; i++) {
      await expectLater(
          CoupleRepository(dio(), OfflinePin()).verifyPin('0000'),
          throwsA(isA<WrongPinException>()));
    }
    await expectLater(repo.verifyPin('1234'), throwsA(isA<DioException>()));

    server.offline = false;
    await repo.verifyPin('1234');
    server.offline = true;
    await repo.verifyPin('1234');
  });

  test('a server that answers is the judge', () async {
    await repo.verifyPin('1234');
    for (final status in [403, 429, 500]) {
      server.pinStatus = status;
      await expectLater(repo.verifyPin('1234'), throwsA(isA<DioException>()));
    }
  });

  test('nothing stored gives the PIN away, and another person cannot use it',
      () async {
    await repo.verifyPin('1234');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('offline_pin'), isNot(contains('1234')));
    await prefs.setInt('user_id', 2);
    expect(await OfflinePin().check('1234'), OfflinePinResult.unavailable);
  });

  group('opening the app', () {
    Future<ProviderContainer> start() async {
      final container = ProviderContainer(
          overrides: [apiClientProvider.overrideWithValue(dio())]);
      addTearDown(container.dispose);
      container.read(authStateProvider);
      await Future<void>.delayed(Duration.zero);
      container.listen(coupleWithUserProvider, (_, _) {});
      return container;
    }

    test('uses the last couple offline', () async {
      await (await start()).read(coupleWithUserProvider.future);
      server.offline = true;
      final couple = await (await start()).read(coupleWithUserProvider.future);
      expect(couple?.user.name, 'Ana');
    });

    test('shows the last couple at once and then what changed', () async {
      await (await start()).read(coupleWithUserProvider.future);
      server.name = 'Anna';
      final container = await start();
      expect((await container.read(coupleWithUserProvider.future))?.user.name,
          'Ana');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(container.read(currentUserProvider)?.name, 'Anna');
      expect(server.asked, 2);
    });

    test('signing out asks nothing, and the next sign-in starts afresh',
        () async {
      final container = await start();
      await container.read(coupleWithUserProvider.future);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final asked = server.asked;

      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('user_id');
      await prefs.remove('access_token');
      await container.read(authStateProvider.notifier).refresh();
      expect(await container.read(coupleWithUserProvider.future), isNull);
      expect(server.asked, asked);

      await prefs.setInt('user_id', 1);
      await prefs.setString('access_token', 'token');
      await container.read(authStateProvider.notifier).refresh();
      expect((await container.read(coupleWithUserProvider.future))?.user.id, 1);
    });

    test('never uses the couple of someone else', () async {
      await (await start()).read(coupleWithUserProvider.future);
      await (await SharedPreferences.getInstance()).setInt('user_id', 2);
      server.offline = true;
      await expectLater((await start()).read(coupleWithUserProvider.future),
          throwsA(isA<DioException>()));
    });
  });
}
