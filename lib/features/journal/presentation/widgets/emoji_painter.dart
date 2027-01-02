import 'dart:ui' as ui;

import 'emoji_painter_stub.dart'
    if (dart.library.js_interop) 'emoji_painter_web.dart';

/// Draws an emoji with the device's own font. Null if that lacks it.
typedef EmojiPainter = Future<ui.Image?> Function(String emoji);

EmojiPainter? _painter = devicePainter();
final _painted = <String, ui.Image?>{};
final _pending = <String, Future<ui.Image?>>{};

/// Null where the app's text can use the device's emoji, or has no better ones.
EmojiPainter? get emojiPainter => _painter;

/// Only for tests.
set emojiPainter(EmojiPainter? painter) {
  _painter = painter;
  _painted.clear();
  _pending.clear();
}

/// Whether it is known what [emoji] looks like, or that the device lacks it.
bool triedEmoji(String emoji) => _painted.containsKey(emoji);

/// The picture of [emoji], if it has been drawn before.
ui.Image? paintedEmoji(String emoji) => _painted[emoji];

Future<ui.Image?> paintEmoji(String emoji) => _pending[emoji] ??= () async {
      try {
        return _painted[emoji] = await _painter!(emoji);
      } catch (_) {
        _pending.remove(emoji);
        rethrow;
      }
    }();
