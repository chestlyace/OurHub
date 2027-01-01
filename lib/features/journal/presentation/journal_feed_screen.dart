import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:ourhub/core/providers/auth_provider.dart';
import 'package:ourhub/features/journal/data/journal_providers.dart';
import 'package:ourhub/features/journal/data/journal_repository.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';
import 'package:ourhub/features/journal/presentation/filter_journal_sheet.dart';
import 'package:ourhub/features/journal/presentation/widgets/journal_entry_card.dart';

import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/confirm_delete.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/streak_calendar_sheet.dart';
import 'package:ourhub/shared/widgets/try_save.dart';

class JournalFeedScreen extends ConsumerWidget {
  const JournalFeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(journalFeedProvider);
    final streakAsync = ref.watch(journalStreakProvider);
    final userId = ref.watch(authStateProvider.select((auth) => auth.userId));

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
                      ref.invalidate(journalStreakProvider);
                      await trySave(context,
                          ref.read(journalFeedProvider.notifier).refresh);
                    },
                    child: CustomScrollView(
                      reverse: true,
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          sliver: SliverList.builder(
                            itemCount:
                                1 + (entries.isEmpty ? 1 : entries.length),
                            itemBuilder: (context, index) {
                              if (index == 0) {
                                return const SizedBox(height: 120);
                              }
                              if (entries.isEmpty) return _buildEmpty(context);
                              // Building the oldest entry means it is almost
                              // in view.
                              if (index == entries.length) {
                                ref
                                    .read(journalFeedProvider.notifier)
                                    .loadMore();
                              }
                              final entry = entries[index - 1];
                              return JournalEntryCard(
                                key: ValueKey(entry.id),
                                entry: entry,
                                currentUserId: userId ?? 0,
                                onDelete: entry.authorId == userId
                                    ? () => _delete(context, ref, entry)
                                    : null,
                              );
                            },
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

  Future<void> _delete(
      BuildContext context, WidgetRef ref, JournalEntry entry) async {
    final messenger = ScaffoldMessenger.of(context);
    final feed = ref.read(journalFeedProvider.notifier);
    final confirmed = await confirmDelete(
      context,
      title: 'Delete entry?',
      message: 'This cannot be undone.',
    );
    if (!confirmed || !context.mounted) return;
    final repo = ref.read(journalRepositoryProvider);
    if (!await trySave(context, () => repo.deleteEntry(entry.id))) return;
    feed.removeEntry(entry.id);
    messenger.showSnackBar(const SnackBar(content: Text('Entry deleted')));
  }

  Widget _buildEmpty(BuildContext context) {
    return SizedBox(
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
                Icons.auto_stories,
                color: NeuColors.onSurfaceVariant,
                size: 20,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            'OurJournal',
            style:
                AppTextStyles.display.copyWith(color: NeuColors.onSurface),
          ),
          const Spacer(),
          streakAsync.when(
            loading: () => const SizedBox.shrink(),
            error: (_, _) => const SizedBox.shrink(),
            data: (streak) => GestureDetector(
                onTap: () => StreakCalendarSheet.show(
                  context,
                  load: ref.read(journalRepositoryProvider).getStreakCalendar,
                ),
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
              ),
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
