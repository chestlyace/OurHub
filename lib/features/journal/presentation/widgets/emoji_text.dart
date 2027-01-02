import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import 'emoji_painter.dart';

const _emojiSource = r'[#*0-9]\uFE0F?\u20E3'
    r'|\p{Regional_Indicator}{2}'
    r'|(?:\p{Emoji_Presentation}\uFE0F?'
    r'|\p{Extended_Pictographic}(?:\uFE0F|(?=\u200D|\p{Emoji_Modifier})))'
    r'\p{Emoji_Modifier}?[\u{E0020}-\u{E007F}]*'
    r'(?:\u200D\p{Extended_Pictographic}\uFE0F?\p{Emoji_Modifier}?)*';

/// One whole emoji, such as a family or a flag.
final emojiPattern = RegExp(_emojiSource, unicode: true);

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

InlineSpan _withPictures(String text, double size) {
  final parts = <InlineSpan>[];
  text.splitMapJoin(
    emojiPattern,
    onMatch: (match) {
      parts.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: EmojiImage(match[0]!, size: size),
      ));
      return '';
    },
    onNonMatch: (between) {
      if (between.isNotEmpty) parts.add(TextSpan(text: between));
      return '';
    },
  );
  return TextSpan(children: parts);
}

/// One emoji, in the look of the device where that is possible.
class EmojiImage extends StatefulWidget {
  const EmojiImage(this.emoji, {super.key, required this.size});

  final String emoji;
  final double size;

  @override
  State<EmojiImage> createState() => _EmojiImageState();
}

class _EmojiImageState extends State<EmojiImage> {
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _paint();
  }

  @override
  void didUpdateWidget(EmojiImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.emoji != widget.emoji) _paint();
  }

  Future<void> _paint() async {
    _failed = false;
    final emoji = widget.emoji;
    if (emojiPainter == null || triedEmoji(emoji)) return;
    try {
      await paintEmoji(emoji);
    } catch (_) {
      if (emoji == widget.emoji) _failed = true;
    }
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final picture = paintedEmoji(widget.emoji);
    final asText = emojiPainter == null ||
        _failed ||
        picture == null && triedEmoji(widget.emoji);
    return Semantics(
        label: widget.emoji,
        excludeSemantics: true,
        child: SizedBox.square(
          dimension: widget.size,
          child: asText
              ? FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    widget.emoji,
                    textScaler: TextScaler.noScaling,
                    // A see-through text color would fade the emoji as well.
                    style: _emojiFont.copyWith(
                        fontSize: widget.size * 0.85,
                        color: NeuColors.onSurface),
                  ),
                )
              : RawImage(
                  image: picture,
                  filterQuality: FilterQuality.medium,
                ),
        ),
      );
  }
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
  Widget build(BuildContext context) {
    final pictures = emojiPainter != null && emojiPattern.hasMatch(text);
    if (!pictures && !text.contains('\uFE0F')) {
      return Text(text, style: style, maxLines: maxLines, overflow: overflow);
    }
    final fontSize =
        style?.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 14;
    return Text.rich(
        pictures ? _withPictures(text, fontSize * 1.3) : _withEmoji(text),
        style: style,
        maxLines: maxLines,
        overflow: overflow);
  }
}

/// The same while writing.
class EmojiEditingController extends TextEditingController {
  /// Where the cursor is, or the end before there was one.
  TextRange get _cursor => selection.isValid
      ? TextRange(start: selection.start, end: selection.end)
      : TextRange.collapsed(text.length);

  void _replace(TextRange range, String by) => value = TextEditingValue(
        text: text.replaceRange(range.start, range.end, by),
        selection: TextSelection.collapsed(offset: range.start + by.length),
      );

  /// Writes [emoji] at the cursor, unless the text would get longer than
  /// [maxLength] characters.
  bool insert(String emoji, {required int maxLength}) {
    final cursor = _cursor;
    final after = text.replaceRange(cursor.start, cursor.end, emoji);
    if (after.characters.length > maxLength) return false;
    _replace(cursor, emoji);
    return true;
  }

  /// Deletes what is selected, or the character before the cursor.
  void backspace() {
    var range = _cursor;
    if (range.isCollapsed) {
      final before = range.textBefore(text).characters;
      if (before.isEmpty) return;
      range = TextRange(
          start: range.start - before.last.length, end: range.start);
    }
    _replace(range, '');
  }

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
