import 'package:flutter/material.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

class StreakBanner extends StatelessWidget {
  const StreakBanner({super.key, required this.streak});

  final JournalStreak streak;

  @override
  Widget build(BuildContext context) {
    if (streak.currentStreak == 0 && streak.longestStreak == 0) {
      return const SizedBox.shrink();
    }

    return NeuWell(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          const Text('🔥', style: TextStyle(fontSize: 28)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${streak.currentStreak} day streak',
                  style: AppTextStyles.headlineSm.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
                if (streak.longestStreak > streak.currentStreak) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Best: ${streak.longestStreak} days',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: NeuColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
