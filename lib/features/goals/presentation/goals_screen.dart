import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers/couple_provider.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_well.dart';
import '../../../shared/widgets/streak_badge.dart';
import '../../journal/data/journal_providers.dart';
import '../data/goals_providers.dart';
import '../domain/goal.dart';

class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(goalsProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(goalsFilterProvider);
    final goalsAsync = ref.watch(goalsProvider);
    final goals = ref.watch(filteredGoalsProvider);
    final streak = ref.watch(journalStreakProvider).valueOrNull;
    final partnerName = ref.watch(currentPartnerProvider)?.name;

    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 120),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 60),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              NeuCard(
                                padding: const EdgeInsets.all(8),
                                borderRadius: 9999,
                                child: const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Icon(
                                    Icons.person,
                                    color: NeuColors.onSurfaceVariant,
                                    size: 20,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                'Twofold',
                                style: AppTextStyles.display.copyWith(
                                  color: NeuColors.onSurface,
                                ),
                              ),
                              const Spacer(),
                              if (streak != null && streak.currentStreak > 0)
                                StreakBadge(count: streak.currentStreak),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: NeuWell(
                            borderRadius: 9999,
                            padding: const EdgeInsets.all(4),
                            child: Row(
                              children: List.generate(3, (index) {
                                final labels = ['Mine', partnerName ?? 'His', 'Joint'];
                                final values = GoalOwnerType.values;
                                final isActive = filter == values[index];
                                return Expanded(
                                  child: GestureDetector(
                                    onTap: () =>
                                        ref
                                                .read(
                                                  goalsFilterProvider.notifier,
                                                )
                                                .state =
                                            values[index],
                                    child: AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: isActive
                                            ? NeuColors.surfaceContainerHigh
                                            : Colors.transparent,
                                        borderRadius: BorderRadius.circular(
                                          9999,
                                        ),
                                        boxShadow: isActive
                                            ? NeuShadows.extrudedSmall()
                                            : [],
                                      ),
                                      child: Center(
                                        child: Text(
                                          labels[index],
                                          style: AppTextStyles.bodyMd.copyWith(
                                            color: isActive
                                                ? NeuColors.onSurface
                                                : NeuColors.onSurfaceVariant,
                                            fontWeight: isActive
                                                ? FontWeight.w600
                                                : FontWeight.w400,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            child: goalsAsync.when(
                              loading: () => const Center(
                                child: CircularProgressIndicator(
                                  color: NeuColors.primary,
                                ),
                              ),
                              error: (error, _) => Center(
                                child: NeuCard(
                                  padding: const EdgeInsets.all(24),
                                  onTap: () =>
                                      ref.read(goalsProvider.notifier).load(),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        'Could not load goals',
                                        style: AppTextStyles.bodyMd.copyWith(
                                          color: NeuColors.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        'Tap to retry',
                                        style: AppTextStyles.labelCaps.copyWith(
                                          color: NeuColors.primary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              data: (_) {
                                if (goals.isEmpty) {
                                  return Center(
                                    child: SizedBox(
                                      width: double.infinity,
                                      child: _buildEmptyState(filter, partnerName),
                                    ),
                                  );
                                }
                                return Column(
                                  children: [
                                    for (var i = 0; i < goals.length; i++) ...[
                                      if (i > 0) const SizedBox(height: 16),
                                      _buildGoalCard(goals[i]),
                                    ],
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 88,
            right: 20,
            child: NeuButton(
              onTap: () async {
                await context.push('/goals/new');
                if (mounted) {
                  ref.read(goalsProvider.notifier).refresh();
                }
              },
              size: 56,
              circle: true,
              color: NeuColors.primary,
              child: const Icon(
                Icons.add,
                color: NeuColors.onPrimary,
                size: 28,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(GoalOwnerType filter, String? partnerName) {
    final partnerLabel = partnerName ?? 'Your partner';
    final messages = {
      GoalOwnerType.mine: 'No personal goals yet.\nCreate one to get started!',
      GoalOwnerType.his: '$partnerLabel hasn\u2019t added\ngoals yet.',
      GoalOwnerType.joint: 'No shared goals yet.\nPlan something together!',
    };
    return NeuWell(
      borderRadius: 32,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      child: Column(
        children: [
          Icon(
            Icons.flag_outlined,
            size: 40,
            color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 16),
          Text(
            messages[filter]!,
            textAlign: TextAlign.center,
            style: AppTextStyles.bodyMd.copyWith(
              color: NeuColors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGoalCard(Goal goal) {
    final hasTasks = goal.totalCount > 0;
    return NeuCard(
      padding: const EdgeInsets.all(24),
      onTap: () => context.push('/goals/detail?id=${goal.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.title,
                  style: AppTextStyles.headlineMd.copyWith(
                    color: NeuColors.onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  border: Border.all(color: NeuColors.outlineVariant),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  goal.period.name[0].toUpperCase() +
                      goal.period.name.substring(1),
                  style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Icon(
                goal.deadline != null ? Icons.event : Icons.flag,
                color: NeuColors.onSurfaceVariant,
                size: 24,
              ),
            ],
          ),
          if (hasTasks) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  'Progress',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Text(
                  '${goal.doneCount} / ${goal.totalCount}',
                  style: AppTextStyles.headlineSm.copyWith(
                    color: NeuColors.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            NeuWell(
              borderRadius: 9999,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(9999),
                child: SizedBox(
                  height: 8,
                  width: double.infinity,
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: goal.progressPct / 100,
                    child: Container(
                      decoration: BoxDecoration(
                        color: NeuColors.primaryContainer,
                        boxShadow: [
                          BoxShadow(
                            color: NeuColors.primaryContainer.withValues(
                              alpha: 0.5,
                            ),
                            blurRadius: 6,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ] else ...[
            const SizedBox(height: 12),
            Text(
              goal.description ?? 'No milestones yet',
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}
