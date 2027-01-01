import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

/// Your own tick, which you can set and undo, next to your partner's, which
/// only they can change.
class ConfirmationRow extends ConsumerWidget {
  const ConfirmationRow({
    super.key,
    required this.mineDone,
    required this.partnerDone,
    required this.onToggle,
  });

  final bool mineDone;
  final bool partnerDone;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partner = ref.watch(currentPartnerProvider)?.name ?? 'Partner';
    return Row(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onToggle,
          child: _check('You', mineDone),
        ),
        const SizedBox(width: 12),
        _check(partner, partnerDone),
      ],
    );
  }

  Widget _check(String label, bool done) => Row(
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
      );
}
