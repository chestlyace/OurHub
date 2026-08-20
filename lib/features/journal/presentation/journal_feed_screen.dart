import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/features/journal/data/journal_providers.dart';
import 'package:ourhub/features/journal/data/journal_repository.dart';
import 'package:ourhub/features/journal/presentation/filter_journal_sheet.dart';
import 'package:ourhub/features/journal/presentation/widgets/journal_entry_card.dart';
import 'package:ourhub/features/journal/presentation/widgets/streak_banner.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';

class JournalFeedScreen extends ConsumerWidget {
  const JournalFeedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final feedAsync = ref.watch(journalFeedProvider);
    final streakAsync = ref.watch(journalStreakProvider);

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
                    child: CircularProgressIndicator(
                      color: NeuColors.primary,
                    ),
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
                      slivers: [
                        SliverPadding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          sliver: SliverList(
                            delegate: SliverChildListDelegate([
                              streakAsync.when(
                                loading: () => const SizedBox.shrink(),
                                error: (_, _) => const SizedBox.shrink(),
                                data: (streak) => StreakBanner(streak: streak),
                              ),
                              if (entries.isEmpty)
                                Padding(
                                  padding: EdgeInsets.only(
                                    top: MediaQuery.of(context).size.height * 0.15,
                                  ),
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
                              ...entries.map(
                                (entry) => JournalEntryCard(
                                  entry: entry,
                                  onDelete: () async {
                                    final confirmed = await showDialog<bool>(
                                      context: context,
                                      builder: (ctx) => AlertDialog(
                                        title: const Text('Delete entry?'),
                                        content: const Text(
                                          'This cannot be undone.',
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(false),
                                            child: const Text('Cancel'),
                                          ),
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(true),
                                            child: Text(
                                              'Delete',
                                              style: TextStyle(
                                                color: NeuColors.error,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                    if (confirmed == true) {
                                      try {
                                        final repo = ref.read(
                                          journalRepositoryProvider,
                                        );
                                        await repo.deleteEntry(entry.id);
                                        ref.invalidate(journalFeedProvider);
                                        ref.invalidate(journalStreakProvider);
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text('Entry deleted'),
                                            ),
                                          );
                                        }
                                      } catch (_) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context)
                                              .showSnackBar(
                                            const SnackBar(
                                              content: Text(
                                                'Failed to delete entry',
                                              ),
                                            ),
                                          );
                                        }
                                      }
                                    }
                                  },
                                ),
                              ),
                              const SliverToBoxAdapter(
                                child: SizedBox(height: 120),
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
              onTap: () {
                Navigator.of(context).pushNamed('/journal/new');
              },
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
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
              ),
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
            style: AppTextStyles.display.copyWith(
              color: NeuColors.onSurface,
            ),
          ),
          const Spacer(),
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
