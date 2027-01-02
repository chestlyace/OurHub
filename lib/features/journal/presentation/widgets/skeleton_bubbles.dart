import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';

/// The shapes of messages that are still loading. They stand still.
class SkeletonBubbles extends StatelessWidget {
  const SkeletonBubbles({super.key});

  /// Width as a part of the screen, height, and whether it is yours.
  static const _bubbles = [
    (0.55, 44.0, false),
    (0.7, 64.0, false),
    (0.4, 44.0, true),
    (0.65, 84.0, true),
    (0.5, 44.0, false),
    (0.6, 64.0, true),
  ];

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Loading',
        child: ListView(
          reverse: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
          children: [
            for (final (width, height, mine) in _bubbles.reversed)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Align(
                  alignment:
                      mine ? Alignment.centerRight : Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: width,
                    child: Container(
                      height: height,
                      decoration: BoxDecoration(
                        color: NeuColors.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(20),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}
