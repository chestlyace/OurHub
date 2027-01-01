import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A color like `#adc6ff`, or the app's own when there is none.
Color favoriteColor(String? hex) {
  final value = int.tryParse(hex?.replaceFirst('#', '') ?? '', radix: 16);
  return value == null ? NeuColors.primary : Color(0xFF000000 | value);
}

/// Someone's initial on the color they chose.
class Avatar extends StatelessWidget {
  const Avatar({super.key, this.name, this.color, this.radius = 20});

  /// Null while there is nobody yet.
  final String? name;
  final String? color;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final background = favoriteColor(color);
    final initial = (name ?? '').trim();
    final ink = background.computeLuminance() > 0.35
        ? NeuColors.background
        : NeuColors.onSurface;
    return ExcludeSemantics(
      child: CircleAvatar(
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
      ),
    );
  }
}
