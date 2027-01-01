import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/widgets/loaded.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/streak_badge.dart';
import '../../../shared/widgets/streak_calendar_sheet.dart';
import '../data/spiritual_life_providers.dart';
import '../data/spiritual_life_repository.dart';
import '../domain/reading_plan.dart';
import 'add_reading_plan_sheet.dart';
import 'reading_plan_card.dart';
import 'sheets.dart';
import 'small_parts.dart';

/// The reading plans, as one sliver of a page.
class ReadingTab extends ConsumerWidget {
  const ReadingTab({super.key, this.keyOf});

  /// The key of something that a notification may open, such as `reading-3`.
  final Key Function(String item)? keyOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final streak = ref.watch(readingStreakProvider).valueOrNull;
    void add() => showSheet(context, const AddReadingPlanSheet());
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(
          child: ListHeading(
            title: 'Reading plans',
            addLabel: 'Add reading plan',
            onAdd: add,
            streak: streak == null
                ? null
                : StreakBadge(
                    count: streak.currentStreak,
                    onTap: () => StreakCalendarSheet.show(
                      context,
                      load: ref
                          .read(spiritualLifeRepositoryProvider)
                          .getReadingStreakCalendar,
                    ),
                  ),
          ),
        ),
        SliverLoaded(
          value: ref.watch(readingPlansProvider),
          failed: 'Couldn’t load your reading plans',
          onRetry: () => ref.read(readingPlansProvider.notifier).load(),
          skeletons: const [SkeletonCard(height: 200)],
          builder: (context, plans) => SliverMainAxisGroup(
            slivers: [
              if (plans.isEmpty)
                SliverToBoxAdapter(
                  child: EmptyState(
                    icon: Icons.menu_book_outlined,
                    text: 'What would you like to read together?',
                    action: 'Start a reading plan',
                    onAction: add,
                  ),
                ),
              SliverItems<ReadingPlan>(
                items: plans,
                idOf: (plan) => plan.id,
                itemBuilder: (_, plan) => ReadingPlanCard(
                  key: keyOf?.call('reading-${plan.id}'),
                  plan: plan,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
