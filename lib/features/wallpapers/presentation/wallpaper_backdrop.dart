import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../data/wallpaper_providers.dart';
import 'wallpaper_picture.dart';

/// What the two chose to see behind [child], or the plain background. Every
/// screen on a route of its own has one, so that it covers the one below.
class WallpaperBackdrop extends ConsumerWidget {
  const WallpaperBackdrop(
      {super.key, this.journal = false, required this.child});

  /// The chat has its text on bubbles, so the picture may be clearer there.
  final bool journal;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final picture = ref.watch(currentWallpaperProvider);
    return ColoredBox(
      color: NeuColors.background,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Not painted again while the screen above it scrolls.
          RepaintBoundary(
            child: picture == null
                ? null
                : DimmedWallpaper(picture, journal: journal),
          ),
          child,
        ],
      ),
    );
  }
}
