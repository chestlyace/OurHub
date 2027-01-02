import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/app.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/notes/presentation/note_editor.dart';
import 'package:ourhub/features/notes/presentation/task_row.dart';
import 'package:ourhub/routing/app_lock.dart';
import 'package:ourhub/routing/app_router.dart';
import 'package:ourhub/shared/widgets/reveal.dart';
import 'package:ourhub/shared/widgets/tick.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/chat_overrides.dart';
import '../../support/fake_chat_server.dart';
import '../../support/fake_notes_server.dart';

/// Ana (1) is using the app and Ben (2) is the partner.
void main() {
  late FakeNotesServer server;
  late FakeRealtime realtime;
  late ProviderContainer container;

  setUp(() {
    server = FakeNotesServer();
    SharedPreferences.setMockInitialValues(
        {'access_token': 'token', 'user_id': 1});
  });

  Future<void> settle(WidgetTester tester, [int steps = 20]) async {
    for (var i = 0; i < steps; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> start(WidgetTester tester,
      {Size size = const Size(390, 800), String? page}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [
      ...chatOverrides(notes: server, onRealtime: (r) => realtime = r),
      apiClientProvider.overrideWithValue(FakeChatServer().dioFor(1)),
      appLockProvider.overrideWithValue(AppLock()..unlock()),
      homeTabProvider.overrideWith((ref) => HomeTab.notes),
      coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
            couple: Couple(
              id: 1,
              inviteCode: 'ABC123',
              accentColor: '#adc6ff',
              createdAt: DateTime.utc(2026),
            ),
            user: const OurUser(
                id: 1, name: 'Ana', role: 'owner', favoriteColor: '#FF6B6B'),
            partner: const OurUser(
                id: 2, name: 'Ben', role: 'partner', favoriteColor: '#4D96FF'),
          )),
    ]);
    addTearDown(container.dispose);
    container.read(appRouterProvider).go('/home');
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()));
    await settle(tester);
    realtime.open();
    server.onNews.add((message) => realtime.onMessage(message));
    await settle(tester);
    if (page != null) {
      await tester.tap(find.text(page).first);
      await settle(tester);
    }
  }

  void add(String id, String title,
      {List<(String, Map<String, dynamic>?)> lines = const [('', null)],
      Map<String, dynamic> props = const {},
      int author = 2}) {
    final delta = Delta();
    for (final (text, attributes) in lines) {
      if (text.isNotEmpty) delta.insert(text);
      delta.insert('\n', attributes);
    }
    server.change(id,
        delta: delta, props: {'title': title, ...props}, author: author);
  }

  const todo = {'list': 'unchecked'}, done = {'list': 'checked'};
  String textOf(String page) => plainTextOf(server.contentOf(page));
  List<(String, bool)> tasks(String page) => [
        for (final task in tasksOf(server.contentOf(page)))
          (task.text, task.done)
      ];
  QuillController editor(WidgetTester tester) =>
      tester.widget<QuillEditor>(find.byType(QuillEditor)).controller;

  /// Like the keyboard would, where the cursor is.
  void type(WidgetTester tester, String text) {
    final controller = editor(tester);
    final at = controller.selection.start;
    controller.replaceText(at, controller.selection.end - at, text,
        TextSelection.collapsed(offset: at + text.length));
  }

  Future<void> focus(WidgetTester tester, {int? at}) async {
    tester.widget<QuillEditor>(find.byType(QuillEditor)).focusNode.requestFocus();
    await tester.pump();
    if (at != null) {
      editor(tester).updateSelection(
          TextSelection.collapsed(offset: at), ChangeSource.local);
    }
    await settle(tester);
  }

  group('the list', () {
    testWidgets('shows pages with progress, and filters them', (tester) async {
      add('a', 'Run 10 km',
          lines: [('Warm up', done), ('Run', todo), ('Rest', todo)],
          props: {'owner_id': 1, 'period': 'monthly'});
      add('b', 'Read a book', props: {'owner_id': 2, 'period': 'weekly'});
      add('c', 'Lisbon', lines: [('Find a hotel', null)]);
      await start(tester);
      expect(find.text('OurNotes'), findsOneWidget);
      expect(find.text('1 of 3'), findsOneWidget);
      expect(find.text('Find a hotel'), findsOneWidget);

      Future<void> expectPages(String tap, List<String> titles) async {
        await tester.tap(find.text(tap).first);
        await settle(tester, 4);
        for (final title in ['Run 10 km', 'Read a book', 'Lisbon']) {
          expect(find.text(title),
              titles.contains(title) ? findsOneWidget : findsNothing,
              reason: '$title after $tap');
        }
      }

      await expectPages('Mine', ['Run 10 km']);
      await expectPages('Ben’s', ['Read a book']);
      await expectPages('Ours', ['Lisbon']);
      await expectPages('All', ['Run 10 km', 'Read a book', 'Lisbon']);
      await expectPages('Weekly', ['Read a book']);
    });

    testWidgets('search looks inside the pages', (tester) async {
      add('a', 'Trip', lines: [('First', null), ('Buy an adapter', null)]);
      add('b', 'Food');
      await start(tester);
      await tester.enterText(find.byType(TextField).first, 'adapter');
      await settle(tester, 4);
      expect(find.text('Buy an adapter'), findsOneWidget);
      expect(find.text('Food'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'nothing like it');
      await settle(tester, 4);
      expect(find.text('No page matches.'), findsOneWidget);
    });

    testWidgets('a due task is ticked from the list, and back', (tester) async {
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day - 1);
      final day = '${yesterday.year}-'
          '${'${yesterday.month}'.padLeft(2, '0')}-'
          '${'${yesterday.day}'.padLeft(2, '0')}';
      server.change('a',
          delta: Delta()
            ..insert('Visa ')
            ..insert({'due': day})
            ..insert('\n', todo),
          props: {'title': 'Trip'});
      await start(tester);
      expect(find.text('DUE SOON'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      await tester.tap(find.byType(Tick));
      await settle(tester);
      expect(tasks('a'), [('Visa', true)]);
      expect(find.text('DUE SOON'), findsNothing);
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(tasks('a'), [('Visa', false)]);
    });

    testWidgets('a ticked task shows its check while it closes',
        (tester) async {
      final now = DateTime.now();
      final day = '${now.year}-${'${now.month}'.padLeft(2, '0')}-'
          '${'${now.day}'.padLeft(2, '0')}';
      final delta = Delta();
      for (final name in ['Visa', 'Bags']) {
        delta
          ..insert('$name ')
          ..insert({'due': day})
          ..insert('\n', todo);
      }
      server.change('a', delta: delta, props: {'title': 'Trip'});
      await start(tester);
      Finder tick(String name) => find.descendant(
          of: find.ancestor(
              of: find.text(name), matching: find.byType(TaskRow)),
          matching: find.byType(Tick));
      final rows = find.byType(ColumnItems<(NotePage, NoteTask)>);
      final height = tester.getSize(rows).height;
      await tester.tap(tick('Visa'));
      await tester.pump();
      expect(tester.widget<Tick>(tick('Visa')).done, isTrue);
      expect(tester.widget<Tick>(tick('Bags')).done, isFalse);
      await settle(tester);
      expect(find.descendant(of: rows, matching: find.text('Visa')),
          findsNothing);
      expect(tester.getSize(rows).height, height / 2);
    });

    testWidgets('says who is writing', (tester) async {
      add('a', 'Trip');
      await start(tester);
      server.change('a', delta: Delta()..insert('Hello'));
      await settle(tester);
      expect(find.text('Ben is writing…'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      await settle(tester);
      expect(find.text('Ben is writing…'), findsNothing);
      expect(find.text('Hello'), findsOneWidget);
    });

    testWidgets('a template makes a new page with its tasks', (tester) async {
      await start(tester);
      expect(find.textContaining('Nothing here yet'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.add));
      await settle(tester);
      await tester.tap(find.text('Trip'));
      await settle(tester, 30);
      expect(find.byType(NoteEditor), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Lisbon');
      await settle(tester);
      final page = server.changes.first['page_id'] as String;
      expect(server.propsOf(page), containsPair('title', 'Lisbon'));
      expect(server.propsOf(page), containsPair('kind', 'trip'));
      expect(textOf(page), contains('Packing list'));
      expect(tasks(page), contains(('Chargers', false)));
    });

    testWidgets('a deleted page can be brought back', (tester) async {
      add('a', 'Trip');
      add('b', 'Old', props: {'deleted': true});
      await start(tester);
      expect(find.text('Old'), findsNothing);
      await tester.tap(find.text('Recently deleted'));
      await settle(tester);
      await tester.tap(find.text('Bring back'));
      await settle(tester);
      expect(server.propsOf('b')['deleted'], isFalse);
    });
  });

  group('a page', () {
    testWidgets('is saved as it is typed', (tester) async {
      add('a', 'Trip', lines: [('Hello', null)]);
      await start(tester, page: 'Trip');
      await focus(tester, at: 5);
      type(tester, ' Ben');
      await settle(tester);
      expect(textOf('a'), 'Hello Ben\n');
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('keeps what is typed offline and says so', (tester) async {
      add('a', 'Trip', lines: [('Hello', null)]);
      await start(tester, page: 'Trip');
      server.offline = true;
      realtime.connected.value = false;
      await focus(tester, at: 5);
      type(tester, '!');
      await settle(tester);
      expect(find.text('Saved on this device'), findsOneWidget);
      server.offline = false;
      realtime.open();
      await settle(tester);
      expect(textOf('a'), 'Hello!\n');
      expect(find.text('Saved'), findsOneWidget);
    });

    testWidgets('takes in what the partner writes around the cursor',
        (tester) async {
      add('a', 'Trip', lines: [('Hello', null)]);
      await start(tester, page: 'Trip');
      await focus(tester, at: 5);
      server.change('a', delta: Delta()..insert('Oh. '));
      await settle(tester);
      expect(editor(tester).document.toPlainText(), 'Oh. Hello\n');
      expect(editor(tester).selection.baseOffset, 9);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('leaves the focus where it is when the page changes',
        (tester) async {
      add('a', 'Trip', lines: [('Pack', todo)]);
      await start(tester, page: 'Trip');
      final focus =
          tester.widget<QuillEditor>(find.byType(QuillEditor)).focusNode;
      server.change('a', delta: Delta()..insert('Un'));
      await settle(tester);
      expect(editor(tester).document.toPlainText(), 'UnPack\n');
      expect(focus.hasFocus, isFalse);
      expect(find.textContaining('UnPack', findRichText: true), findsWidgets);

      await tester.tap(find.byIcon(Icons.drag_indicator));
      await settle(tester);
      await tester.tap(find.text('Ben').last);
      await settle(tester);
      expect(focus.hasFocus, isFalse);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Move up'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('the / menu adds a task with the keyboard', (tester) async {
      add('a', 'Trip');
      await start(tester, page: 'Trip');
      await focus(tester, at: 0);
      type(tester, '/');
      await settle(tester, 6);
      expect(find.text('Numbered list'), findsOneWidget);
      type(tester, 'head');
      await settle(tester, 6);
      expect(find.text('Numbered list'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester, 6);
      expect(find.text('Small heading'), findsNothing);
      editor(tester).replaceText(
          0, 5, '', const TextSelection.collapsed(offset: 0));
      await settle(tester, 6);
      type(tester, '/');
      await settle(tester, 6);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester, 6);
      type(tester, 'Pack');
      await settle(tester);
      expect(tasks('a'), [('Pack', false)]);
      expect(find.text('0 of 1 done'), findsOneWidget);
    });

    for (final kind in [PointerDeviceKind.touch, PointerDeviceKind.mouse]) {
      testWidgets('tasks are ticked, dragged and deleted by ${kind.name}',
          (tester) async {
        add('a', 'Trip', lines: [('One', todo), ('Two', todo), ('Three', todo)]);
        await start(tester, page: 'Trip');
        await tester.tap(find.byIcon(Icons.check_box_outline_blank).at(1));
        await settle(tester);
        expect(tasks('a'), [('One', false), ('Two', true), ('Three', false)]);

        final handles = find.byIcon(Icons.drag_indicator);
        final gesture = await tester.startGesture(
            tester.getCenter(handles.at(0)),
            kind: kind);
        final end = tester.getBottomLeft(handles.at(2)) + const Offset(40, 8);
        for (var i = 1; i <= 10; i++) {
          await gesture.moveTo(Offset.lerp(
              tester.getCenter(handles.at(0)), end, i / 10)!);
          await tester.pump(const Duration(milliseconds: 20));
        }
        await gesture.up();
        await settle(tester);
        expect(tasks('a'), [('Two', true), ('Three', false), ('One', false)]);

        await tester.tap(find.byIcon(Icons.drag_indicator).first);
        await settle(tester);
        await tester.tap(find.text('Delete'));
        await settle(tester);
        expect(tasks('a'), [('Three', false), ('One', false)]);
        await tester.tap(find.text('Undo'));
        await settle(tester);
        expect(tasks('a'), [('Two', true), ('Three', false), ('One', false)]);
      });
    }

    testWidgets('the task sheet stays with its task', (tester) async {
      add('a', 'Trip', lines: [('One', todo), ('Two', todo), ('Three', todo)]);
      await start(tester, page: 'Trip');
      await tester.tap(find.byIcon(Icons.drag_indicator).last);
      await settle(tester);
      await tester.tap(find.text('Move up'));
      await tester.tap(find.text('Move up'));
      await settle(tester);
      expect(tasks('a').map((t) => t.$1), ['Three', 'One', 'Two']);
      // What the partner sets meanwhile stays.
      server.change('a',
          delta: Delta()
            ..insert('New')
            ..insert('\n', todo)
            ..retain(5)
            ..insert({'due': '2027-05-01'}));
      await settle(tester);
      await tester.tap(find.text('Ben').last);
      await settle(tester);
      final three = tasksOf(server.contentOf('a'))[1];
      expect((three.text, three.personId, three.due),
          ('Three', 2, DateTime(2027, 5)));
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(tasks('a').map((t) => t.$1), ['New', 'One', 'Two']);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a task the partner deletes is not mistaken for the next one',
        (tester) async {
      add('a', 'Trip', lines: [('One', todo), ('Two', todo), ('Three', todo)]);
      await start(tester, page: 'Trip');
      await tester.tap(find.byIcon(Icons.drag_indicator).first);
      await settle(tester);
      server.change('a', delta: Delta()..delete(4));
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      expect(tasks('a').map((t) => t.$1), ['Two', 'Three']);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a drag follows its task while the partner writes',
        (tester) async {
      add('a', 'Trip', lines: [('One', todo), ('Two', todo), ('Three', todo)]);
      await start(tester, page: 'Trip');
      final handles = find.byIcon(Icons.drag_indicator);
      final from = tester.getCenter(handles.at(1));
      final gesture = await tester.startGesture(from);
      server.change('a',
          delta: Delta()
            ..insert('New')
            ..insert('\n', todo));
      await settle(tester);
      final to = tester.getBottomLeft(handles.at(2)) + const Offset(40, 2);
      await gesture.moveTo(Offset.lerp(from, to, 0.5)!);
      await tester.pump();
      await gesture.moveTo(tester.getTopLeft(handles.at(0)));
      await tester.pump();
      // Exactly where it would land.
      server.change('a', delta: Delta()..insert('abc'));
      await settle(tester);
      await gesture.up();
      await settle(tester);
      expect(tasks('a').map((t) => t.$1), ['Two', 'abcNew', 'One', 'Three']);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a deleted task comes back after the page was closed',
        (tester) async {
      add('a', 'Trip', lines: [('One', todo), ('Two', todo), ('Three', todo)]);
      await start(tester, page: 'Trip');
      await tester.tap(find.byIcon(Icons.drag_indicator).at(1));
      await settle(tester);
      await tester.tap(find.text('Delete'));
      await settle(tester);
      await tester.tap(find.byTooltip('Back to all pages'));
      await settle(tester, 24);
      server.change('a',
          delta: Delta()
            ..insert('New')
            ..insert('\n', todo));
      await settle(tester);
      await tester.tap(find.text('Undo').last);
      await settle(tester);
      expect(tasks('a').map((t) => t.$1), ['New', 'One', 'Two', 'Three']);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('says so when the partner deletes the page', (tester) async {
      add('a', 'Trip', lines: [('One', null)]);
      await start(tester, page: 'Trip');
      server.change('a', props: {'deleted': true});
      await settle(tester);
      expect(find.text('This page was deleted'), findsOneWidget);
      await tester.tap(find.text('Bring back'));
      await settle(tester);
      expect(server.propsOf('a')['deleted'], isFalse);
      expect(find.text('This page was deleted'), findsNothing);
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('a task gets a person and a day', (tester) async {
      add('a', 'Trip', lines: [('Pack', todo)]);
      await start(tester, page: 'Trip');
      await tester.tap(find.byIcon(Icons.drag_indicator));
      await settle(tester);
      await tester.tap(find.text('Ben').last);
      await settle(tester);
      await tester.tap(find.text('Tomorrow'));
      await settle(tester);
      final task = tasksOf(server.contentOf('a')).single;
      expect((task.text, task.personId, task.hasTime), ('Pack', 2, false));
      expect(task.due!.isAfter(DateTime.now()), isTrue);
    });

    testWidgets('ticked things sink in a shopping list', (tester) async {
      add('a', 'Food', props: {
        'kind': 'shopping'
      }, lines: [
        ('Market', {'header': 2}),
        ('Eggs', todo),
        ('Milk', todo),
        ('Pharmacy', {'header': 2}),
        ('Plasters', todo),
      ]);
      await start(tester, page: 'Food');
      await tester.tap(find.byIcon(Icons.check_box_outline_blank).first);
      await settle(tester);
      expect(textOf('a'), 'Market\nMilk\nEggs\nPharmacy\nPlasters\n');
      expect(tasks('a'), [('Milk', false), ('Eggs', true), ('Plasters', false)]);
    });

    testWidgets('selected words get a comment, a reply and a tick',
        (tester) async {
      add('a', 'Trip', lines: [('See the castle', null)]);
      await start(tester, page: 'Trip');
      await focus(tester);
      editor(tester).updateSelection(
          const TextSelection(baseOffset: 8, extentOffset: 14),
          ChangeSource.local);
      await settle(tester, 4);
      await tester.tap(find.byTooltip('Comments'));
      await settle(tester);
      await tester.enterText(
          find.widgetWithText(TextField, 'Comment on these words'), 'Which?');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await settle(tester);
      final comment = server.comments.values.single;
      expect((comment['text'], comment['quote']), ('Which?', 'castle'));
      expect(deltaToJson(server.contentOf('a')),
          contains(NoteComment.attributeFor(comment['id'] as String)));

      server.comment('a', 'The old one', id: 'r', parent: comment['id'] as String);
      await settle(tester);
      expect(find.text('The old one'), findsOneWidget);
      await tester.tap(find.text('Mark as done'));
      await settle(tester);
      expect(server.comments[comment['id']]!['resolved'], isTrue);
      expect(find.text('Show what is done (1)'), findsOneWidget);
    });

    testWidgets('an earlier version comes back', (tester) async {
      add('a', 'Trip', lines: [('First', null)]);
      server.change('a', delta: Delta()..delete(5)..insert('Second'));
      await start(tester, page: 'Trip');
      await tester.tap(find.byTooltip('Earlier versions'));
      await settle(tester);
      expect(find.byType(ListTile), findsNWidgets(2));
      await tester.tap(find.byType(ListTile).last);
      await settle(tester);
      expect(
          tester
              .getTopLeft(find.descendant(
                  of: find.byType(QuillEditor).last,
                  matching: find.text('First', findRichText: true)))
              .dy,
          lessThan(150));
      await tester.tap(find.text('Bring back'));
      await settle(tester);
      expect(textOf('a'), 'First\n');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.byType(ListTile), findsNWidgets(3));
    });

    testWidgets('undoing a restore leaves what was written since',
        (tester) async {
      add('a', 'Trip', lines: [('First', null)]);
      server.change('a', delta: Delta()..delete(5)..insert('Second'));
      await start(tester, page: 'Trip', size: const Size(1200, 800));
      await tester.tap(find.byTooltip('Earlier versions'));
      await settle(tester);
      await tester.tap(find.byType(ListTile).last);
      await settle(tester);
      await tester.tap(find.text('Bring back'));
      await settle(tester);
      server.change('a',
          delta: Delta()
            ..retain(5)
            ..insert(' of all'));
      await settle(tester, 10);
      expect(textOf('a'), 'First of all\n');
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(textOf('a'), 'Second of all\n');
      await tester.pump(const Duration(seconds: 6));
    });

    testWidgets('becomes a template of both', (tester) async {
      add('a', 'Camping', lines: [('Tent', done)]);
      await start(tester, page: 'Camping');
      await tester.tap(find.byTooltip('More'));
      await settle(tester);
      await tester.tap(find.text('Save as template'));
      await settle(tester);
      final page = server.changes.last['page_id'] as String;
      expect(server.propsOf(page)['is_template'], isTrue);
      expect(tasks(page), [('Tent', false)]);
    });

    testWidgets('links lead to another page', (tester) async {
      add('b', 'Packing');
      server.change('a',
          delta: Delta()
            ..insert({'page': 'b'})
            ..insert('\n'),
          props: {'title': 'Trip'});
      await start(tester, page: 'Trip');
      await tester.tap(find.descendant(
          of: find.byType(QuillEditor), matching: find.text('Packing')));
      await settle(tester);
      expect(
          tester.widget<NoteEditor>(find.byType(NoteEditor).last).pageId, 'b');
    });

    testWidgets('tells the partner where the user is, and that they left',
        (tester) async {
      add('a', 'Trip', lines: [('Hello', null)]);
      await start(tester, page: 'Trip');
      await focus(tester, at: 3);
      expect(realtime.notes.last,
          {'page': 'a', 'base': 3, 'extent': 3, 'rev': 1});
      await tester.tap(find.byTooltip('Back to all pages'));
      await settle(tester);
      expect(realtime.notes.last, isNull);
    });

    testWidgets('an alert about another page leads there', (tester) async {
      const id = '11111111-2222-3333-4444-555555555555';
      add(id, 'Trip');
      add('b', 'Food');
      await start(tester, page: 'Food');
      realtime.onMessage({
        'type': 'note_alert',
        'quiet': true,
        'alert': {
          'rev': 9,
          'page_id': id,
          'kind': 'task',
          'page_title': 'Trip',
          'author_name': 'Ben',
          'text': 'Pack',
        },
      });
      await settle(tester);
      expect(find.text('Ben gave you a task: Pack · Trip'), findsOneWidget);
      await tester.tap(find.text('Open'));
      await settle(tester);
      expect(
          tester.widget<NoteEditor>(find.byType(NoteEditor).last).pageId, id);
    });
  });

  for (final width in [320.0, 375.0, 768.0, 1024.0, 1280.0, 1920.0]) {
    testWidgets('fits a window $width wide', (tester) async {
      const title = 'A page with quite a long title that goes on and on';
      add('a', title,
          props: {
            'owner_id': 2,
            'period': 'monthly',
            'deadline': '2027-02-01',
            'reminder_cadence': 'weekly',
          },
          lines: [
            for (var i = 0; i < 30; i++)
              ('A task with enough words to need more than one line $i', todo),
          ]);
      await start(tester, size: Size(width, 700));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(title).first);
      await settle(tester);
      expect(find.byType(QuillEditor), findsOneWidget);
      // The text starts right below the bar.
      final inPage = find.descendant(
          of: find.byType(NoteEditor), matching: find.byType(EditableText));
      expect(tester.getTopLeft(inPage.first).dy,
          lessThan(80));
      expect(find.text('OurNotes'), width < 900 ? anything : findsOneWidget);
      await focus(tester, at: 0);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.drag_indicator).first,
          warnIfMissed: false);
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
