import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

/// How much of the background color must cover a picture, in percent, so that
/// quiet text and links directly on it have a contrast of 4.5:1 in either theme.
/// [rgba] is the picture, made very small.
({int dark, int light}) readableDim(Uint8List rgba) {
  final greys = [
    for (var i = 0; i + 3 < rgba.length; i += 4)
      _grey(Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2])
          .computeLuminance()),
  ]..sort();
  // A few bright or dark spots don't matter.
  double part(double share) => greys[(greys.length * share).floor()];
  // The greys on which the weakest of them just reaches it, and the background
  // colors.
  return (
    dark: _cover(part(0.95), enough: 83, background: 19),
    light: _cover(part(0.05), enough: 211, background: 238),
  );
}

int _cover(double grey, {required int enough, required int background}) {
  final readable =
      background > enough ? grey >= enough : grey <= enough;
  if (readable) return 40;
  return ((enough - grey) / (background - grey) * 100).ceil().clamp(40, 90);
}

/// The grey, 0 to 255, that is as bright.
double _grey(double luminance) =>
    255 *
    (luminance <= 0.0031308
        ? luminance * 12.92
        : 1.055 * pow(luminance, 1 / 2.4) - 0.055);
