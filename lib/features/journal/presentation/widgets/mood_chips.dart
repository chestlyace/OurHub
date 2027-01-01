import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../domain/moods.dart';

class MoodChips extends StatelessWidget {
  const MoodChips({super.key, required this.selected, required this.onChanged});

  final String? selected;
  final void Function(String? mood) onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final MapEntry(key: name, value: mood) in moods.entries)
            ChoiceChip(
              label: Text(mood.label),
              avatar: Icon(mood.icon,
                  size: 16,
                  color: name == selected
                      ? NeuColors.onPrimaryContainer
                      : NeuColors.onSurfaceVariant),
              showCheckmark: false,
              selected: name == selected,
              onSelected: (on) => onChanged(on ? name : null),
              shape: const StadiumBorder(),
              side: BorderSide.none,
              backgroundColor: NeuColors.surfaceContainerHigh,
              selectedColor: NeuColors.primaryContainer,
              labelStyle: AppTextStyles.bodyMd.copyWith(
                fontSize: 13,
                color: name == selected
                    ? NeuColors.onPrimaryContainer
                    : NeuColors.onSurface,
              ),
            ),
        ],
      );
}
