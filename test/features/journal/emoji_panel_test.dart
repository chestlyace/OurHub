import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_choices.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_panel.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_text.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late List<String> chosen;

  setUp(() async {
    chosen = [];
    SharedPreferences.setMockInitialValues({});
    await EmojiChoices.forget();
  });

  Future<void> open(WidgetTester tester,
      {Size size = const Size(390, 800), VoidCallback? onBackspace}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.current,
      home: Scaffold(
        body: Align(
          alignment: Alignment.bottomCenter,
          child: EmojiPanel(onEmoji: chosen.add, onBackspace: onBackspace),
        ),
      ),
    ));
    await tester.pumpAndSettle();
  }

  Finder emoji(String emoji) =>
      find.byWidgetPredicate((w) => w is EmojiImage && w.emoji == emoji);

  testWidgets('opens on faces, and on recents once there are some',
      (tester) async {
    await open(tester);
    expect(emoji('😀'), findsOneWidget);
    await tester.tap(emoji('😂'));
    await tester.pumpAndSettle();
    expect(chosen, ['😂']);

    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(emoji('😂'), findsOneWidget);
    expect(emoji('😀'), findsNothing);
  });

  testWidgets('recents keep their places while the panel is open',
      (tester) async {
    await open(tester);
    await tester.tap(emoji('😀'));
    await tester.pumpAndSettle();
    await tester.tap(emoji('😂'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    final before = tester.getTopLeft(emoji('😀'));
    await tester.tap(emoji('😀'));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(emoji('😀')), before);
  });

  testWidgets('a tab shows its group', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Food & Drink'));
    await tester.pumpAndSettle();
    expect(emoji('🍇'), findsOneWidget);
  });

  testWidgets('holding a hand offers skin tones', (tester) async {
    await open(tester);
    await tester.scrollUntilVisible(emoji('👍'), 100,
        scrollable: find.descendant(
            of: find.byType(GridView), matching: find.byType(Scrollable)));
    await tester.pumpAndSettle();
    await tester.longPress(emoji('👍'));
    await tester.pumpAndSettle();
    expect(emoji('👍🏿'), findsOneWidget);
    final tone = tester.renderObject<RenderParagraph>(find.descendant(
        of: emoji('👍🏿'), matching: find.byType(RichText)));
    expect(tone.text.style!.color!.a, 1);
    final semantics = tester.ensureSemantics();
    await tester.pump();
    expect(
        tester.getSemantics(find.bySemanticsLabel('👍🏽')),
        isSemantics(label: '👍🏽', hasTapAction: true, isButton: true));
    semantics.dispose();
    await tester.tap(emoji('👍🏽'));
    await tester.pumpAndSettle();
    expect(chosen, ['👍🏽']);
    expect(emoji('👍🏽'), findsOneWidget);
    expect(emoji('👍'), findsNothing);
  });

  testWidgets('search shows one row', (tester) async {
    await open(tester);
    await tester.tap(find.byTooltip('Search emojis'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'heart');
    await tester.pumpAndSettle();
    final shown = find.byType(EmojiImage);
    expect(shown, findsAtLeastNWidgets(4));
    expect({for (final e in shown.evaluate()) tester.getCenter(find.byWidget(e.widget)).dy},
        hasLength(1));
    await tester.tap(shown.first);
    await tester.pumpAndSettle();
    expect(chosen, hasLength(1));

    await tester.enterText(find.byType(TextField), 'zzzz');
    await tester.pumpAndSettle();
    expect(find.text('No emojis found'), findsOneWidget);
    await tester.tap(find.byTooltip('Close search'));
    await tester.pumpAndSettle();
    expect(emoji('😀'), findsOneWidget);
  });

  testWidgets('fits above a keyboard on a short screen', (tester) async {
    await open(tester, size: const Size(320, 320));
    await tester.tap(find.byTooltip('Search emojis'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(EmojiPanel)).height, lessThan(130));
  });

  testWidgets('has a delete key only where there is text to delete',
      (tester) async {
    var deleted = 0;
    await open(tester, onBackspace: () => deleted++);
    await tester.tap(find.byTooltip('Delete'));
    expect(deleted, 1);
    await tester.pumpWidget(const SizedBox());
    await open(tester);
    expect(find.byTooltip('Delete'), findsNothing);
  });
}
