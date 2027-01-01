import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';
import 'package:ourhub/features/journal/data/chat_sync.dart';
import 'package:ourhub/features/journal/domain/chat_message.dart';

import '../../support/chat_test_store.dart';
import '../../support/fake_chat_server.dart';

const me = 1;
const partner = 2;

void main() {
  late FakeChatServer server;
  late ChatStore store;
  late ChatSync sync;

  ChatSync device(ChatStore store, {int user = me}) => ChatSync(
        store: store,
        api: ChatApi(server.dioFor(user), uploads: server.dioFor(user)),
        myId: user,
        firstRetryDelay: const Duration(milliseconds: 1),
      );

  setUp(() {
    server = FakeChatServer();
    store = memoryChatStore();
    sync = device(store);
  });
  tearDown(() => sync.dispose());

  Future<List<ChatMessage>> shown([ChatStore? of]) =>
      (of ?? store).watchNewest(100000).first;
  Future<List<String>> texts([ChatStore? of]) async =>
      [for (final m in await shown(of)) m.text];

  Future<void> until(Future<bool> Function() done) async {
    for (var i = 0; i < 20000; i++) {
      if (await done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('Timed out');
  }

  Future<bool> allSent() async => await store.nextOp() == null;

  test('1,000 messages over a failing connection arrive once and in order',
      () async {
    server.lossRate = 0.3;
    final random = Random(7);
    server.onEntry = (entry) {
      // The live connection loses some too.
      if (random.nextDouble() < 0.5) sync.receive(entry).ignore();
    };
    for (var i = 0; i < 1000; i++) {
      await sync.send(Draft(text: 'm$i'));
    }
    await until(allSent);
    server.lossRate = 0;
    await sync.catchUp();

    final expected = [for (var i = 0; i < 1000; i++) 'm$i'];
    expect([for (final e in server.entries) e['text']], expected);
    expect(await texts(), expected);
    expect((await shown()).every((m) => !m.isPending), isTrue);
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('both writing at once end up with the same conversation', () async {
    server.lossRate = 0.2;
    final other = memoryChatStore();
    final otherSync = device(other, user: partner);
    addTearDown(otherSync.dispose);
    server.onEntry = (entry) {
      sync.receive(entry).ignore();
      otherSync.receive(entry).ignore();
    };
    for (var i = 0; i < 100; i++) {
      await sync.send(Draft(text: 'a$i'));
      await otherSync.send(Draft(text: 'b$i'));
    }
    await until(allSent);
    await until(() async => await other.nextOp() == null);
    server.lossRate = 0;
    await sync.catchUp();
    await otherSync.catchUp();

    final onServer = [for (final e in server.entries) e['text']];
    expect(onServer, hasLength(200));
    expect(await texts(), onServer);
    expect(await texts(other), onServer);
  });
}
