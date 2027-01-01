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

  Future<List<ChatMessage>> shown() => store.watchNewest(100000).first;
  Future<List<String>> texts() async =>
      [for (final m in await shown()) m.text];

  Future<void> until(Future<bool> Function() done) async {
    for (var i = 0; i < 20000; i++) {
      if (await done()) return;
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    fail('Timed out');
  }

  Future<bool> allSent() async => await store.nextOp() == null;

  group('sending', () {
    test('shows a message at once without a connection, then sends it', () async {
      server.offline = true;
      await sync.send(const Draft(text: ' Hi '));
      expect((await shown()).single.text, 'Hi');
      expect((await shown()).single.isPending, isTrue);

      server.offline = false;
      await sync.catchUp();
      await until(allSent);
      expect((await shown()).single.id, 1);
      expect(server.entries.single['text'], 'Hi');
    });

    test('a refused message does not hold up the next, and can be retried',
        () async {
      server.refuse = (request, body) => body?['text'] == 'bad' ? 422 : null;
      await sync.send(const Draft(text: 'bad'));
      await sync.send(const Draft(text: 'good'));
      await until(allSent);
      expect([for (final e in server.entries) e['text']], ['good']);
      final bad = (await shown()).last;
      expect(bad.text, 'bad');
      expect(bad.sendError, 'Refused with 422');

      server.refuse = null;
      await sync.retry(bad);
      await until(allSent);
      expect(await texts(), ['good', 'bad']);
      expect((await shown()).last.sendError, isNull);
    });

    test('an upload that the file host refuses does not hold up the next',
        () async {
      server.refuse =
          (request, _) => request.path.startsWith('http') ? 401 : null;
      await sync.send(const Draft(images: [
        Attachment.image([1], name: 'a.jpg', width: 4, height: 3),
      ]));
      await sync.send(const Draft(text: 'next'));
      await until(allSent);
      expect([for (final e in server.entries) e['text']], ['next']);
      expect((await shown()).last.sendError, isNotNull);
    });

    test('two tabs sending the same photos lose and repeat nothing', () async {
      server.offline = true;
      await sync.send(const Draft(images: [
        Attachment.image([1], name: 'a.jpg', width: 4, height: 3),
        Attachment.image([2], name: 'b.jpg', width: 4, height: 3),
      ]));
      final otherTab = device(store);
      addTearDown(otherTab.dispose);
      for (var delay = 0; delay < 8; delay++) {
        server.offline = false;
        sync.sendNow();
        await Future<void>.delayed(Duration(milliseconds: delay));
        otherTab.sendNow();
        await until(allSent);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        expect(server.entries, hasLength(delay + 1));
        expect(await shown(), hasLength(delay + 1));
        expect((await shown()).every((m) => m.imageRefs.length == 2), isTrue);
        server.offline = true;
        if (delay < 7) {
          await sync.send(const Draft(images: [
            Attachment.image([1], name: 'a.jpg', width: 4, height: 3),
            Attachment.image([2], name: 'b.jpg', width: 4, height: 3),
          ]));
        }
      }
    });

    test('a tab left open stops when someone else signs in', () async {
      await store.claim('1:1');
      server.offline = true;
      final next = ChatStore(store.db);
      await next.claim('3:2');
      final nextPerson = device(next, user: 3);
      await nextPerson.send(const Draft(text: 'Not for the last one'));
      nextPerson.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      server.offline = false;
      sync.sendNow();
      await sync.receive(server.add('For the last person'));
      await sync.catchUp();
      expect(await texts(), ['Not for the last one']);
      await expectLater(
          sync.send(const Draft(text: 'Mine')), throwsA(isA<StateError>()));
      expect(server.calls, isNot(contains('POST /journal/entries')));
    });

    test('uploads a photo once, even if sending fails afterwards', () async {
      var failures = 2;
      server.refuse = (request, _) =>
          request.path == '/journal/entries' && failures-- > 0 ? 500 : null;
      await sync.send(const Draft(images: [
        Attachment.image([1, 2, 3], name: 'a.jpg', width: 4, height: 3),
      ]));
      final waiting = (await shown()).single;
      expect(
          await store.file(
              ChatStore.fileKey(waiting.imageRefs.single, 'original')),
          [1, 2, 3]);
      await until(allSent);
      expect(server.uploads, hasLength(1));
      final sent = (await shown()).single;
      expect(sent.imageRefs, ['twofold/1/0']);
      expect(sent.imageSizes.single, (width: 4, height: 3));
      expect(await store.file(ChatStore.fileKey('twofold/1/0', 'original')),
          [1, 2, 3]);
      expect(sync.uploads.value, isEmpty);
    });

    test('a reply to an unsent message gets its ID', () async {
      server.offline = true;
      await sync.send(const Draft(text: 'first'));
      await sync.send(
          Draft(text: 'second', replyTo: (await shown()).single));
      server.offline = false;
      sync.sendNow();
      await until(allSent);
      expect(server.entries.last['reply_to_id'], 1);
      expect((await shown()).last.replyToId, 1);
    });
  });

  group('changing', () {
    test('edits, reacts and deletes at once and offline', () async {
      server
        ..add('mine', author: me)
        ..add('theirs')
        ..add('gone', author: me);
      await sync.catchUp();
      server.offline = true;
      final [mine, theirs, gone] = await shown();
      await sync.edit(mine, 'mine, better');
      await sync.react(theirs, '❤️');
      await sync.delete(gone);

      final now = await shown();
      expect([for (final m in now) m.text], ['mine, better', 'theirs']);
      expect(now.first.editedAt, isNotNull);
      expect(now.last.reactions, {me: '❤️'});

      server.offline = false;
      await sync.catchUp();
      await until(allSent);
      expect(server.entries[0]['text'], 'mine, better');
      expect(server.entries[1]['reactions'], [
        {'user_id': me, 'emoji': '❤️'},
      ]);
      expect(server.entries[2]['deleted'], isTrue);
      expect(await texts(), ['mine, better', 'theirs']);
    });

    test('a change from the other person does not undo mine on its way',
        () async {
      server.add('mine', author: me);
      await sync.catchUp();
      server.refuse = (request, _) => request.method == 'PATCH' ? 500 : null;
      await sync.edit((await shown()).single, 'edited');
      server.change(1, {
        'reactions': [
          {'user_id': partner, 'emoji': '😂'},
        ],
      });
      await sync.catchUp();
      expect((await shown()).single.text, 'edited');
      expect((await shown()).single.reactions, {partner: '😂'});
    });

    test('a refused change shows what the server has', () async {
      server.add('mine', author: me);
      await sync.catchUp();
      server.refuse = (request, _) => request.method == 'PATCH' ? 403 : null;
      await sync.edit((await shown()).single, 'edited');
      await until(allSent);
      await until(() async => (await shown()).single.text == 'mine');
    });

    test('deleting a message that was never sent just forgets it', () async {
      server.offline = true;
      // Held up by the first, so nothing tried to send it.
      await sync.send(const Draft(text: 'first'));
      await sync.send(const Draft(text: 'oops'));
      await sync.delete((await shown()).last);
      server.offline = false;
      sync.sendNow();
      await until(allSent);
      expect([for (final e in server.entries) e['text']], ['first']);
    });

    test('deleting a message whose answer got lost deletes it there too',
        () async {
      var lost = false;
      server.onEntry = (_) {
        if (!lost) server.offline = lost = true;
      };
      await sync.send(const Draft(text: 'oops'));
      await until(() async => lost);
      await sync.delete((await shown()).single);
      expect(await shown(), isEmpty);
      server.offline = false;
      sync.sendNow();
      await until(allSent);
      expect(server.entries.single['deleted'], isTrue);
      await sync.catchUp();
      expect(await shown(), isEmpty);
    });
  });

  group('receiving', () {
    test('loads the newest page, then older ones until the first', () async {
      for (var i = 0; i < 120; i++) {
        server.add('$i');
      }
      await sync.catchUp();
      expect(await texts(), [for (var i = 70; i < 120; i++) '$i']);
      expect(await sync.loadOlder(), isTrue);
      expect(await sync.loadOlder(), isTrue);
      expect(await sync.loadOlder(), isFalse);
      expect(await texts(), [for (var i = 0; i < 120; i++) '$i']);
    });

    test('catches up on 450 missed messages and deletions', () async {
      server.add('old');
      await sync.catchUp();
      for (var i = 0; i < 450; i++) {
        server.add('$i');
      }
      server.change(1, {'deleted': true, 'text': ''});
      await sync.catchUp();
      expect(await texts(), [for (var i = 0; i < 450; i++) '$i']);
    });

    test('a live message after missed ones brings those as well', () async {
      await sync.catchUp();
      server
        ..add('missed')
        ..add('live');
      await sync.receive(server.entries.last);
      expect(await texts(), ['missed', 'live']);
    });

    test('a change to an old message that is not here leaves no gap', () async {
      for (var i = 1; i <= 120; i++) {
        server.add('$i');
      }
      await sync.catchUp();
      server.change(3, {'text': 'changed'});
      await sync.receive(server.entries[2]);
      expect((await texts()).first, '71');
      await sync.loadOlder();
      await sync.loadOlder();
      expect((await texts())[2], 'changed');
      expect(await shown(), hasLength(120));
    });

    test('finds a day, loading only as far back as needed', () async {
      for (var i = 0; i < 1200; i++) {
        server.add('$i', at: DateTime(2026, 1, 1).add(Duration(hours: i)));
      }
      await sync.catchUp();
      final id = await sync.findDay(DateTime(2026, 2, 1));
      expect(id, 31 * 24 + 1);
      expect(await store.historyComplete(), isFalse);
      expect(await store.countFrom(id!), 1200 - 31 * 24);
      expect(await sync.findDay(DateTime(2030)), isNull);
    });
  });

  group('read positions', () {
    test('counts what is unread, and reports what was read', () async {
      server
        ..add('a')
        ..add('mine', author: me)
        ..add('b');
      await sync.catchUp();
      expect(await store.watchUnread(me).first, 2);
      expect(server.receipts[me],
          {'user_id': me, 'delivered_id': 3, 'read_id': 0});

      await sync.markRead(3);
      expect(await store.watchUnread(me).first, 0);
      expect(server.receipts[me]!['read_id'], 3);
      final reports =
          server.calls.where((c) => c == 'PUT /journal/receipts').length;
      await sync.markRead(3);
      expect(server.calls.where((c) => c == 'PUT /journal/receipts'),
          hasLength(reports));
    });

    test('never go back, and reading on another device counts here', () async {
      server.add('a');
      await sync.catchUp();
      await sync.receiveReceipt(partner, const Receipt(deliveredId: 5, readId: 4));
      await sync.receiveReceipt(partner, const Receipt(deliveredId: 3, readId: 2));
      expect((await store.receipts())[partner],
          const Receipt(deliveredId: 5, readId: 4));
      await sync.receiveReceipt(me, const Receipt(deliveredId: 1, readId: 1));
      expect(await store.watchUnread(me).first, 0);
    });
  });

  test('another person on this device sees nothing of the last one', () async {
    await store.claim('1:1');
    server
      ..add('private')
      ..offline = true;
    server.offline = false;
    await sync.catchUp();
    server.offline = true;
    await sync.send(const Draft(text: 'unsent'));
    await store.claim('1:1');
    expect(await shown(), hasLength(2));
    await store.claim('3:2');
    expect(await shown(), isEmpty);
    expect(await store.nextOp(), isNull);
    expect(await store.cursor(), isNull);
  });

  test('downloaded files make room for newer ones, unsent ones stay', () async {
    await store.saveFile('unsent', List.filled(10, 1), pinned: true);
    await store.saveFile('a', [1]);
    expect(await store.file('a'), [1]);
    expect(await store.file('unsent'), hasLength(10));
  });

  test('searches what is on this device', () async {
    server
      ..add('Pizza tonight?')
      ..add('100% yes');
    await sync.catchUp();
    expect((await store.search('pizza')).single.id, 1);
    expect((await store.search('%')).single.id, 2);
  });
}
