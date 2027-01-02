import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/app.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';
import 'package:ourhub/features/journal/data/voice_recorder.dart';
import 'package:ourhub/features/journal/presentation/long_entry_screen.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_choices.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_panel.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_text.dart';
import 'package:ourhub/routing/app_lock.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/glass_nav_bar.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/chat_overrides.dart';
import '../../support/chat_test_store.dart';
import '../../support/fake_chat_server.dart';

/// Takes as long to start as a phone that was asleep.
class _SlowRecorder extends VoiceRecorder {
  bool _recording = false;

  @override
  bool get isRecording => _recording;

  @override
  Future<void> start() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    _recording = true;
    notifyListeners();
  }

  @override
  Future<void> cancel() async {
    _recording = false;
    notifyListeners();
  }
}

/// Ana (1) is using the app and Ben (2) is the partner.
void main() {
  late FakeChatServer server;
  late ChatStore store;
  late FakeRealtime realtime;

  setUp(() {
    server = FakeChatServer();
    SharedPreferences.setMockInitialValues(
        {'access_token': 'token', 'user_id': 1});
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> open(WidgetTester tester,
      {Size size = const Size(390, 800)}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // With "AM" the test font leaves no room for the time beside the text.
    tester.platformDispatcher.alwaysUse24HourFormatTestValue = true;
    addTearDown(
        tester.platformDispatcher.clearAlwaysUse24HourTestValue);
    store = memoryChatStore();
    final container = ProviderContainer(overrides: [
      ...chatOverrides(store: store, onRealtime: (r) => realtime = r),
      apiClientProvider.overrideWithValue(server.dioFor(1)),
      appLockProvider.overrideWithValue(AppLock()..unlock()),
      homeTabProvider.overrideWith((ref) => HomeTab.journal),
      voiceRecorderProvider.overrideWith((ref) => _SlowRecorder()),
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
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp(theme: AppTheme.current, home: const HomeShell()),
    ));
    await settle(tester);
    realtime.open();
    server.onEntry =
        (entry) => realtime.onMessage({'type': 'entry', 'entry': entry});
    await settle(tester);
  }

  Finder box() => find.byWidgetPredicate((w) =>
      w is TextField &&
      const ['Message', 'Add a caption'].contains(w.decoration?.hintText));

  Finder tick(String label) =>
      find.byWidgetPredicate((w) => w is Icon && w.semanticLabel == label);

  /// More than fit on a screen, from an hour ago.
  void addMany(int count) {
    final start = DateTime.now().subtract(const Duration(hours: 1));
    for (var i = 1; i <= count; i++) {
      server.add('Message $i',
          author: 1 + i % 2, at: start.add(Duration(seconds: i)));
    }
  }

  testWidgets('shows both sides, the partner and the streak', (tester) async {
    server.add('Good morning', author: 2);
    server.add('Hello you', author: 1, extra: {'mood': 'happy'});
    await open(tester);
    expect(find.text('Ben'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Happy'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Good morning')).dx, lessThan(100));
    expect(tester.getTopRight(find.text('Hello you')).dx, greaterThan(250));
    expect(tester.getTopLeft(find.text('Good morning')).dy,
        lessThan(tester.getTopLeft(find.text('Hello you')).dy));
  });

  testWidgets('an empty journal invites to write', (tester) async {
    await open(tester);
    expect(find.text('This is the start of your journal'), findsOneWidget);
    await tester.enterText(box(), 'First');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester);
    expect(find.text('First'), findsOneWidget);
  });

  testWidgets('a message goes from waiting to read', (tester) async {
    await open(tester);
    server.offline = true;
    await tester.enterText(box(), 'On my way');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('On my way'), findsOneWidget);
    expect(tick('Waiting to send'), findsOneWidget);

    server.offline = false;
    await tester.pump(const Duration(seconds: 3));
    await settle(tester);
    expect(tick('Sent'), findsOneWidget);
    final id = server.entries.single['id'];
    Map<String, dynamic> receipt(int delivered, int read) => {
          'type': 'receipt',
          'user_id': 2,
          'delivered_id': delivered,
          'read_id': read,
        };
    realtime.onMessage(receipt(id as int, 0));
    await settle(tester);
    expect(tick('Delivered'), findsOneWidget);
    realtime.onMessage(receipt(id, id));
    await settle(tester);
    expect(tick('Read'), findsOneWidget);
  });

  testWidgets('a slow finger scrolls up and back down', (tester) async {
    addMany(60);
    await open(tester);
    final position = tester
        .state<ScrollableState>(find.descendant(
            of: find.byType(CustomScrollView).first,
            matching: find.byType(Scrollable)))
        .position;
    final end = position.pixels;

    Future<void> move(double step) async {
      final finger = await tester.startGesture(
          tester.getCenter(find.byType(CustomScrollView).first));
      for (var i = 0; i < 50; i++) {
        await finger.moveBy(Offset(0, step));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await finger.up();
      await settle(tester);
    }

    await move(5);
    expect(position.pixels, greaterThan(end + 200));
    await move(-5);
    expect(position.pixels, closeTo(end, 48));
  });

  testWidgets('the newest message stays in view when the keyboard opens',
      (tester) async {
    addMany(60);
    await open(tester);
    await tester.drag(
        find.byType(CustomScrollView).first, const Offset(0, 50));
    await settle(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await settle(tester);
    final list = tester.getRect(find.byType(CustomScrollView).first);
    expect(tester.getBottomLeft(find.text('Message 60')).dy,
        inInclusiveRange(list.bottom - 48, list.bottom));
  });

  testWidgets('nothing moves while reading back', (tester) async {
    addMany(60);
    await open(tester);
    expect(find.text('Message 60'), findsOneWidget);
    await tester.drag(find.text('Message 58'), const Offset(0, 900));
    await settle(tester);
    final reading = find.textContaining('Message').evaluate().elementAt(4);
    final text = find.text((reading.widget as Text).data!);
    final before = tester.getTopLeft(text);

    server.add('New one');
    server.add('New two, which is long ' * 12);
    server.change(59, {
      'reactions': [
        {'user_id': 2, 'emoji': '❤️'}
      ]
    });
    await settle(tester);
    expect(tester.getTopLeft(text), before);
    expect(find.text('New one'), findsNothing);

    await tester.tap(find.bySemanticsLabel('2 new messages'));
    await settle(tester);
    expect(find.textContaining('New two'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('new messages')), findsNothing);
    expect(server.receipts[1]?['read_id'], 62);
  });

  testWidgets('a new message slides in when at the end', (tester) async {
    addMany(40);
    await open(tester);
    final last = tester.getBottomLeft(find.text('Message 40')).dy;
    server.add('Newest');
    await settle(tester);
    expect(tester.getBottomLeft(find.text('Newest')).dy, closeTo(last, 1));
    expect(server.receipts[1]?['read_id'], 41);
  });

  testWidgets('older messages load on the way back, without gaps',
      (tester) async {
    addMany(260);
    await open(tester);
    final seen = <int>{};
    for (var i = 0; i < 90 && !seen.contains(1); i++) {
      for (final element in find.textContaining('Message ').evaluate()) {
        seen.add(int.parse((element.widget as Text).data!.split(' ').last));
      }
      await tester.drag(
          find.byType(CustomScrollView).first, const Offset(0, 400));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(seen, {for (var i = 1; i <= 260; i++) i});
  });

  testWidgets('a reply shows what it answers, and leads there',
      (tester) async {
    addMany(50);
    await open(tester);
    await tester.longPress(find.text('Message 49'));
    await settle(tester);
    await tester.tap(find.text('Reply'));
    await settle(tester);
    await tester.enterText(box(), 'Yes!');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester);
    expect(server.entries.last['reply_to_id'], 49);
    expect(find.text('Message 49'), findsNWidgets(2));

    server.add('And this?', extra: {'reply_to_id': 5});
    await settle(tester);
    await tester.tap(find.text('Message 5'));
    await settle(tester);
    expect(find.text('Message 4'), findsOneWidget);
    expect(find.text('Message 6'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('swiping right replies', (tester) async {
    server.add('Dinner at 8?');
    await open(tester);
    await tester.drag(find.text('Dinner at 8?'), const Offset(120, 0));
    await settle(tester);
    expect(find.text('Dinner at 8?'), findsNWidgets(2));
    expect(find.text('Reply'), findsOneWidget);
  });

  testWidgets('react, edit and delete reach the server', (tester) async {
    server.add('Helo', author: 1);
    await open(tester);
    await tester.longPress(find.text('Helo'));
    await settle(tester);
    await tester.tap(find.text('👍'));
    await settle(tester);
    expect(server.entries.single['reactions'], [
      {'user_id': 1, 'emoji': '👍'}
    ]);

    await tester.longPress(find.text('Helo'));
    await settle(tester);
    await tester.tap(find.text('Edit'));
    await settle(tester);
    await tester.enterText(box(), 'Hello');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester);
    expect(server.entries.single['text'], 'Hello');
    expect(find.textContaining('edited'), findsOneWidget);

    await tester.longPress(find.text('Hello'));
    await settle(tester);
    await tester.tap(find.text('Delete'));
    await settle(tester);
    expect(find.textContaining('both of you'), findsOneWidget);
    await tester.tap(find.text('Delete').last);
    await settle(tester);
    expect(server.entries.single['deleted'], isTrue);
    expect(find.text('Hello'), findsNothing);
  });

  group('emojis', () {
    setUp(EmojiChoices.forget);

    Finder emoji(String emoji) => find.descendant(
        of: find.byType(EmojiPanel),
        matching: find
            .byWidgetPredicate((w) => w is EmojiImage && w.emoji == emoji));
    String written(WidgetTester tester) =>
        tester.widget<TextField>(box()).controller!.text;
    bool focused(WidgetTester tester) =>
        tester.widget<TextField>(box()).focusNode!.hasFocus;

    testWidgets('are written and sent from the panel', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      await tester.tap(emoji('😂'));
      await tester.tap(emoji('😀'));
      await settle(tester);
      expect(written(tester), '😂😀');
      expect(realtime.typed, greaterThan(0));
      await tester.tap(find.byTooltip('Delete'));
      await settle(tester);
      expect(written(tester), '😂');
      await tester.tap(find.bySemanticsLabel('Send'));
      await settle(tester);
      expect(server.entries.single['text'], '😂');
      expect(find.byType(EmojiPanel), findsOneWidget);
    });

    testWidgets('give way to the keyboard, photos and back', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      expect(focused(tester), isFalse);
      await tester.tap(find.byTooltip('Keyboard'));
      await settle(tester);
      expect(find.byType(EmojiPanel), findsNothing);
      expect(focused(tester), isTrue);

      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      await tester.tap(find.byTooltip('Photos, moods and more'));
      await settle(tester);
      expect(find.byType(EmojiPanel), findsNothing);
      expect(find.text('Add a mood'), findsOneWidget);

      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      expect(find.text('Add a mood'), findsNothing);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.byType(EmojiPanel), findsNothing);
      expect(box(), findsOneWidget);
    });

    testWidgets('can be added to a message being edited', (tester) async {
      server.add('Yes', author: 1);
      await open(tester);
      await tester.longPress(find.text('Yes'));
      await settle(tester);
      await tester.tap(find.text('Edit'));
      await settle(tester);
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      await tester.tap(emoji('😂'));
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Send'));
      await settle(tester);
      expect(server.entries.single['text'], 'Yes😂');
    });

    testWidgets('leave the cursor in the box on a computer', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      await open(tester, size: const Size(1200, 800));
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      await tester.tap(find.byTooltip('Food & Drink'));
      await settle(tester);
      await tester.tap(emoji('🍇'), kind: PointerDeviceKind.mouse);
      await settle(tester);
      expect(focused(tester), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(server.entries.single['text'], '🍇');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('make room for the keyboard when replying', (tester) async {
      server.add('Helo');
      await open(tester, size: const Size(390, 664));
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      await tester.longPress(find.text('Helo'));
      await settle(tester);
      await tester.tap(find.text('Reply'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await settle(tester);
      expect(focused(tester), isTrue);
      expect(find.byType(EmojiPanel), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('leave the tab bar when the app locks', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      expect(find.byType(GlassNavBar), findsNothing);
      final container = ProviderScope.containerOf(
          tester.element(find.byType(HomeShell)));
      Future<void> show(Widget home) async {
        await tester.pumpWidget(UncontrolledProviderScope(
          container: container,
          child: MaterialApp(theme: AppTheme.current, home: home),
        ));
        await settle(tester);
      }

      await show(const SizedBox());
      await show(const HomeShell(key: Key('unlocked')));
      expect(find.byType(EmojiPanel), findsNothing);
      expect(find.byType(GlassNavBar), findsOneWidget);
    });

    testWidgets('step aside for a voice note', (tester) async {
      await open(tester);
      await tester.tap(find.byTooltip('Emojis'));
      await settle(tester);
      await tester.tap(find.byIcon(Icons.mic));
      await settle(tester);
      await settle(tester);
      expect(find.byTooltip('Delete recording'), findsOneWidget);
      expect(find.byType(EmojiPanel), findsNothing);
      await tester.tap(find.byTooltip('Delete recording'));
      await settle(tester);
    });

    testWidgets('reach a message that scrolled away meanwhile',
        (tester) async {
      addMany(40);
      await open(tester);
      await tester.longPress(find.text('Message 39'));
      await settle(tester);
      await tester.tap(find.byTooltip('More reactions'));
      await settle(tester);
      for (var i = 0; i < 30; i++) {
        server.add('New $i');
      }
      await settle(tester);
      expect(find.text('Message 39', skipOffstage: false), findsNothing);
      await tester.tap(emoji('😀'));
      await settle(tester);
      expect(server.entries[38]['reactions'], [
        {'user_id': 1, 'emoji': '😀'}
      ]);
    });

    testWidgets('can all be reactions', (tester) async {
      server.add('Helo');
      await open(tester);
      await tester.longPress(find.text('Helo'));
      await settle(tester);
      await tester.tap(find.byTooltip('More reactions'));
      await settle(tester);
      expect(find.byTooltip('Delete'), findsNothing);
      await tester.tap(emoji('😀'));
      await settle(tester);
      expect(find.byType(EmojiPanel), findsNothing);
      expect(server.entries.single['reactions'], [
        {'user_id': 1, 'emoji': '😀'}
      ]);

      await tester.longPress(find.text('Helo'));
      await settle(tester);
      await tester.tap(find.text('😀').last);
      await settle(tester);
      expect(server.entries.single['reactions'], isEmpty);
    });

    testWidgets('fit the menu of a mouse', (tester) async {
      server.add('Helo', extra: {
        'reactions': [
          {'user_id': 1, 'emoji': '😀'}
        ],
      });
      await open(tester, size: const Size(1200, 800));
      await tester.tap(find.text('Helo'), buttons: kSecondaryButton);
      await settle(tester);
      expect(find.byTooltip('More reactions'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets("the partner's message can't be edited or deleted",
      (tester) async {
    server.add('Mine');
    await open(tester);
    await tester.longPress(find.text('Mine'));
    await settle(tester);
    expect(find.text('Copy'), findsOneWidget);
    expect(find.text('Edit'), findsNothing);
    expect(find.text('Delete'), findsNothing);
  });

  testWidgets('a refused message says why and can be sent again',
      (tester) async {
    await open(tester);
    server.refuse = (request, _) => request.method == 'POST' ? 422 : null;
    await tester.enterText(box(), 'Hi');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester);
    expect(find.textContaining('Not sent. Tap to try again.'), findsOneWidget);
    server.refuse = null;
    await tester.tap(find.textContaining('Not sent. Tap to try again.'));
    await settle(tester);
    expect(server.entries.single['text'], 'Hi');
    expect(tick('Sent'), findsOneWidget);
  });

  testWidgets('typing, online and last seen', (tester) async {
    await open(tester);
    Map<String, dynamic> presence(bool online, [String? seen]) =>
        {'type': 'presence', 'online': online, 'last_seen': seen};
    realtime.onMessage(presence(true));
    await tester.pump();
    expect(find.text('online'), findsOneWidget);
    realtime.onMessage({'type': 'typing'});
    await tester.pump();
    expect(find.text('typing…'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('online'), findsOneWidget);
    realtime.onMessage(
        presence(false, DateTime.now().toUtc().toIso8601String()));
    await tester.pump();
    expect(find.textContaining('last seen today at'), findsOneWidget);
    await tester.enterText(box(), 'H');
    expect(realtime.typed, 1);
    realtime.connected.value = false;
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('waiting for connection'), findsOneWidget);
  });

  testWidgets('what could not be saved stays in the box', (tester) async {
    await open(tester);
    await ChatStore(store.db).claim('someone else');
    await tester.enterText(box(), 'Keep this');
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester);
    expect(tester.takeException(), isA<StateError>());
    expect(find.widgetWithText(TextField, 'Keep this'), findsOneWidget);
    expect(find.textContaining('Could not save'), findsOneWidget);
  });

  testWidgets('a screen reader can record, however slow the start',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    tester.semantics.tap(find.semantics.byLabel('Record a voice note'));
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 500)));
    await settle(tester);
    expect(find.byTooltip('Delete recording'), findsOneWidget);
    await tester.tap(find.byTooltip('Delete recording'));
    await settle(tester);
    semantics.dispose();
  });

  testWidgets('tapping Send twice sends a long entry once', (tester) async {
    await open(tester);
    Navigator.of(tester.element(box())).push(
        MaterialPageRoute<void>(builder: (_) => const LongEntryScreen()));
    await settle(tester);
    await tester.enterText(find.byType(TextField).last, 'A long day');
    await tester.pump();
    final send = find.bySemanticsLabel('Send').last;
    await tester.tap(send);
    await tester.tap(send);
    await settle(tester);
    expect(server.entries, hasLength(1));
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('a mood goes along, and alone', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Photos, moods and more'));
    await settle(tester);
    expect(find.text('Camera'), findsOneWidget);
    await tester.tap(find.text('Grateful'));
    await tester.pump();
    await tester.tap(find.bySemanticsLabel('Send'));
    await settle(tester);
    expect(server.entries.single['mood'], 'grateful');
    expect(server.entries.single['text'], '');
    expect(find.text('Camera'), findsNothing);
  });

  group('with a keyboard', () {
    testWidgets('Enter sends, Shift+Enter adds a line and Esc cancels',
        (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      server.add('Dinner?');
      await open(tester);
      await tester.enterText(box(), 'Yes');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await settle(tester);
      expect(server.entries.last['text'], 'Yes');

      await tester.enterText(box(), 'No');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await settle(tester);
      expect(server.entries, hasLength(2));

      await tester.tap(find.text('Dinner?'), buttons: kSecondaryButton);
      await settle(tester);
      await tester.tap(find.text('Reply'));
      await settle(tester);
      expect(find.text('Dinner?'), findsNWidgets(2));
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await settle(tester);
      expect(find.text('Dinner?'), findsOneWidget);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  testWidgets('search finds old messages and leads to them', (tester) async {
    addMany(150);
    server.entries[2]['text'] = 'The blue umbrella';
    await open(tester);
    await tester.tap(find.byTooltip('Search'));
    await settle(tester);
    await tester.enterText(
        find.byWidgetPredicate((w) =>
            w is TextField && w.decoration?.hintText == 'Search messages'),
        'umbrella');
    await settle(tester);
    await tester.tap(find.text('The blue umbrella'));
    await settle(tester);
    expect(find.text('The blue umbrella'), findsOneWidget);
    expect(find.text('Message 4'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });

  for (final width in [320.0, 375.0, 768.0, 1024.0, 1280.0, 1920.0]) {
    testWidgets('fits a window $width wide', (tester) async {
      server.add('A' * 300);
      server.add('Long words and ' * 40, author: 1, extra: {
        'mood': 'reflective',
        'reply_to_id': 1,
        'reactions': [
          {'user_id': 2, 'emoji': '❤️'},
          {'user_id': 1, 'emoji': '😂'},
        ],
      });
      server.add('', extra: {
        'voice_url': 'twofold/1/a',
        'media': {
          'voice': {
            'duration_ms': 42000,
            'waveform': List.filled(60, 50),
          },
        },
      });
      await open(tester, size: Size(width, 700));
      expect(tester.takeException(), isNull);
      expect(find.text('4-day streak'),
          width >= 1100 ? findsOneWidget : findsNothing);
      if (width < 1100) {
        await tester.tap(find.byIcon(Icons.local_fire_department));
        await settle(tester);
        expect(find.text('4-day streak'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.tapAt(const Offset(5, 5));
        await settle(tester);
      }
      await tester.tap(find.byTooltip('Photos, moods and more'));
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
