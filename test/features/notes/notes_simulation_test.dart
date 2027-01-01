import 'dart:math';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';
import 'package:ourhub/features/notes/data/notes_api.dart';
import 'package:ourhub/features/notes/data/notes_store.dart';
import 'package:ourhub/features/notes/data/notes_sync.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/notes/presentation/note_session.dart';

import '../../support/chat_test_store.dart';
import '../../support/fake_notes_server.dart';

/// A phone or browser with the notes, and editors open in them.
class _Device {
  _Device(this.server, this.user, this.random)
      : store = NotesStore(memoryChatStore()) {
    final dio = server.dioFor(user);
    sync = NotesSync(
      store: store,
      api: NotesApi(dio),
      files: ChatApi(dio, uploads: dio),
      myId: user,
      firstRetryDelay: const Duration(milliseconds: 1),
    );
    server.onNews.add((message) {
      if (server.offline || random.nextInt(4) == 0) return;
      (message['type'] == 'note_change'
              ? sync.receiveChange(message['change'] as Json)
              : sync.receiveComment(message['comment'] as Json))
          .ignore();
    });
  }

  final FakeNotesServer server;
  final int user;
  final Random random;
  final NotesStore store;
  late final NotesSync sync;
  final sessions = <String, NoteSession>{};

  Future<void> open(String page) async {
    while (await store.view(page) == null) {
      await sync.catchUp();
    }
    sessions[page] = NoteSession(sync, page, (await store.view(page))!,
        saveDelay: const Duration(milliseconds: 2));
  }

  void edit(String page) {
    final controller = sessions[page]!.controller;
    final end = controller.document.length - 1;
    final at = random.nextInt(end + 1);
    final length = min(random.nextInt(6), end - at);
    TextSelection caret(int offset) => TextSelection.collapsed(offset: offset);
    switch (random.nextInt(11)) {
      case 0 || 1 || 2:
        final text = '${user == 1 ? 'a' : 'b'}${random.nextInt(99)}';
        controller.replaceText(at, 0, text, caret(at + text.length));
      case 3:
        controller.replaceText(at, 0, '😀', caret(at + 2));
      case 4:
        controller.replaceText(at, 0, '\n', caret(at + 1));
      case 5:
        controller.replaceText(at, length, '', caret(at));
      case 6:
        controller.replaceText(
            at, length, Embeddable('person', '$user'), caret(at + 1));
      case 7:
        controller.formatText(at, length + 1, Attribute.bold);
      case 8:
        controller.formatText(
            at,
            0,
            [Attribute.unchecked, Attribute.checked, Attribute.h2, Attribute.ul]
                .elementAt(random.nextInt(4)));
      case 9:
        controller.undo();
      default:
        controller.redo();
    }
  }

  Future<void> settle() async {
    for (final session in sessions.values) {
      await session.save();
    }
  }
}

void main() {
  for (final seed in [1, 2, 3]) {
    test('1,000 edits on two devices that keep losing the server, run $seed',
        () async {
      final random = Random(seed);
      final server = FakeNotesServer(lossRate: 0.2, seed: seed);
      final ana = _Device(server, 1, random), ben = _Device(server, 2, random);
      await ana.sync.catchUp();
      final pages = [
        for (var i = 0; i < 2; i++)
          await ana.sync.create(
              Delta()..insert('First line\nSecond line\n'), {'title': 'Page $i'}),
      ];
      for (final device in [ana, ben]) {
        for (final page in pages) {
          await device.open(page);
        }
      }

      for (var i = 0; i < 1000; i++) {
        final device = random.nextBool() ? ana : ben;
        final page = pages[random.nextInt(2)];
        device.edit(page);
        if (random.nextInt(40) == 0) {
          await device.sync.setProps(page, {'title': 'Title $i'});
        }
        if (random.nextInt(60) == 0) server.offline = !server.offline;
        if (random.nextInt(50) == 0) device.sync.catchUp().ignore();
        await Future<void>.delayed(Duration(milliseconds: random.nextInt(9)));
      }

      server
        ..offline = false
        ..lossRate = 0;
      for (var round = 0; round < 200; round++) {
        for (final device in [ana, ben]) {
          await device.settle();
          await device.sync.catchUp();
        }
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (await ana.store.unsentCount() + await ben.store.unsentCount() == 0 &&
            await ana.store.cursor() == server.rev &&
            await ben.store.cursor() == server.rev) {
          break;
        }
      }
      for (final device in [ana, ben]) {
        await device.settle();
      }

      expect(server.changes.length, greaterThan(100));
      expect(server.changes.map((c) => c['client_id']).toSet(),
          hasLength(server.changes.length));
      for (final page in pages) {
        final expected = server.contentOf(page);
        for (final device in [ana, ben]) {
          final view = (await device.store.view(page))!;
          expect(view.content, expected);
          expect(view.pending, Delta());
          expect(view.base, server.revOf(page));
          final shown = device.sessions[page]!;
          expect(shown.controller.document.toDelta(), expected);
          expect(shown.settledAt, view.base);
          final stored = (await device.store.watchPage(page).first)!;
          expect(stored.props.title, server.propsOf(page)['title']);
        }
      }
      for (final device in [ana, ben]) {
        for (final session in device.sessions.values) {
          session.dispose();
        }
        device.sync.dispose();
      }
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }, timeout: const Timeout(Duration(seconds: 40)));
  }
}
