import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_quill/flutter_quill.dart';

import '../../../shared/theme/app_theme.dart';
import '../domain/note_page.dart';
import 'note_format.dart';
import 'note_session.dart';

/// Draws the partner's cursor, and where a dragged line would land.
class NoteCursorPainter extends CustomPainter {
  NoteCursorPainter({
    required this.session,
    required this.editorKey,
    required this.name,
    required this.color,
    required this.dropAt,
  }) : super(repaint: Listenable.merge([session, session.controller, dropAt]));

  final NoteSession session;
  final GlobalKey<EditorState> editorKey;
  final String name;
  final Color color;

  /// Where the dragged line would start.
  final ValueNotifier<int?> dropAt;

  @override
  void paint(Canvas canvas, Size size) {
    final editor = editorKey.currentState?.renderEditor;
    if (editor == null || !editor.attached || !editor.hasSize) return;
    final last = session.controller.document.length - 1;
    Rect caret(int position) => editor
        .getLocalRectForCaret(TextPosition(offset: position.clamp(0, last)));

    if (dropAt.value case final target?) {
      final y = target > last ? caret(last).bottom : caret(target).top;
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        Paint()
          ..color = NeuColors.primary
          ..strokeWidth = 2,
      );
    }

    final partner = session.partner;
    if (partner == null) return;
    final from = min(partner.base, partner.extent);
    final to = max(partner.base, partner.extent);
    if (from != to) {
      final band = Paint()..color = color.withValues(alpha: 0.25);
      for (final line in linesOf(session.content)) {
        final start = max(from, line.offset), end = min(to, line.end - 1);
        if (start > end) continue;
        final first = caret(start), last = caret(end);
        if ((first.center.dy - last.center.dy).abs() < first.height / 2) {
          // An empty line shows a little of it as well.
          canvas.drawRect(
              Rect.fromLTRB(first.left, first.top,
                  max(last.left, first.left + 4), last.bottom),
              band);
          continue;
        }
        final left = caret(line.offset).left;
        canvas
          ..drawRect(
              Rect.fromLTRB(first.left, first.top, size.width, first.bottom),
              band)
          ..drawRect(
              Rect.fromLTRB(left, first.bottom, size.width, last.top), band)
          ..drawRect(Rect.fromLTRB(left, last.top, last.left, last.bottom), band);
      }
    }
    final at = caret(partner.extent);
    canvas.drawRect(
        Rect.fromLTWH(at.left - 1, at.top, 2, at.height), Paint()..color = color);

    final label = TextPainter(
      text: TextSpan(
        text: name,
        style: TextStyle(
            fontSize: 11,
            height: 1.2,
            fontWeight: FontWeight.w600,
            color: onColor(color)),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 120);
    final box = Rect.fromLTWH(
      at.left.clamp(0, max(0, size.width - label.width - 8)),
      at.top - label.height - 2,
      label.width + 8,
      label.height + 2,
    );
    canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(4)),
        Paint()..color = color);
    label
      ..paint(canvas, box.topLeft + const Offset(4, 1))
      ..dispose();
  }

  @override
  bool shouldRepaint(NoteCursorPainter old) =>
      old.session != session || old.name != name || old.color != color;
}
