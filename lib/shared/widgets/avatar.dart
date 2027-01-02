import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../features/journal/data/media_store.dart';
import '../../features/journal/presentation/widgets/stored_photo.dart';
import '../theme/app_theme.dart';

/// A color like `#adc6ff`, or the app's own when there is none.
Color favoriteColor(String? hex) {
  final value = int.tryParse(hex?.replaceFirst('#', '') ?? '', radix: 16);
  return value == null ? NeuColors.primary : Color(0xFF000000 | value);
}

/// The same color for text and icons. In the light theme it gets as dark as
/// that needs, because most of the colors to choose from are pale.
Color favoriteInk(String? hex) {
  final color = favoriteColor(hex);
  if (!NeuColors.isLight) return color;
  var ink = HSLColor.fromColor(color);
  while (ink.lightness > 0 && ink.toColor().computeLuminance() > 0.12) {
    ink = ink.withLightness((ink.lightness - 0.02).clamp(0, 1));
  }
  return ink.toColor();
}

/// Someone's photo, or their initial on the color they chose.
class Avatar extends StatelessWidget {
  const Avatar(
      {super.key, this.name, this.color, this.photo, this.radius = 20});

  /// Null while there is nobody yet.
  final String? name;
  final String? color;

  /// Until it is loaded, or when it can't be, the initial shows.
  final String? photo;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final background = favoriteColor(color);
    final initial = (name ?? '').trim();
    final ink = inkOn(background);
    final circle = CircleAvatar(
      radius: radius,
      backgroundColor: background,
      child: initial.isEmpty
          ? Icon(Icons.favorite, color: ink, size: radius)
          : Text(
              initial.characters.first.toUpperCase(),
              textScaler: TextScaler.noScaling,
              style: AppTextStyles.headlineSm
                  .copyWith(color: ink, fontSize: radius * 0.85),
            ),
    );
    return ExcludeSemantics(
      child: switch (photo) {
        final photo? => Stack(
            children: [
              circle,
              Positioned.fill(child: ClipOval(child: _photo(photo))),
            ],
          ),
        null => circle,
      },
    );
  }

  Widget _photo(String photo) => Consumer(
        builder: (context, ref, _) => StoredPhoto(
          image: ChatImage(
            ref.watch(mediaStoreProvider),
            photo,
            MediaVariant.preview,
            covers: (radius * 2 * MediaQuery.devicePixelRatioOf(context)).ceil(),
          ),
        ),
      );
}
