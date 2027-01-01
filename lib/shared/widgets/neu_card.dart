import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../theme/card_shadow.dart';
import 'pressable.dart';

class NeuCard extends StatelessWidget {
  const NeuCard({
    super.key,
    this.child,
    this.padding,
    this.margin,
    this.borderRadius = 16,
    this.onTap,
    this.color,
  });

  final Widget? child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final VoidCallback? onTap;

  final Color? color;

  @override
  Widget build(BuildContext context) {
    Widget card = CustomPaint(
      painter: CardPainter(
        radius: borderRadius,
        color: color ?? NeuColors.card,
        pixelRatio: MediaQuery.devicePixelRatioOf(context),
      ),
      child: Padding(padding: padding ?? EdgeInsets.zero, child: child),
    );
    if (onTap != null) {
      card = Pressable(onTap: onTap, radius: borderRadius, child: card);
    }
    return margin == null ? card : Padding(padding: margin!, child: card);
  }
}
