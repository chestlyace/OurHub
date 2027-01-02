import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// Draws a card with its soft shadows from one stored picture that stretches,
/// because drawing the shadows of every card anew slows scrolling down.
class CardPainter extends CustomPainter {
  CardPainter({
    required this.radius,
    required this.color,
    required this.pixelRatio,
  }) : super(repaint: _pictures);

  final double radius;
  final Color color;
  final double pixelRatio;

  static final _pictures = _CardPictures();

  /// Room for the shadows around the card.
  static const _margin = 24.0;
  static const _middle = 8.0;

  BoxDecoration get _decoration => neuExtruded(radius: radius, color: color)
      .copyWith(border: Border.all(color: NeuColors.cardEdge));

  void _paintWhole(Canvas canvas, Offset at, Size size) {
    final painter = _decoration.createBoxPainter(() {});
    painter.paint(canvas, at, ImageConfiguration(size: size));
    painter.dispose();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final side = radius * 2 + _middle;
    // Too small to stretch.
    if (size.width < side || size.height < side) {
      return _paintWhole(canvas, Offset.zero, size);
    }
    final picture = _pictures.find((radius, color, pixelRatio, NeuColors.isLight), () {
      final recorder = ui.PictureRecorder();
      _paintWhole(Canvas(recorder)..scale(pixelRatio),
          const Offset(_margin, _margin), Size.square(side));
      final pixels = ((side + _margin * 2) * pixelRatio).ceil();
      return recorder.endRecording().toImage(pixels, pixels);
    });
    if (picture == null) return _paintWhole(canvas, Offset.zero, size);

    final edge = (_margin + radius + 2) * pixelRatio;
    final middle = (_middle - 4) * pixelRatio;
    canvas
      ..save()
      ..scale(1 / pixelRatio)
      ..drawImageNine(
        picture,
        Rect.fromLTWH(edge, edge, middle, middle),
        Rect.fromLTRB(
          -_margin * pixelRatio,
          -_margin * pixelRatio,
          (size.width + _margin) * pixelRatio,
          (size.height + _margin) * pixelRatio,
        ),
        Paint()..filterQuality = FilterQuality.low,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(CardPainter old) =>
      old.radius != radius ||
      old.color != color ||
      old.pixelRatio != pixelRatio;
}

typedef _Kind = (double radius, Color color, double pixelRatio, bool light);

class _CardPictures extends ChangeNotifier {
  final _ready = <_Kind, ui.Image>{};
  final _drawing = <_Kind>{};

  /// Null until the picture is ready; the cards are then painted again.
  ui.Image? find(_Kind kind, Future<ui.Image> Function() draw) {
    final picture = _ready[kind];
    if (picture == null && _drawing.add(kind)) {
      draw().then((image) {
        _ready[kind] = image;
        notifyListeners();
      }, onError: (_) {});
    }
    return picture;
  }
}
