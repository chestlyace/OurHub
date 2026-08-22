import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ourhub/features/journal/data/journal_providers.dart';
import 'package:ourhub/features/journal/data/journal_repository.dart';
import 'package:ourhub/features/journal/presentation/filter_journal_sheet.dart';
import 'package:ourhub/features/journal/presentation/widgets/journal_entry_card.dart';
import 'package:ourhub/features/journal/presentation/widgets/streak_calendar_sheet.dart';

import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';

final _currentUserIdProvider = FutureProvider<int>((ref) async {
  final prefs = await SharedPreferences.getInstance();
  return prefs.getInt('user_id') ?? 0;
});

class JournalFeedScreen extends ConsumerWidget {
  const JournalFeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(journalFeedProvider);
    final streakAsync = ref.watch(journalStreakProvider);
    final userIdAsync = ref.watch(_currentUserIdProvider);

    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          Column(
            children: [
              _buildTopBar(context, ref, streakAsync),
              Expanded(
                child: feedAsync.when(
                  loading: () => const Center(
                    child: CircularProgressIndicator(color: NeuColors.primary),
                  ),
                  error: (e, _) => Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Failed to load entries',
                          style: AppTextStyles.bodyMd
                              .copyWith(color: NeuColors.onSurfaceVariant),
                        ),
                        const SizedBox(height: 12),
                        NeuButton(
                          onTap: () => ref.invalidate(journalFeedProvider),
                          child: Text(
                            'Retry',
                            style: AppTextStyles.bodyMd
                                .copyWith(color: NeuColors.primary),
                          ),
                        ),
                      ],
                    ),
                  ),
                  data: (entries) => RefreshIndicator(
                    onRefresh: () async {
                      ref.read(journalFeedProvider.notifier).refresh();
                      ref.invalidate(journalStreakProvider);
                    },
                    child: CustomScrollView(
                      reverse: true,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              const SizedBox(height: 120),
                              ...entries.map(
                                (entry) => userIdAsync.when(
                                  loading: () => const SizedBox.shrink(),
                                  error: (_, _) => JournalEntryCard(
                                    entry: entry,
                                    currentUserId: 0,
                                  ),
                                  data: (userId) => JournalEntryCard(
                                    entry: entry,
                                    currentUserId: userId,
                                    onDelete: entry.authorId == userId
                                        ? () async {
                                            final confirmed =
                                                await showDialog<bool>(
                                              context: context,
                                              builder: (ctx) => AlertDialog(
                                                title:
                                                    const Text('Delete entry?'),
                                                content: const Text(
                                                    'This cannot be undone.'),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(ctx)
                                                            .pop(false),
                                                    child:
                                                        const Text('Cancel'),
                                                  ),
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(ctx)
                                                            .pop(true),
                                                    child: Text(
                                                      'Delete',
                                                      style: TextStyle(
                                                          color:
                                                              NeuColors.error),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            );
                                            if (confirmed == true) {
                                              try {
                                                final repo = ref.read(
                                                    journalRepositoryProvider);
                                                await repo
                                                    .deleteEntry(entry.id);
                                                ref.invalidate(
                                                    journalFeedProvider);
                                                ref.invalidate(
                                                    journalStreakProvider);
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                          'Entry deleted'),
                                                    ),
                                                  );
                                                }
                                              } catch (_) {
                                                if (context.mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                          'Failed to delete'),
                                                    ),
                                                  );
                                                }
                                              }
                                            }
                                          }
                                        : null,
                                  ),
                                ),
                              ),
                              if (entries.isEmpty)
                                SizedBox(
                                  height:
                                      MediaQuery.of(context).size.height * 0.35,
                                  child: Center(
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.book_outlined,
                                          size: 64,
                                          color: NeuColors.onSurfaceVariant
                                              .withValues(alpha: 0.4),
                                        ),
                                        const SizedBox(height: 16),
                                        Text(
                                          'No journal entries yet',
                                          style: AppTextStyles.headlineSm
                                              .copyWith(
                                            color: NeuColors.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Tap + to write your first entry',
                                          style: AppTextStyles.bodyMd.copyWith(
                                            color: NeuColors.onSurfaceVariant
                                                .withValues(alpha: 0.6),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ]),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          Positioned(
            bottom: 96,
            right: 20,
            child: NeuButton(
              onTap: () => context.push('/journal/new'),
              size: 56,
              color: NeuColors.primary,
              child: const Center(
                child: Icon(Icons.add, color: NeuColors.onPrimary),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    BuildContext context,
    WidgetRef ref,
    AsyncValue<dynamic> streakAsync,
  ) {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 12,
        left: 20,
        right: 20,
        bottom: 16,
      ),
      child: Row(
        children: [
          NeuCard(
            borderRadius: 9999,
            padding: const EdgeInsets.all(8),
            child: Container(
              width: 24,
              height: 24,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              child: const Icon(
                Icons.person,
                color: NeuColors.onSurfaceVariant,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'Twofold',
            style:
                AppTextStyles.display.copyWith(color: NeuColors.onSurface),
          ),
          const Spacer(),
          streakAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (streak) {
              if (streak.currentStreak == 0) return const SizedBox.shrink();
              return GestureDetector(
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    backgroundColor: Colors.transparent,
                    isScrollControlled: true,
                    builder: (_) => const StreakCalendarSheet(),
                  );
                },
                child: Container(
                  margin: const EdgeInsets.only(right: 8),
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
                        Text(
                          '${streak.currentStreak}',
                          style: AppTextStyles.labelCaps.copyWith(
                            color: NeuColors.onSurface,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          NeuButton(
            onTap: () {
              showModalBottomSheet(
                context: context,
                backgroundColor: Colors.transparent,
                isScrollControlled: true,
                builder: (_) => const FilterJournalSheet(),
              );
            },
            size: 40,
            child: const Center(
              child: Icon(
                Icons.tune,
                color: NeuColors.onSurfaceVariant,
                size: 20,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
