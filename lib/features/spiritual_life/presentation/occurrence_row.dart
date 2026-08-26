import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import '../domain/prayer_schedule.dart';

class OccurrenceRow extends StatelessWidget {
  const OccurrenceRow({
    super.key,
    required this.occurrence,
    required this.onConfirm,
    required this.onReschedule,
  });

  final PrayerOccurrence occurrence;
  final VoidCallback onConfirm;
  final VoidCallback onReschedule;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (occurrence.status) {
      OccurrenceStatus.done => NeuColors.primary,
      OccurrenceStatus.missed => NeuColors.error,
      OccurrenceStatus.rescheduled => NeuColors.tertiary,
      _ => NeuColors.onSurfaceVariant,
    };
    return NeuCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  occurrence.occurrenceDate.toLocal().toString().split(' ')[0],
                  style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: statusColor.withValues(alpha: 0.4)),
                ),
                child: Text(occurrence.status.name,
                    style: AppTextStyles.labelCaps.copyWith(color: statusColor)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              _check('You', occurrence.aDone, onConfirm),
              const SizedBox(width: 12),
              _check('Partner', occurrence.bDone, onConfirm),
              const Spacer(),
              if (occurrence.status == OccurrenceStatus.missed)
                TextButton(onPressed: onReschedule, child: const Text('Reschedule')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _check(String label, bool done, VoidCallback onTap) => GestureDetector(
        onTap: onTap,
        child: Row(
          children: [
            Icon(done ? Icons.check_circle : Icons.circle_outlined,
                color: done ? NeuColors.primary : NeuColors.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(label,
                style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
          ],
        ),
      );
}
