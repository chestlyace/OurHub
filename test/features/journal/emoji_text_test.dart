import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
