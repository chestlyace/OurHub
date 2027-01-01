import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';
import 'package:ourhub/features/journal/data/chat_database.dart';
import 'package:ourhub/features/journal/data/chat_store.dart' show ChatStore;
import 'package:ourhub/features/journal/domain/chat_message.dart'
    show Attachment;
import 'package:ourhub/features/notes/data/notes_api.dart';
import 'package:ourhub/features/notes/data/notes_store.dart';
import 'package:ourhub/features/notes/data/notes_sync.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/notes/presentation/note_session.dart';

import '../../support/chat_test_store.dart';
import '../../support/fake_notes_server.dart';

Delta text(String text) => Delta()..insert(text);
TextSelection caret(int offset) => TextSelection.collapsed(offset: offset);

Future<void> until(Future<bool> Function() done) async {
  for (var i = 0; i < 600 && !await done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  // Streams and open editors still get to hear about it.
  await Future<void>.delayed(const Duration(milliseconds: 20));
}

void main() {
  late FakeNotesServer server;
  late NotesStore store;
  late NotesSync sync;

  NotesSync connect(NotesStore store, {int user = 1}) {
    final dio = server.dioFor(user);
    final sync = NotesSync(
      store: store,
      api: NotesApi(dio),
      files: ChatApi(dio, uploads: dio),
      myId: user,
      firstRetryDelay: const Duration(milliseconds: 5),
    );
    addTearDown(sync.dispose);
    return sync;
  }

  setUp(() {
    server = FakeNotesServer();
    store = NotesStore(memoryChatStore());
    sync = connect(store);
  });

  /// Waits until this device and the server have the same.
  Future<void> synced() => until(() async {
        for (final change in server.changes) {
          final page = change['page_id'] as String;
          if ((await store.view(page))?.base != server.revOf(page)) return false;
        }
        return await store.unsentCount() == 0;
      });

  Future<NoteSession> open(String page, [NotesSync? on]) async {
    final used = on ?? sync;
    final session = NoteSession(used, page, (await used.store.view(page))!,
        saveDelay: Duration.zero);
    addTearDown(() async {
      session.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 20));
    });
    return session;
  }

  Future<String> sharedPage(String content) async {
    server.change('p', delta: text(content), props: {'title': 'Trip'});
    await sync.catchUp();
    return 'p';
  }

  test('a page made offline is shown, and sent once there is a connection',
      () async {
    server.offline = true;
    await sync.catchUp();
    final id = await sync.create(text('Hello\n'), {'title': 'Plan'});
    await sync.setProps(id, {'title': 'Plan B'});
    final page = (await store.watchPages().first).single;
    expect((page.title, page.text), ('Plan B', 'Hello\n'));
    expect(await store.watchUnsent().first, {id});

    server.change('other', delta: text('From before\n'));
    server.offline = false;
    await synced();
    expect(server.contentOf(id), text('Hello\n'));
    expect(server.propsOf(id)['title'], 'Plan B');
    expect(await store.watchPages().first, hasLength(2));
    expect(await store.watchUnsent().first, isEmpty);
  });

  test('what both write at the same place is kept, the earlier one first',
      () async {
    final page = await sharedPage('\n');
    server.offline = true;
    await sync.edit(page, rebase: (_) => text('mine '));
    server.change(page, delta: text('theirs '));
    server.offline = false;
    await synced();
    expect(server.contentOf(page), text('theirs mine \n'));
    expect((await store.view(page))!.content, text('theirs mine \n'));
    expect(server.calls.where((c) => c.endsWith('/changes')), hasLength(2));
  });

  test('settings changed by both keep the last of each', () async {
    final page = await sharedPage('\n');
    server.offline = true;
    await sync.setProps(page, {'title': 'Mine', 'period': 'weekly'});
    server.change(page, props: {'title': 'Theirs', 'deadline': '2027-02-01'});
    server.offline = false;
    await synced();
    final props = (await store.watchPage(page).first)!.props;
    expect((props.title, props.period, props.deadline),
        ('Mine', NotePeriod.weekly, DateTime(2027, 2)));
    expect(server.propsOf(page), props.json);
  });

  test('a refused change holds up only its page, and is sent when corrected',
      () async {
    final page = await sharedPage('\n');
    server.refuse = (request, body) =>
        '${body?['delta']}'.contains('too long') ? 422 : null;
    await sync.edit(page, rebase: (_) => text('too long'));
    await until(() async =>
        (await store.watchPage(page).first)!.sendError != null);
    expect((await store.watchPage(page).first)!.sendError, 'Refused with 422');
    final other = await sync.create(text('Fine\n'), {});
    await until(() async => server.changesOf(other).isNotEmpty);
    expect(server.contentOf(other), text('Fine\n'));

    await sync.edit(page, rebase: (_) => Delta()..delete(5));
    await synced();
    expect(server.contentOf(page), text('ong\n'));
    expect((await store.watchPage(page).first)!.sendError, isNull);
  });

  test('a page deleted long ago goes away, also with something unsent in it',
      () async {
    final page = await sharedPage('Old\n');
    server.offline = true;
    await sync.edit(page, rebase: (_) => text('mine '));
    // The server keeps only the deletion, without what came before it.
    server.change(page, props: {'deleted': true});
    server.change('unknown', props: {'deleted': true});
    server.refuse =
        (request, _) => request.path.endsWith('/changes') ? 404 : null;
    server.offline = false;
    await sync.catchUp();
    final pages = await store.watchPages().first;
    expect(pages, hasLength(2));
    expect(pages.every((page) => page.props.deleted), isTrue);
    await until(() async => await store.unsentCount() == 0);
    expect(await store.unsentCount(), 0);
    server.change('later', delta: text('New\n'));
    await sync.catchUp();
    expect((await store.view('later'))!.content, text('New\n'));
  });

  test('half an emoji typed in between reaches the server', () async {
    final page = await sharedPage('😀\n');
    final change = Delta()
      ..retain(1)
      ..insert('😁'.substring(1))
      ..delete(1);
    await sync.edit(page, rebase: (_) => change);
    await synced();
    expect(server.contentOf(page), text('😁\n'));
    await sync.setProps(page, {'title': 'a${'😁'.substring(1)}\x00b😀'});
    await synced();
    expect(server.propsOf(page)['title'], 'ab😀');
  });

  group('photos', () {
    final photo =
        Attachment.image(Uint8List(3), name: 'a.jpg', width: 1, height: 1);

    test('wait on the device, and get their real name once uploaded', () async {
      final page = await sharedPage('\n');
      final session = await open(page);
      server.offline = true;
      final local = await sync.addPhoto(photo);
      session.controller
          .replaceText(0, 0, BlockEmbed.image(local), caret(1));
      session.controller.replaceText(1, 0, 'After', caret(6));
      await session.save();
      expect(await store.chat.file(ChatStore.fileKey(local, 'original')),
          isNotNull);
      server.offline = false;
      await synced();
      final expected = Delta()
        ..insert({'image': 'twofold/1/0'})
        ..insert('After\n');
      expect(server.contentOf(page), expected);
      expect(session.controller.document.toDelta(), expected);
      expect(session.controller.selection, caret(6));
      expect(
          await store.chat
              .file(ChatStore.fileKey('twofold/1/0', 'original')),
          isNotNull);

      // Typing it away and bringing it back must not need the first name.
      session.controller
        ..undo()
        ..redo();
      await session.save();
      await synced();
      expect(server.contentOf(page), expected);
      expect(server.uploads, hasLength(1));
    });

    test('that the server will not take are left out of the page', () async {
      final page = await sharedPage('\n');
      final problems = <String>[];
      sync.problems.stream.listen(problems.add);
      server.refuse =
          (request, _) => request.path.endsWith('/sign') ? 501 : null;
      final local = await sync.addPhoto(photo);
      await sync.edit(page,
          rebase: (_) => Delta()
            ..insert({'image': local})
            ..insert('Text'));
      await synced();
      expect(server.contentOf(page), text(' Text\n'));
      expect(problems.single, contains('Refused with 501'));
    });
  });

  group('comments', () {
    test('are shown at once, sent after their page, and can be changed',
        () async {
      server.offline = true;
      await sync.catchUp();
      final page = await sync.create(text('Hi\n'), {});
      final id = await sync.comment(page, ' Window seats? ', quote: 'Hi');
      await sync.updateComment(id, {'resolved': true});
      final shown = (await store.watchComments().first).single;
      expect((shown.text, shown.resolved), ('Window seats?', true));
      server.offline = false;
      await synced();
      expect(server.comments[id]!['resolved'], true);
      expect(server.calls.indexWhere((c) => c.endsWith('/changes')),
          lessThan(server.calls.indexOf('POST /notes/comments')));

      await sync.receiveComment(
          server.comment(page, 'Yes', id: 'reply', parent: id));
      await sync.updateComment(id, {'deleted': true});
      await synced();
      expect((await store.watchComments().first).map((c) => c.text), ['Yes']);
    });

    test('that are refused go away with a reason', () async {
      final page = await sharedPage('Hi\n');
      final theirs = server.comment(page, 'Theirs', id: 'c');
      await sync.receiveComment(theirs);
      server.refuse = (request, _) =>
          request.path.startsWith('/notes/comments') ? 403 : null;
      final problems = <String>[];
      sync.problems.stream.listen(problems.add);
      await sync.updateComment('c', {'text': 'Changed'});
      await sync.comment(page, 'New');
      await synced();
      expect((await store.watchComments().first).map((c) => c.text), ['Theirs']);
      expect(problems, hasLength(2));
    });
  });

  group('the open editor', () {
    test("undo takes back only one's own words", () async {
      final page = await sharedPage('\n');
      final session = await open(page);
      session.controller.replaceText(0, 0, 'mine', caret(4));
      await session.save();
      await synced();
      await sync.receiveChange(
          server.change(page, delta: text('theirs ')));
      await synced();
      expect(session.controller.document.toPlainText(), 'theirs mine\n');
      expect(session.controller.selection, caret(11));
      session.controller.undo();
      expect(session.controller.document.toPlainText(), 'theirs \n');
      expect(session.controller.hasUndo, isFalse);
      session.controller.redo();
      await session.save();
      await synced();
      expect(server.contentOf(page), text('theirs mine\n'));
    });

    test('in two tabs shows the same', () async {
      final page = await sharedPage('\n');
      final a = await open(page), b = await open(page);
      a.controller.replaceText(0, 0, 'left', caret(4));
      b.controller.replaceText(0, 0, 'right', caret(5));
      await Future.wait([a.save(), b.save()]);
      await synced();
      expect(a.controller.document.toDelta(), b.controller.document.toDelta());
      await synced();
      expect(server.contentOf(page), a.controller.document.toDelta());
    });

    test('keeps what was typed last when it is closed at once', () async {
      final page = await sharedPage('\n');
      final session = await open(page);
      session.controller.replaceText(0, 0, 'last words', caret(3));
      session.dispose();
      await synced();
      expect(server.contentOf(page), text('last words\n'));
    });

    test('keeps what was typed during a save when it is closed', () async {
      final page = await sharedPage('\n');
      final session = await open(page);
      session.controller.replaceText(0, 0, 'abc', caret(3));
      unawaited(session.save());
      session.controller.replaceText(3, 0, 'DEF', caret(6));
      session.dispose();
      await synced();
      expect(server.contentOf(page), text('abcDEF\n'));
    });

    test('a refused change is sent again together with what came after it',
        () async {
      final page = await sharedPage('\n');
      final session = await open(page);
      server.refuse = (request, body) =>
          '${body?['delta']}'.contains('bad') ? 422 : null;
      session.controller.replaceText(0, 0, 'bad', caret(3));
      await session.save();
      await until(() async => (await store.db.select(store.db.noteOutbox).get())
          .any((op) => op.started));
      session.controller.replaceText(3, 0, ' more', caret(8));
      await session.save();
      await until(() async =>
          (await store.watchPage(page).first)!.sendError != null);
      session.controller.replaceText(0, 3, '', caret(0));
      await session.save();
      await synced();
      expect(server.contentOf(page), text(' more\n'));
      expect((await store.watchPage(page).first)!.sendError, isNull);
    });

    test('undo removes a photo that was uploaded since', () async {
      final page = await sharedPage('one\n');
      final session = await open(page);
      final photo = await sync.addPhoto(Attachment.image(Uint8List(3),
          name: 'a.jpg', width: 1, height: 1));
      session.apply(Delta()
        ..insert({'image': photo})
        ..insert('\n'));
      await session.save();
      await synced();
      await until(() async =>
          !jsonEncode(session.content.toJson()).contains('local:'));
      session.controller.undo();
      expect(session.content, text('one\n'));
      session.controller.redo();
      await session.save();
      await synced();
      expect(server.contentOf(page), session.content);
      expect(jsonEncode(session.content.toJson()), contains('twofold/'));
    });

    test("shows the partner's cursor where it belongs", () async {
      final page = await sharedPage('one two\n');
      final session = await open(page);
      session.setPartner((base: 4, extent: 7), 1);
      expect(session.partner, (base: 4, extent: 7));
      session.controller.replaceText(0, 0, 'zero ', caret(5));
      expect(session.partner, (base: 9, extent: 12));
      expect(session.settledAt, isNull);
      await session.save();
      await synced();
      expect(session.settledAt, 2);

      // Their typing moves their cursor, before they say where it is.
      await sync.receiveChange(server.change(page,
          delta: Delta()
            ..retain(12)
            ..insert('!!')));
      await synced();
      expect(session.partner, (base: 14, extent: 14));

      // A position in a page this device doesn't have yet waits for it.
      session.setPartner((base: 1, extent: 1), 4);
      expect(session.partner, (base: 14, extent: 14));
      await sync.receiveChange(server.change(page, props: {'title': 'x'}));
      await synced();
      expect(session.partner, (base: 1, extent: 1));
      session.setPartner(null, 0);
      expect(session.partner, isNull);
    });
  });

  test('Enter at the very start with bold turned on makes a plain line',
      () async {
    final page = await sharedPage('Hi\n');
    final session = await open(page);
    session.controller
      ..formatText(0, 0, Attribute.bold)
      ..replaceText(0, 0, '\n', caret(1));
    expect(session.controller.document.toDelta(), text('\nHi\n'));
  });

  test('a chat from before the notes is kept when they are added', () async {
    final folder = await Directory.systemTemp.createTemp('notes');
    addTearDown(() => folder.delete(recursive: true));
    NativeDatabase file() => NativeDatabase(File('${folder.path}/chat.db'));
    final old = ChatDatabase(file());
    await old
        .into(old.settings)
        .insert(SettingsCompanion.insert(key: 'kept', value: 'yes'));
    for (final table in ['note_pages', 'note_outbox', 'note_comments']) {
      await old.customStatement('DROP TABLE $table');
    }
    await old.customStatement('PRAGMA user_version = 1');
    await old.close();

    final upgraded = ChatDatabase(file());
    addTearDown(upgraded.close);
    expect((await upgraded.select(upgraded.settings).get()).single.value, 'yes');
    expect(await upgraded.select(upgraded.notePages).get(), isEmpty);
    expect(await upgraded.select(upgraded.noteOutbox).get(), isEmpty);
    expect(await upgraded.select(upgraded.noteComments).get(), isEmpty);
  });

  test('tasks and plain text are read from the page', () {
    final content = Delta.fromJson(jsonDecode('''[
      {"insert": "To book\\nFlights"},
      {"insert": "\\n", "attributes": {"list": "checked"}},
      {"insert": "Transfer "}, {"insert": {"person": "7"}},
      {"insert": {"due": "2027-04-02 09:30"}},
      {"insert": "\\n", "attributes": {"list": "unchecked"}},
      {"insert": "Milk 😀 "}, {"insert": {"due": "2027-04-03"}},
      {"insert": "\\n", "attributes": {"list": "unchecked"}},
      {"insert": {"due": "someday"}}, {"insert": "Bullet"},
      {"insert": "\\n", "attributes": {"list": "bullet"}}
    ]''') as List);
    final tasks = tasksOf(content);
    expect(tasks.map((t) => (t.text, t.done, t.offset, t.length)), [
      ('Flights', true, 8, 8),
      ('Transfer', false, 16, 12),
      ('Milk 😀', false, 28, 10),
    ]);
    expect((tasks[1].personId, tasks[1].due, tasks[1].hasTime),
        (7, DateTime(2027, 4, 2, 9, 30), true));
    expect((tasks[2].due, tasks[2].hasTime), (DateTime(2027, 4, 3), false));
    expect(formatDue(tasks[1].due!, hasTime: true), '2027-04-02 09:30');
    expect(formatDue(tasks[2].due!, hasTime: false), '2027-04-03');
    expect(plainTextOf(content),
        'To book\nFlights\nTransfer\nMilk 😀\nBullet\n');
  });
}
