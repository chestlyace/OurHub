import 'package:flutter/material.dart';

// Characters that are only emoji because of the invisible U+FE0F after them,
// such as ❤️. The app's font draws them as plain white signs.
final _emoji =
    RegExp(r'.\uFE0F\u20E3?(?:\u200D.\uFE0F?)*', unicode: true);

const _emojiFont = TextStyle(
  fontFamily: 'Noto Color Emoji',
  fontFamilyFallback: ['Apple Color Emoji', 'Segoe UI Emoji'],
);

TextSpan _withEmoji(String text, [TextStyle? style]) {
  final parts = <TextSpan>[];
  text.splitMapJoin(
    _emoji,
    onMatch: (match) {
      parts.add(TextSpan(text: match[0], style: _emojiFont));
      return '';
    },
    onNonMatch: (between) {
      if (between.isNotEmpty) parts.add(TextSpan(text: between));
      return '';
    },
  );
  return TextSpan(style: style, children: parts);
}

/// Text whose emoji are always shown in color.
class EmojiText extends StatelessWidget {
  const EmojiText(this.text,
      {super.key, this.style, this.maxLines, this.overflow});

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => text.contains('\uFE0F')
      ? Text.rich(_withEmoji(text),
          style: style, maxLines: maxLines, overflow: overflow)
      : Text(text, style: style, maxLines: maxLines, overflow: overflow);
}

/// The same while writing.
class EmojiEditingController extends TextEditingController {
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) =>
      text.contains('\uFE0F')
          ? _withEmoji(text, style)
          : super.buildTextSpan(
              context: context, style: style, withComposing: withComposing);
}
