import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../theme/motion.dart';
import 'pressable.dart';

/// The days in a row that you both took part. Rolls up when it grows.
class StreakBadge extends StatelessWidget {
  const StreakBadge({super.key, required this.count, this.onTap});

  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Pressable(
      onTap: onTap,
      label: count == 1 ? 'Streak: 1 day' : 'Streak: $count days',
      radius: 9999,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: neuInverted(radius: 9999),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.local_fire_department,
                size: 18, color: NeuColors.tertiary),
            const SizedBox(width: 4),
            ClipRect(
              child: AnimatedSwitcher(
                duration: Motion.of(context, Motion.together),
                switchInCurve: Motion.curve,
                switchOutCurve: Motion.curve,
                transitionBuilder: (child, animation) => SlideTransition(
                  position: Tween(
                    // The new number comes from below, the old one leaves up.
                    begin: Offset(0, child.key == ValueKey(count) ? 1 : -1),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
                child: Text(
                  '$count',
                  key: ValueKey(count),
                  style: AppTextStyles.headlineSm
                      .copyWith(color: NeuColors.onSurface),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
