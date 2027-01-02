import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_painter.dart';
import 'package:ourhub/features/journal/presentation/widgets/emoji_text.dart';

void main() {
  Future<List<(String, bool)>> parts(WidgetTester tester, String text) async {
    await tester.pumpWidget(
        Directionality(textDirection: TextDirection.ltr, child: EmojiText(text)));
    expect(find.text(text), findsOneWidget);
    final span = tester.widget<Text>(find.byType(Text)).textSpan;
    return [
      for (final part in (span as TextSpan?)?.children ?? const <InlineSpan>[])
        ((part as TextSpan).text!, part.style?.fontFamily == 'Noto Color Emoji'),
    ];
  }

  testWidgets('signs that are emoji get the color font', (tester) async {
    expect(await parts(tester, 'Love you ❤️!'),
        [('Love you ', false), ('❤️', true), ('!', false)]);
    expect(await parts(tester, '1️⃣'), [('1️⃣', true)]);
    expect(await parts(tester, '❤️‍🔥'), [('❤️‍🔥', true)]);
  });

  testWidgets('other text stays as it is', (tester) async {
    expect(await parts(tester, 'Dinner at 8? 😂'), isEmpty);
  });

  test('finds whole emoji, and nothing else', () {
    List<String?> found(String text) =>
        [for (final match in emojiPattern.allMatches(text)) match[0]];
    expect(found('😂😂🇨🇲🇳🇬'), ['😂', '😂', '🇨🇲', '🇳🇬']);
    for (final one in ['👩🏽‍💻', '❤️‍🔥', '1️⃣', '🏴\u{E0067}\u{E0062}\u{E0065}\u{E006E}\u{E0067}\u{E007F}']) {
      expect(found('a$one b'), [one]);
    }
    expect(found('12 # © ™ 2024 ok!'), isEmpty);
  });

  group('the message box', () {
    EmojiEditingController box(String text, int start, [int? end]) =>
        EmojiEditingController()
          ..value = TextEditingValue(
              text: text,
              selection: TextSelection(
                  baseOffset: start, extentOffset: end ?? start));

    test('an emoji goes in at the cursor', () {
      final text = box('ab', 1);
      expect(text.insert('😂', maxLength: 10), isTrue);
      expect(text.text, 'a😂b');
      expect(text.selection, const TextSelection.collapsed(offset: 3));
    });

    test('it replaces what is selected', () {
      final text = box('abcd', 3, 1)..insert('😂', maxLength: 10);
      expect(text.text, 'a😂d');
    });

    test('without a cursor it goes at the end', () {
      final text = box('ab', -1)..insert('😂', maxLength: 10);
      expect(text.text, 'ab😂');
    });

    test('nothing goes in when the message is full', () {
      final text = box('a👨‍👩‍👧b', 1);
      expect(text.insert('😂', maxLength: 3), isFalse);
      expect(text.text, 'a👨‍👩‍👧b');
      expect(text.insert('😂', maxLength: 4), isTrue);
    });

    test('delete takes a whole emoji', () {
      for (final emoji in ['👨‍👩‍👧', '🇨🇲', '👍🏽', '❤️', 'b']) {
        final text = box('a${emoji}c', 1 + emoji.length)..backspace();
        expect(text.text, 'ac');
        expect(text.selection, const TextSelection.collapsed(offset: 1));
      }
      expect((box('ab', 0)..backspace()).text, 'ab');
      expect((box('abcd', 1, 3)..backspace()).text, 'ad');
    });
  });

  group('drawn by the device', () {
    late List<String> drawn;

    setUp(() => drawn = []);
    tearDown(() => emojiPainter = null);

    Future<void> show(WidgetTester tester, String text) async {
      await tester.pumpWidget(Directionality(
          textDirection: TextDirection.ltr, child: EmojiText(text)));
      await tester.pump();
    }

    Future<void> usePainter(WidgetTester tester) async {
      final image = (await tester.runAsync(() => createTestImage()))!;
      emojiPainter = (emoji) async {
        drawn.add(emoji);
        return image;
      };
    }

    testWidgets('an emoji is a picture between the words', (tester) async {
      await usePainter(tester);
      await show(tester, 'Hi 😂!');
      expect(tester.widget<EmojiImage>(find.byType(EmojiImage)).emoji, '😂');
      expect(tester.widget<RawImage>(find.byType(RawImage)).image, isA<ui.Image>());
      expect(find.textContaining('Hi '), findsOneWidget);
    });

    testWidgets('it is drawn once, however often it is used', (tester) async {
      await usePainter(tester);
      await show(tester, '😂😂');
      await show(tester, 'Again 😂');
      expect(drawn, ['😂']);
    });

    testWidgets('a screen reader still reads it', (tester) async {
      final handle = tester.ensureSemantics();
      await usePainter(tester);
      await show(tester, 'Hi 😂!');
      expect(find.bySemanticsLabel(RegExp('😂')), findsOneWidget);
      handle.dispose();
    });

    testWidgets('one that fails is text, and tried again', (tester) async {
      emojiPainter = (emoji) async {
        drawn.add(emoji);
        throw StateError('no canvas');
      };
      await show(tester, 'Hi 😂!');
      expect(find.text('😂'), findsOneWidget);
      await show(tester, 'Again 😂');
      await tester.pumpWidget(const SizedBox());
      await show(tester, 'Hi 😂!');
      expect(drawn.length, greaterThan(1));
    });

    testWidgets('one that the device lacks is text at once, from then on',
        (tester) async {
      emojiPainter = (emoji) async {
        drawn.add(emoji);
        return null;
      };
      await show(tester, 'Hi 😂!');
      expect(find.text('😂'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(const Directionality(
          textDirection: TextDirection.ltr, child: EmojiText('Hi 😂!')));
      expect(find.text('😂'), findsOneWidget);
      expect(drawn, ['😂']);
    });
  });
}
