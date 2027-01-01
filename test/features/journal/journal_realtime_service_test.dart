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

  setUp(() async {
    urls = [];
    firstMessages = [];
    sockets = [];
    accepted = {'one', 'two'};
    token = 'one';
    renewals = 0;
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

  test('passes on new entries', () async {
    final events = <JournalRealtimeEvent>[];
    service.events.listen(events.add);
    service.connect();
    await until(() => firstMessages.isNotEmpty);
    sockets.single.add(jsonEncode({'type': 'new_entry', 'entry_id': 7}));
    await until(() => events.isNotEmpty);
    expect(events.single.entryId, 7);
  });

  test('reconnects with the current token and reports the gap', () async {
    final events = <JournalRealtimeEvent>[];
    service.events.listen(events.add);
    service.connect();
    await until(() => firstMessages.length == 1);
    token = 'two';
    await sockets.single.close();
    await until(() => events.isNotEmpty);
    expect(firstMessages.last, {'token': 'two'});
    expect(events.single.type, 'reconnected');
    expect(renewals, 0);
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
