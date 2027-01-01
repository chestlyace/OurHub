import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/pressable.dart';
import '../../../shared/widgets/tick.dart';
import '../domain/prayer_schedule.dart';
import 'prayer_week.dart';
import 'small_parts.dart';

/// One prayer time among all the days of a schedule.
class OccurrenceRow extends ConsumerWidget {
  const OccurrenceRow({
    super.key,
    required this.occurrence,
    required this.today,
    required this.onToggle,
    required this.onMove,
  });

  final PrayerOccurrence occurrence;
  final DateTime today;
  final VoidCallback onToggle;
  final VoidCallback onMove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final partner = ref.watch(currentPartnerProvider)?.name ?? 'your partner';
    final date = formatShortDate(occurrence.occurrenceDate);
    final mark = occurrence.mark(today);
    void toggle() {
      lightTap();
      onToggle();
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: [
          Expanded(
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(date,
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurface)),
                  Text(
                    occurrence.words(today, partner: partner),
                    style: AppTextStyles.labelCaps.copyWith(
                      color: mark == DayMark.both
                          ? NeuColors.primary
                          : NeuColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (mark == DayMark.missed)
            QuietButton('Move', label: 'Move $date', onTap: onMove),
          if (!occurrence.day.isAfter(today))
            Semantics(
              checked: occurrence.mineDone,
              label: 'You, $date',
              onTap: toggle,
              excludeSemantics: true,
              child: Pressable(
                onTap: toggle,
                child: Tick(done: occurrence.mineDone),
              ),
            ),
        ],
      ),
    );
  }
}
