import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import 'pressable.dart';

/// A raised button, usually around an icon.
class NeuButton extends StatelessWidget {
  const NeuButton({
    super.key,
    required this.onTap,
    required this.label,
    this.child,
    this.size = 48,
    this.circle = true,
    this.color,
  });

  final VoidCallback? onTap;

  /// For screen readers, and shown when a mouse rests on the button.
  final String label;
  final Widget? child;
  final double size;
  final bool circle;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: Pressable(
        onTap: onTap,
        label: label,
        radius: circle ? size / 2 : 12,
        child: Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: circle
              ? neuExtrudedCircle(color: color, spread: 3, blur: 6)
              : neuExtruded(radius: 12, color: color, spread: 3, blur: 6),
          child: child,
        ),
      ),
    );
  }
}

/// A raised button around a word or two.
class NeuPillButton extends StatelessWidget {
  const NeuPillButton({
    super.key,
    required this.onTap,
    required this.child,
    this.label,
    this.padding,
    this.color,
    this.active = false,
  });

  final VoidCallback? onTap;
  final Widget child;
  final String? label;
  final EdgeInsetsGeometry? padding;
  final Color? color;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      label: label,
      selected: active ? true : null,
      radius: 9999,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: padding ??
            const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        decoration: active
            ? BoxDecoration(
                color: NeuColors.primaryContainer,
                borderRadius: BorderRadius.circular(9999),
              )
            : neuExtruded(radius: 9999, color: color, spread: 3, blur: 6),
        child: child,
      ),
    );
  }
}

/// The one button of a screen or sheet that does what the screen is for.
class MainButton extends StatelessWidget {
  const MainButton({
    super.key,
    required this.label,
    required this.onTap,
    this.busy = false,
  });

  final String label;

  /// Null while something is missing.
  final VoidCallback? onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    final color = enabled ? NeuColors.onPrimary : NeuColors.onSurfaceVariant;
    return SizedBox(
      width: double.infinity,
      child: Pressable(
        onTap: enabled ? onTap : null,
        label: busy ? '$label, please wait' : label,
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          alignment: Alignment.center,
          decoration: neuExtruded(
            radius: 12,
            color: enabled ? NeuColors.primary : NeuColors.surfaceContainerHigh,
            spread: 3,
            blur: 6,
          ),
          child: busy
              ? SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: color),
                )
              : Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppTextStyles.bodyLg.copyWith(
                    color: color,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
      ),
    );
  }
}
