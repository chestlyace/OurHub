import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/background_chat.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';

import '../../support/chat_overrides.dart';
import '../../support/fake_chat_server.dart';

/// Ana's phone with the app closed, and Ben writing.
void main() {
  late FakeChatServer server;
  late FakeRealtime realtime;
  late BackgroundChat chat;
  late List<String> shown;
  late bool showsText;
  late int cleared;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 100));

  setUp(() {
    server = FakeChatServer();
    shown = [];
    showsText = false;
    cleared = 0;
    chat = BackgroundChat(
      api: ChatApi(server.dioFor(1)),
      myId: 1,
      createService: (onMessage) => realtime = FakeRealtime(onMessage),
      showsText: () async => showsText,
      show: (title, body) async => shown.add('$title: $body'),
      clear: () async => cleared++,
      quietDelay: const Duration(milliseconds: 250),
    );
  });

  tearDown(() => chat.dispose());

  Future<void> closeApp() async {
    await chat.setAppInFront(false);
    server.onEntry = (entry) => realtime.onMessage(
        {'type': 'entry', 'entry': entry, 'quiet': false});
    realtime.open();
    await settle();
  }

  test('counts new messages in one notification and reports them delivered',
      () async {
    await closeApp();
    server.add('One');
    await settle();
    server.add('Two');
    await settle();
    expect(shown, ['Twofold: New message', 'Twofold: 2 new messages']);
    expect(server.receipts[1], {
      'user_id': 1,
      'delivered_id': 2,
      'read_id': 0,
    });
  });

  test('shows what was written only when asked to', () async {
    showsText = true;
    await closeApp();
    server.add('Dinner\nat eight?');
    server.add('', extra: {'voice_url': 'twofold/1/a'});
    await settle();
    expect(shown, ['Ben: Dinner at eight?', 'Ben: Voice note']);
  });

  test('announces what came while there was no connection, once', () async {
    server.add('Seen');
    server.receipts[1] = {'user_id': 1, 'delivered_id': 1, 'read_id': 1};
    server.add('Missed');
    server.add('Missed too');
    await closeApp();
    expect(shown, ['Twofold: 2 new messages']);
    realtime.open();
    await settle();
    expect(shown, hasLength(1));
  });

  test('says nothing about own messages, edits, reactions or quiet ones',
      () async {
    server.add('Old');
    server.receipts[1] = {'user_id': 1, 'delivered_id': 1, 'read_id': 1};
    await closeApp();
    server.add('From my laptop', author: 1);
    server.change(1, {'text': 'Older'});
    server.onEntry = (entry) => realtime
        .onMessage({'type': 'entry', 'entry': entry, 'quiet': true});
    server.add('I am looking at this on my laptop');
    await settle();
    expect(shown, isEmpty);
  });

  test('what was not read on the other device after all is announced',
      () async {
    await closeApp();
    server.onEntry = (entry) => realtime
        .onMessage({'type': 'entry', 'entry': entry, 'quiet': true});
    server.add('One');
    server.add('Two');
    await settle();
    expect(shown, isEmpty);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(shown, ['Twofold: 2 new messages']);

    server.add('Three');
    await settle();
    realtime.onMessage(
        {'type': 'receipt', 'user_id': 1, 'delivered_id': 3, 'read_id': 3});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(shown, hasLength(1));
  });

  test('a message that only another device received is announced here',
      () async {
    server.add('One');
    await closeApp();
    expect(shown, hasLength(1));
    server.onEntry = null;
    server.add('While this phone was offline');
    server.receipts[1] = {'user_id': 1, 'delivered_id': 2, 'read_id': 0};
    realtime.open();
    await settle();
    expect(shown, ['Twofold: New message', 'Twofold: 2 new messages']);
  });

  test('the notification goes when it was read elsewhere or deleted',
      () async {
    await closeApp();
    server.add('One');
    await settle();
    final before = cleared;
    realtime.onMessage(
        {'type': 'receipt', 'user_id': 1, 'delivered_id': 1, 'read_id': 1});
    await settle();
    expect(cleared, before + 1);
    server.add('Oops');
    await settle();
    server.change(2, {'deleted': true, 'text': ''});
    await settle();
    expect(cleared, before + 2);
  });

  test('is silent and clears up while the app is in front', () async {
    await closeApp();
    server.add('One');
    await settle();
    final before = cleared;
    await chat.setAppInFront(true);
    expect(cleared, before + 1);
    server.add('Two');
    await settle();
    expect(shown, hasLength(1));
  });
}
