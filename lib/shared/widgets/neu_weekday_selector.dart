import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class NeuWeekdaySelector extends StatelessWidget {
  const NeuWeekdaySelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final List<int> selected;
  final ValueChanged<List<int>> onChanged;

  static const _labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: List.generate(7, (i) {
        final isActive = selected.contains(i);
        return GestureDetector(
          onTap: () {
            final next = List<int>.from(selected);
            if (isActive) {
              next.remove(i);
            } else {
              next.add(i);
              next.sort();
            }
            onChanged(next);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isActive
                  ? NeuColors.primaryContainer
                  : NeuColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              boxShadow: isActive ? NeuShadows.extrudedSmall() : [],
            ),
            child: Center(
              child: Text(
                _labels[i],
                style: AppTextStyles.bodyMd.copyWith(
                  color: isActive ? NeuColors.onPrimary : NeuColors.onSurfaceVariant,
                  fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}
