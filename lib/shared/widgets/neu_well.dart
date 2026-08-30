import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class NeuWell extends StatelessWidget {
  const NeuWell({
    super.key,
    this.child,
    this.padding,
    this.borderRadius = 16,
    this.color,
  });

  final Widget? child;
  final EdgeInsetsGeometry? padding;
  final double borderRadius;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: neuInverted(radius: borderRadius, color: color),
      child: child,
    );
  }
}
