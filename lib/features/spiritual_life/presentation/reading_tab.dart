import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/shared/widgets/streak_calendar_sheet.dart';
import '../data/spiritual_life_repository.dart';
import '../data/spiritual_life_providers.dart';
import 'add_reading_plan_sheet.dart';
import 'reading_plan_card.dart';

class ReadingTab extends ConsumerWidget {
  const ReadingTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(readingPlansProvider);
    final streakAsync = ref.watch(readingStreakProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Reading Plans',
                  style: AppTextStyles.headlineMd
                      .copyWith(color: NeuColors.onSurface)),
              const SizedBox(width: 8),
              streakAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (streak) {
                  if (streak.currentStreak == 0) return const SizedBox.shrink();
                  return GestureDetector(
                    onTap: () async {
                      final repo = ref.read(spiritualLifeRepositoryProvider);
                      final calendar = await repo.getReadingStreakCalendar();
                      if (context.mounted) {
                        showModalBottomSheet(
                          context: context,
                          backgroundColor: Colors.transparent,
                          isScrollControlled: true,
                          builder: (_) =>
                              StreakCalendarSheet(calendar: calendar),
                        );
                      }
                    },
                    child: NeuCard(
                      borderRadius: 9999,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('🔥',
                              style: TextStyle(fontSize: 16)),
                          const SizedBox(width: 4),
                          Text('${streak.currentStreak}',
                              style: AppTextStyles.labelCaps.copyWith(
                                  color: NeuColors.onSurface,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => _addPlan(context, ref),
                child: Row(children: [
                  const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text('New Plan', style: AppTextStyles.labelCaps),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          plans.when(
            data: (list) {
              if (list.isEmpty) {
                return _emptyState('No reading plans yet.\nStart one together!');
              }
              return Column(
                children: list.map((p) => ReadingPlanCard(plan: p)).toList(),
              );
            },
            loading: () => const Center(
                child: CircularProgressIndicator(color: NeuColors.primary)),
            error: (e, _) => _emptyState('Could not load plans.'),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(String message) {
    return NeuWell(
      borderRadius: 32,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(
            Icons.menu_book_outlined,
            size: 40,
            color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            message,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ],
      ),
    );
  }

  void _addPlan(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddReadingPlanSheet(
        onCreate: ({required title, required sourceType, required totalChapters,
            required startDate, required endDate}) {
          ref.read(readingPlansProvider.notifier).create(
                title: title,
                sourceType: sourceType,
                totalChapters: totalChapters,
                startDate: startDate,
                endDate: endDate,
              );
        },
      ),
    );
  }
}
