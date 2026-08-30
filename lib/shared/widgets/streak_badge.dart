import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: neuInverted(radius: 9999),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$count',
            style: AppTextStyles.headlineSm.copyWith(
              color: NeuColors.onSurface,
            ),
          ),
          const SizedBox(width: 2),
          const Text('🔥', style: TextStyle(fontSize: 16)),
        ],
      ),
    );
  }
}
