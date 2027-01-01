import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/avatar.dart';
import '../../../shared/widgets/neu_card.dart';
import '../domain/calendar_event.dart';

/// Who added [event]: "you" or the partner's name, and the color they chose.
({String? name, Color color}) creatorOf(WidgetRef ref, CalendarEvent event) {
  final me = ref.watch(currentUserProvider);
  if (me?.id == event.createdBy) {
    return (name: 'you', color: favoriteColor(me?.favoriteColor));
  }
  final partner = ref.watch(currentPartnerProvider);
  return partner?.id == event.createdBy
      ? (name: partner?.name, color: favoriteColor(partner?.favoriteColor))
      : (name: null, color: favoriteColor(null));
}

class CreatorDot extends StatelessWidget {
  const CreatorDot({super.key, required this.color, this.size = 12});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: DecoratedBox(
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      );
}

String _times(EventOccurrence occurrence) {
  if (occurrence.event.allDay) return 'All day';
  final start = formatTime(occurrence.start);
  return switch (occurrence.end) {
    null => start,
    final end => '$start – ${formatTime(end)}',
  };
}

String _repeats(EventRepeat repeat) =>
    'Repeats ${repeat.label.toLowerCase()}';

class _Mark extends StatelessWidget {
  const _Mark(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Icon(icon,
            size: 18,
            color: NeuColors.onSurfaceVariant,
            semanticLabel: label),
      );
}

/// An event in the list.
class EventCard extends ConsumerWidget {
  const EventCard(
    this.occurrence, {
    super.key,
    required this.onTap,
    required this.showDate,
  });

  final EventOccurrence occurrence;
  final VoidCallback onTap;

  /// Not where the day is already in the heading.
  final bool showDate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final event = occurrence.event;
    final creator = creatorOf(ref, event);
    final location = event.location ?? '';
    final countsDown = event.isMajor && daysUntil(occurrence.start) >= 0;
    final quiet =
        AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant);

    return NeuCard(
      padding: const EdgeInsets.all(16),
      onTap: onTap,
      child: Row(
        children: [
          Semantics(
            label: creator.name == null ? null : 'Added by ${creator.name}',
            child: CreatorDot(color: creator.color),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (event.isMajor)
                      const Padding(
                        padding: EdgeInsets.only(right: 4),
                        child: Icon(Icons.star_rounded,
                            size: 18,
                            color: NeuColors.tertiary,
                            semanticLabel: 'Major'),
                      ),
                    Expanded(
                      child: Text(
                        event.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppTextStyles.headlineSm
                            .copyWith(color: NeuColors.onSurface),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  showDate
                      ? '${formatShortDate(occurrence.start)} · ${_times(occurrence)}'
                      : _times(occurrence),
                  style: quiet,
                ),
                if (location.isNotEmpty)
                  Text(location,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: quiet),
                if (countsDown)
                  Text(
                    countdown(occurrence.start),
                    style: quiet.copyWith(color: NeuColors.tertiary),
                  ),
              ],
            ),
          ),
          if (event.repeat case final repeat?)
            _Mark(Icons.repeat, _repeats(repeat)),
          if (event.reminderLeadMinutes != null)
            const _Mark(Icons.notifications_none, 'With a reminder'),
          if (event.isExported)
            const _Mark(Icons.cloud_done_outlined, 'In Google Calendar'),
        ],
      ),
    );
  }
}

/// The next major event, above the others.
class ComingUpCard extends StatelessWidget {
  const ComingUpCard(this.occurrence, {super.key, required this.onTap});

  final EventOccurrence occurrence;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final quiet =
        AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant);
    return NeuCard(
      padding: const EdgeInsets.all(20),
      onTap: onTap,
      child: SizedBox(
        width: double.infinity,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.star_rounded,
                    size: 18, color: NeuColors.tertiary),
                const SizedBox(width: 6),
                Expanded(child: Text('Coming up', style: quiet)),
                if (occurrence.event.repeat case final repeat?)
                  _Mark(Icons.repeat, _repeats(repeat)),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              occurrence.event.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style:
                  AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface),
            ),
            Text(
              countdown(occurrence.start),
              style: AppTextStyles.headlineSm
                  .copyWith(color: NeuColors.tertiary),
            ),
            const SizedBox(height: 4),
            Text(
              '${formatShortDate(occurrence.start)} · ${_times(occurrence)}',
              style: quiet,
            ),
          ],
        ),
      ),
    );
  }
}
