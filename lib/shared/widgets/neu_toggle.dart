import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class NeuToggle extends StatelessWidget {
  const NeuToggle({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => onChanged(!value),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 300),
        width: 56,
        height: 32,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: value ? NeuColors.primaryContainer : NeuColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(9999),
          boxShadow: [
            BoxShadow(
              color: NeuColors.shadowDark,
              offset: const Offset(2, 2),
              blurRadius: 4,
            ),
            BoxShadow(
              color: NeuColors.shadowLight,
              offset: const Offset(-2, -2),
              blurRadius: 4,
            ),
          ],
        ),
        child: AnimatedAlign(
          duration: const Duration(milliseconds: 300),
          alignment: value ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: value ? NeuColors.primary : NeuColors.surfaceVariant,
              shape: BoxShape.circle,
              boxShadow: NeuShadows.extrudedSmall(),
            ),
          ),
        ),
      ),
    );
  }
}
