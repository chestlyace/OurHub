import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../theme/motion.dart';

class NeuProgressBar extends StatelessWidget {
  const NeuProgressBar({super.key, required this.progress});

  /// From 0 to 100.
  final double progress;

  @override
  Widget build(BuildContext context) {
    final percent = progress.clamp(0.0, 100.0);
    return Semantics(
      label: 'Progress',
      value: '${percent.round()}%',
      child: NeuWell(
        borderRadius: 9999,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(9999),
          child: SizedBox(
            height: 8,
            width: double.infinity,
            child: TweenAnimationBuilder(
              tween: Tween<double>(end: percent / 100),
              duration: Motion.of(context, Motion.open),
              curve: Motion.curve,
              builder: (context, width, child) => FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: width,
                child: child,
              ),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: NeuColors.primaryContainer,
                  boxShadow: [
                    BoxShadow(
                      color: NeuColors.primaryContainer.withValues(alpha: 0.5),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
