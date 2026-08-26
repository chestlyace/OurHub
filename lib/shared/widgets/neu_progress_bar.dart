import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

class NeuProgressBar extends StatelessWidget {
  const NeuProgressBar({super.key, required this.progress});
  final double progress;

  @override
  Widget build(BuildContext context) {
    return NeuWell(
      borderRadius: 9999,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(9999),
        child: SizedBox(
          height: 8,
          width: double.infinity,
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: (progress.clamp(0, 100)) / 100,
            child: Container(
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
    );
  }
}
