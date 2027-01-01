import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';

/// One of a few, as small buttons that wrap where there is no room.
class ChoicePills<T> extends StatelessWidget {
  const ChoicePills({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
  });

  final Map<T, String> options;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: 8,
        children: [
          for (final MapEntry(key: option, value: label) in options.entries)
            NeuPillButton(
              active: option == selected,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              onTap: () => onChanged(option),
              child: Text(
                label,
                style: AppTextStyles.bodyMd.copyWith(
                  color: option == selected
                      ? NeuColors.onPrimaryContainer
                      : NeuColors.onSurface,
                  fontWeight: option == selected ? FontWeight.w600 : null,
                ),
              ),
            ),
        ],
      );
}
