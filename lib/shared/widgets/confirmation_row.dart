import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class ConfirmationRow extends StatelessWidget {
  const ConfirmationRow({
    super.key,
    required this.aDone,
    required this.bDone,
    required this.onToggleA,
    required this.onToggleB,
    this.aLabel = 'You',
    this.bLabel = 'Partner',
  });

  final bool aDone;
  final bool bDone;
  final VoidCallback onToggleA;
  final VoidCallback onToggleB;
  final String aLabel;
  final String bLabel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _check(aLabel, aDone, onToggleA),
        const SizedBox(width: 12),
        _check(bLabel, bDone, onToggleB),
      ],
    );
  }

  Widget _check(String label, bool done, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.circle_outlined,
              color: done ? NeuColors.primary : NeuColors.onSurfaceVariant,
              size: 20,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
}
