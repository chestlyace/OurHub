import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../../shared/theme/app_theme.dart';
import '../domain/note_edits.dart';
import '../domain/note_page.dart';

/// Room for the handle and the box in front of a task.
const taskLeadingWidth = 56.0;

DefaultStyles noteStyles(BuildContext context) {
  final text = AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface);
  const none = HorizontalSpacing.zero;
  DefaultTextBlockStyle block(TextStyle style,
          {double top = 3, double bottom = 3, BoxDecoration? decoration}) =>
      DefaultTextBlockStyle(style, none, VerticalSpacing(top, bottom),
          VerticalSpacing.zero, decoration);
  return DefaultStyles(
    paragraph: block(text),
    h1: block(
        AppTextStyles.headlineLgMobile.copyWith(color: NeuColors.onSurface),
        top: 20, bottom: 6),
    h2: block(AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
        top: 18, bottom: 6),
    h3: block(AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
        top: 14, bottom: 4),
    placeHolder:
        block(text.copyWith(color: NeuColors.onSurfaceVariant)),
    quote: block(
      text.copyWith(color: NeuColors.onSurfaceVariant),
      decoration: BoxDecoration(
        border:
            Border(left: BorderSide(color: NeuColors.outlineVariant, width: 3)),
      ),
    ),
    lists: DefaultListBlockStyle(
      text,
      none,
      const VerticalSpacing(2, 2),
      const VerticalSpacing(3, 3),
      null,
      null,
      indentWidthBuilder: (block, context, count, numberWidth) {
        final usual = TextBlockUtils.defaultIndentWidthBuilder(
            block, context, count, numberWidth);
        final list = block.style.attributes[Attribute.list.key]?.value;
        if (list != 'checked' && list != 'unchecked') return usual;
        return HorizontalSpacing(
            usual.left - text.fontSize! * 2 + taskLeadingWidth, usual.right);
      },
    ),
    link: TextStyle(
        color: NeuColors.primary, decoration: TextDecoration.underline),
    bold: const TextStyle(fontWeight: FontWeight.w700),
  );
}

/// How text looks that the editor itself has no style for.
TextStyle noteTextStyle(Attribute attribute,
    {required Set<String> openComments}) {
  switch (attribute.key) {
    case 'list' when attribute.value == 'checked':
      return TextStyle(
        color: NeuColors.onSurfaceVariant,
        decoration: TextDecoration.lineThrough,
        decorationColor: NeuColors.onSurfaceVariant,
      );
    case addedMark:
      return const TextStyle(backgroundColor: Color(0x5534A853));
    case removedMark:
      return const TextStyle(
        backgroundColor: Color(0x55D93025),
        decoration: TextDecoration.lineThrough,
      );
  }
  final comment = NoteComment.idOf(attribute.key);
  return comment != null && openComments.contains(comment)
      ? TextStyle(backgroundColor: NeuColors.tertiary.withValues(alpha: 0.28))
      : const TextStyle();
}
