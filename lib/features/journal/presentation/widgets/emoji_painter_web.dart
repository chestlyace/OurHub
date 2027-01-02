import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;

import 'package:flutter/foundation.dart';
import 'package:web/web.dart';

import 'emoji_painter.dart';

/// Flutter can't use the fonts of the device in a browser, but a canvas can.
/// Only for Apple devices, whose emoji differ from the ones Flutter downloads.
EmojiPainter? devicePainter() => switch (defaultTargetPlatform) {
      TargetPlatform.iOS || TargetPlatform.macOS => _paint,
      _ => null,
    };

const _size = 96;
const _fontSize = 76.8;

Future<ui.Image?> _paint(String emoji) async {
  final canvas = HTMLCanvasElement()
    ..width = _size
    ..height = _size;
  final context = canvas.getContext(
          '2d', CanvasRenderingContext2DSettings(willReadFrequently: true))
      as CanvasRenderingContext2D
    ..font = '${_fontSize}px "Apple Color Emoji"'
    ..textAlign = 'center'
    ..textBaseline = 'middle'
    ..fillStyle = '#ff00ff'.toJS
    ..fillText(emoji, _size / 2, _size * 0.54);
  // An older system shows a new emoji as its parts, or as an empty box.
  if (context.measureText(emoji).width > _fontSize * 1.6 ||
      !_hasColors(context.getImageData(0, 0, _size, _size).data.toDart)) {
    return null;
  }
  final bitmap = await window.createImageBitmap(canvas).toDart;
  // Safari is slow to free canvases, and allows only so much of them.
  canvas.width = canvas.height = 0;
  return ui_web.createImageFromImageBitmap(bitmap);
}

/// Whether anything is drawn in a color other than the text color: emoji bring
/// their own.
bool _hasColors(Uint8ClampedList pixels) {
  for (var i = 0; i < pixels.length; i += 4) {
    if (pixels[i + 3] == 255 &&
        (pixels[i] < 250 || pixels[i + 1] > 5 || pixels[i + 2] < 250)) {
      return true;
    }
  }
  return false;
}
