import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/streak_badge.dart';
import '../../../shared/widgets/streak_calendar_sheet.dart';
import '../data/spiritual_life_providers.dart';
import '../data/spiritual_life_repository.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import 'add_prayer_point_sheet.dart';
import 'add_prayer_schedule_sheet.dart';
import 'prayer_point_card.dart';
import 'prayer_schedule_card.dart';
import 'sheets.dart';
import 'small_parts.dart';

/// Everything about prayer, as one sliver of a page.
class PrayerTab extends ConsumerWidget {
  const PrayerTab({super.key, this.keyOf});

  /// The key of something that a notification may open, such as `prayer-3`.
  final Key Function(String item)? keyOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = ref.watch(prayerStreakProvider).valueOrNull;
    void addPoint() => showSheet(context, const AddPrayerPointSheet());
    void addSchedule() => showSheet(context, const AddPrayerScheduleSheet());
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ListHeading(
            key: keyOf?.call('points'),
            title: 'Prayer points',
            addLabel: 'Add prayer point',
            onAdd: addPoint,
          ),
        ),
        SliverLoaded(
          value: ref.watch(prayerPointsProvider),
          failed: 'Couldn’t load your prayer points',
          onRetry: () => ref.read(prayerPointsProvider.notifier).load(),
          builder: (context, points) => _points(points, addPoint),
        ),
        SliverToBoxAdapter(
          child: ListHeading(
            title: 'Prayer times',
            addLabel: 'Add prayer time',
            onAdd: addSchedule,
            streak: streak == null
                ? null
                : StreakBadge(
                    count: streak.currentStreak,
                    onTap: () => StreakCalendarSheet.show(
                      context,
                      load: ref
                          .read(spiritualLifeRepositoryProvider)
                          .getPrayerStreakCalendar,
                    ),
                  ),
          ),
        ),
        SliverLoaded(
          value: ref.watch(prayerSchedulesProvider),
          failed: 'Couldn’t load your prayer times',
          onRetry: () => ref.read(prayerSchedulesProvider.notifier).load(),
          skeletons: const [SkeletonCard(height: 200)],
          builder: (context, schedules) => SliverMainAxisGroup(
            slivers: [
              if (schedules.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.schedule,
                    text: 'When would you like to pray together?',
                    action: 'Add a prayer time',
                    onAction: addSchedule,
                  ),
                ),
              SliverItems<PrayerSchedule>(
                items: schedules,
                idOf: (schedule) => schedule.id,
                itemBuilder: (_, schedule) => PrayerScheduleCard(
                  key: keyOf?.call('prayer-${schedule.id}'),
                  schedule: schedule,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _points(List<PrayerPoint> points, VoidCallback onAdd) {
    final open = [
      for (final point in points)
        if (point.answeredAt == null) point
    ];
    final answered = [
      for (final point in points)
        if (point.answeredAt != null) point
    ]..sort((a, b) => b.answeredAt!.compareTo(a.answeredAt!));
    return SliverMainAxisGroup(
      slivers: [
        if (open.isEmpty)
          SliverToBoxAdapter(
            child: EmptyState(
              icon: Icons.volunteer_activism_outlined,
              text: 'What would you like to pray for together?',
              action: 'Add a prayer point',
              onAction: onAdd,
            ),
          ),
        SliverItems<PrayerPoint>(
          items: open,
          idOf: (point) => point.id,
          itemBuilder: (_, point) => PrayerPointCard(point: point),
        ),
        if (answered.isNotEmpty)
          SliverToBoxAdapter(child: AnsweredPrayers(points: answered)),
      ],
    );
  }
}
