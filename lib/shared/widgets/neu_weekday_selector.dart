import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../dates.dart';
import 'pressable.dart';

/// Chooses days of the week, kept as Monday 0 to Sunday 6.
class NeuWeekdaySelector extends StatelessWidget {
  const NeuWeekdaySelector({
    super.key,
    required this.selected,
    required this.onChanged,
  });

  final List<int> selected;
  final ValueChanged<List<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        // Seven buttons beside each other are too narrow to hit on most phones.
        final width = box.maxWidth / (box.maxWidth >= 7 * 48 ? 7 : 4);
        return Wrap(
          children: [
            for (final weekday in weekOrder)
              SizedBox(width: width, child: _day(weekday - 1)),
          ],
        );
      },
    );
  }

  Widget _day(int day) {
    final name = weekdayNames[day];
    final isActive = selected.contains(day);
    return Pressable(
      label: name,
      selected: isActive,
      onTap: () => onChanged(isActive
          ? [for (final other in selected) if (other != day) other]
          : ([...selected, day]..sort())),
      child: Container(
        height: 44,
        margin: const EdgeInsets.all(3),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive
              ? NeuColors.primaryContainer
              : NeuColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(12),
          boxShadow: isActive ? NeuShadows.extrudedSmall() : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            name.substring(0, 3),
            style: AppTextStyles.bodyMd.copyWith(
              color: isActive
                  ? NeuColors.onPrimaryContainer
                  : NeuColors.onSurfaceVariant,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    );
  }
}
