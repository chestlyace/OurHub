import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../journal/data/chat_providers.dart';
import '../../journal/data/media_store.dart';
import '../domain/wallpapers.dart';

typedef _Gradient = ({String name, List<Color> dark, List<Color> light});

/// The backgrounds the app draws itself.
const _builtIn = <String, _Gradient>{
  'builtin:dusk': (
    name: 'Dusk',
    dark: [Color(0xFF2B1F3D), Color(0xFF4A2C4F), Color(0xFF1A1626)],
    light: [Color(0xFFD9C9E8), Color(0xFFF0D3DC), Color(0xFFC9C6E0)],
  ),
  'builtin:ocean': (
    name: 'Ocean',
    dark: [Color(0xFF0F2A3D), Color(0xFF17506B), Color(0xFF0B1A26)],
    light: [Color(0xFFC4DEEC), Color(0xFFA9D3E6), Color(0xFFD8E6EE)],
  ),
  'builtin:forest': (
    name: 'Forest',
    dark: [Color(0xFF14291F), Color(0xFF2A4D3A), Color(0xFF0E1A14)],
    light: [Color(0xFFCBE0D2), Color(0xFFB3D3BF), Color(0xFFDCE8DF)],
  ),
  'builtin:rose': (
    name: 'Rose',
    dark: [Color(0xFF3D1F2B), Color(0xFF6B3347), Color(0xFF26131B)],
    light: [Color(0xFFF2D0DA), Color(0xFFE9B8C7), Color(0xFFF6E1E7)],
  ),
  'builtin:ember': (
    name: 'Ember',
    dark: [Color(0xFF3D2414), Color(0xFF6B3A1E), Color(0xFF26160C)],
    light: [Color(0xFFF3D9C4), Color(0xFFEBC3A3), Color(0xFFF7E6DA)],
  ),
  'builtin:night': (
    name: 'Night',
    dark: [Color(0xFF14162B), Color(0xFF262A52), Color(0xFF0C0D1A)],
    light: [Color(0xFFCACDE8), Color(0xFFBCC2E6), Color(0xFFDADCEE)],
  ),
};

String wallpaperName(Wallpaper picture) =>
    _builtIn[picture.ref]?.name ?? 'Photo';

/// The photo of [picture], no larger than this window needs.
ImageProvider wallpaperPhoto(
    BuildContext context, WidgetRef ref, Wallpaper picture) {
  final window = MediaQuery.sizeOf(context) *
      MediaQuery.devicePixelRatioOf(context);
  // In steps, so that it isn't decoded again all the time while a window is
  // being resized.
  final side = (max(window.width, window.height) / 256).ceil() * 256;
  return ChatImage(
      ref.watch(mediaStoreProvider), picture.ref, MediaVariant.original,
      covers: side);
}

/// Fills its box with [picture], without dimming it.
class WallpaperPicture extends ConsumerWidget {
  const WallpaperPicture(this.picture, {super.key, this.small = false});

  final Wallpaper picture;

  /// For the gallery.
  final bool small;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (picture.isBuiltIn) {
      final gradient = _builtIn[picture.ref];
      return DecoratedBox(
        decoration: BoxDecoration(
          gradient: gradient == null
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: NeuColors.isLight ? gradient.light : gradient.dark,
                ),
        ),
      );
    }
    return _Photo(
      image: small
          ? ChatImage(ref.watch(mediaStoreProvider), picture.ref,
              MediaVariant.preview)
          : wallpaperPhoto(context, ref, picture),
      alignment: Alignment(picture.focusX, picture.focusY),
    );
  }
}

/// Tries again when it could not be loaded and the connection returns or the app
/// is opened again.
class _Photo extends ConsumerStatefulWidget {
  const _Photo({required this.image, required this.alignment});

  final ImageProvider image;
  final Alignment alignment;

  @override
  ConsumerState<_Photo> createState() => _PhotoState();
}

class _PhotoState extends ConsumerState<_Photo> {
  int _attempt = 0;
  bool _failed = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _retry);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _retry() {
    if (!_failed) return;
    setState(() {
      _attempt++;
      _failed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(chatConnectionProvider.select((c) => c.connected),
        (_, connected) {
      if (connected) _retry();
    });
    return Image(
      key: ValueKey(_attempt),
      image: widget.image,
      fit: BoxFit.cover,
      alignment: widget.alignment,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) {
        _failed = true;
        return const SizedBox.expand();
      },
    );
  }
}

/// [picture] with the background color over it.
class DimmedWallpaper extends StatelessWidget {
  const DimmedWallpaper(this.picture, {super.key, required this.journal});

  final Wallpaper picture;
  final bool journal;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          WallpaperPicture(picture),
          ColoredBox(
            color: NeuColors.background.withValues(
                alpha: picture.dimFor(
                        journal: journal, light: NeuColors.isLight) /
                    100),
          ),
        ],
      );
}
