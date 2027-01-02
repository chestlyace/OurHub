import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/avatar.dart';

double _contrast(Color a, Color b) {
  final lights = [a.computeLuminance(), b.computeLuminance()]..sort();
  return (lights[1] + 0.05) / (lights[0] + 0.05);
}

void main() {
  tearDown(() => NeuColors.isLight = false);

  for (final light in [false, true]) {
    test('text can be read in the ${light ? 'light' : 'dark'} theme', () {
      NeuColors.isLight = light;
      for (final surface in [
        NeuColors.background,
        NeuColors.card,
        NeuColors.surfaceContainerLow,
        NeuColors.surfaceContainerHigh,
      ]) {
        for (final text in [
          NeuColors.onSurface,
          NeuColors.onSurfaceVariant,
          NeuColors.primary,
          NeuColors.tertiary,
          NeuColors.error,
        ]) {
          expect(_contrast(text, surface), greaterThanOrEqualTo(4.5),
              reason: '$text on $surface');
        }
      }
      for (final (text, surface) in [
        (NeuColors.onPrimary, NeuColors.primary),
        (NeuColors.onPrimaryContainer, NeuColors.primaryContainer),
        (NeuColors.onErrorContainer, NeuColors.errorContainer),
      ]) {
        expect(_contrast(text, surface), greaterThanOrEqualTo(4.5));
      }
    });
  }

  test('pale favorite colors get dark enough for text on a light bubble', () {
    const pale = '#ffd54f';
    expect(favoriteInk(pale), favoriteColor(pale));
    NeuColors.isLight = true;
    final bubble = Color.alphaBlend(
        favoriteColor(pale).withValues(alpha: 0.2), NeuColors.background);
    for (final surface in [bubble, NeuColors.surfaceContainerHigh]) {
      expect(_contrast(favoriteInk(pale), surface), greaterThanOrEqualTo(4.5));
    }
  });
}
