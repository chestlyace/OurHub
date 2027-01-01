import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../theme/motion.dart';
import 'pressable.dart';

class NeuToggle extends StatelessWidget {
  const NeuToggle({
    super.key,
    required this.value,
    required this.onChanged,
    required this.label,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;

  /// What it turns on, for screen readers.
  final String label;

  void _change() {
    lightTap();
    onChanged!(!value);
  }

  @override
  Widget build(BuildContext context) {
    final onTap = onChanged == null ? null : _change;
    return Semantics(
      toggled: value,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Pressable(
        onTap: onTap,
        radius: 9999,
        child: Container(
          width: 56,
          height: 32,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: value
                ? NeuColors.primaryContainer
                : NeuColors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(9999),
            boxShadow: NeuShadows.extruded(spread: 2, blur: 4),
          ),
          child: AnimatedAlign(
            duration: Motion.of(context, Motion.press),
            curve: Motion.curve,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 24,
              height: 24,
              decoration: neuExtrudedCircle(
                color: value ? NeuColors.primary : NeuColors.outline,
                spread: 3,
                blur: 6,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
