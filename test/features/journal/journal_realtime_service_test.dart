import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/features/journal/data/journal_realtime_service.dart';

void main() {
  late HttpServer server;
  late List<Uri> urls;
  late List<Object?> firstMessages;
  late List<WebSocket> sockets;
  late Set<String> accepted;
  late JournalRealtimeService service;
  late String? token;
  late int renewals;
  late List<Map<String, dynamic>> received;

  setUp(() async {
    urls = [];
    firstMessages = [];
    sockets = [];
    accepted = {'one', 'two'};
    token = 'one';
    renewals = 0;
    received = [];
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      urls.add(request.uri);
      final socket = await WebSocketTransformer.upgrade(request);
      sockets.add(socket);
      socket.listen((data) {
        final message = jsonDecode(data as String) as Map;
        firstMessages.add(message);
        if (accepted.contains(message['token'])) {
          socket.add(jsonEncode({'type': 'ready'}));
        } else {
          socket.close(4001);
        }
      });
    });
    service = JournalRealtimeService(
      baseUrl: 'http://127.0.0.1:${server.port}',
      readToken: () async => token,
      renewToken: () async {
        renewals++;
        token = 'two';
      },
      onMessage: received.add,
      firstDelay: const Duration(milliseconds: 10),
    );
  });

  tearDown(() async {
    service.dispose();
    await server.close(force: true);
  });

  Future<void> until(bool Function() done) async {
    for (var i = 0; i < 200 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    expect(done(), isTrue);
  }

  test('sends the token as the first message, not in the address', () async {
    service.connect();
    await until(() => firstMessages.isNotEmpty);
    expect(firstMessages, [
      {'token': 'one'}
    ]);
    expect(urls.single.toString(), '/ws/journal');
  });

  test('passes on messages, and says when it is ready', () async {
    service.connect();
    await until(() => service.connected.value);
    sockets.single.add(jsonEncode({'type': 'typing'}));
    await until(() => received.length == 2);
    expect(received.map((m) => m['type']), ['ready', 'typing']);
  });

  test('reconnects with the current token and says so', () async {
    service.connect();
    await until(() => firstMessages.length == 1);
    token = 'two';
    await sockets.single.close();
    await until(() => received.length == 2);
    expect(firstMessages.last, {'token': 'two'});
    expect(received.map((m) => m['type']), ['ready', 'ready']);
    expect(renewals, 0);
  });

  test('tells the server on every connection that the app is in front',
      () async {
    service.setActive(true);
    service.connect();
    await until(() => firstMessages.length == 2);
    expect(firstMessages.last, {'active': true});
    await service.reconnect();
    await until(() => firstMessages.length == 4);
    expect(firstMessages.last, {'active': true});
  });

  test('typing is passed on once in a while, not on every key', () async {
    service.connect();
    await until(() => service.connected.value);
    for (var i = 0; i < 5; i++) {
      service.typing();
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(firstMessages.where((m) => (m! as Map).containsKey('typing')),
        hasLength(1));
  });

  test('renews a token the server refuses', () async {
    accepted = {'two'};
    service.connect();
    await until(() => firstMessages.length == 2);
    expect(renewals, 1);
    expect(firstMessages.last, {'token': 'two'});
  });

  test('stops once signed out', () async {
    service.connect();
    await until(() => firstMessages.length == 1);
    token = null;
    await sockets.single.close();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(urls, hasLength(1));
  });
}
