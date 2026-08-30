import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

class ConfirmationRow extends ConsumerWidget {
  const ConfirmationRow({
    super.key,
    required this.aDone,
    required this.bDone,
    required this.onToggleA,
    required this.onToggleB,
    this.aLabel = 'You',
    this.bLabel,
  });

  final bool aDone;
  final bool bDone;
  final VoidCallback onToggleA;
  final VoidCallback onToggleB;
  final String aLabel;
  final String? bLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final labelB = bLabel ?? ref.watch(currentPartnerProvider)?.name ?? 'Partner';
    return Row(
      children: [
        _check(aLabel, aDone, onToggleA),
        const SizedBox(width: 12),
        _check(labelB, bDone, onToggleB),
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
