import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/confirmation_row.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/shared/widgets/streak_badge.dart';
import 'package:ourhub/shared/widgets/streak_calendar_sheet.dart';
import '../data/spiritual_life_providers.dart';
import '../data/spiritual_life_repository.dart';
import '../domain/prayer_point.dart';
import 'add_prayer_point_sheet.dart';
import 'add_prayer_schedule_sheet.dart';
import 'prayer_schedule_card.dart';

class PrayerTab extends ConsumerWidget {
  const PrayerTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(prayerPointsProvider);
    final schedules = ref.watch(prayerSchedulesProvider);
    final streakAsync = ref.watch(prayerStreakProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Prayer Points',
              style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 12),
          points.when(
            data: (list) => Column(
              children: [
                if (list.isEmpty)
                  NeuWell(
                    borderRadius: 32,
                    padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.volunteer_activism_outlined,
                          size: 40,
                          color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No prayer points yet.\nAdd one to get started!',
                          textAlign: TextAlign.center,
                          style: AppTextStyles.bodyMd.copyWith(
                            color: NeuColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  ...list.map((p) => _pointCard(context, ref, p)),
                const SizedBox(height: 8),
                GestureDetector(
                  onTap: () => _addPoint(context, ref),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                      const SizedBox(width: 4),
                      Text('Add Intention', style: AppTextStyles.labelCaps),
                    ],
                  ),
                ),
              ],
            ),
            loading: () => const Center(child: CircularProgressIndicator(color: NeuColors.primary)),
            error: (e, _) => const Text('Could not load points'),
          ),
          const SizedBox(height: 28),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text('Prayer Schedules',
                      style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
                ),
              ),
              const SizedBox(width: 8),
              streakAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, _) => const SizedBox.shrink(),
                data: (streak) => GestureDetector(
                    onTap: () async {
                      final repo = ref.read(spiritualLifeRepositoryProvider);
                      final calendar = await repo.getPrayerStreakCalendar();
                      if (context.mounted) {
                        StreakCalendarSheet.show(
                          context,
                          calendar: calendar,
                        );
                      }
                    },
                    child: StreakBadge(count: streak.currentStreak),
                  ),
              ),
              const SizedBox(width: 12),
              GestureDetector(
                onTap: () => _addSchedule(context, ref),
                child: Row(children: [
                  const Icon(Icons.add, size: 14, color: NeuColors.onSurfaceVariant),
                  const SizedBox(width: 4),
                  Text('New Schedule', style: AppTextStyles.labelCaps),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          schedules.when(
            data: (list) {
              if (list.isEmpty) {
                return NeuWell(
                  borderRadius: 32,
                  padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
                  child: Column(
                    children: [
                      Icon(
                        Icons.volunteer_activism_outlined,
                        size: 40,
                        color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'No schedules yet.\nCreate one to build a prayer rhythm!',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.bodyMd.copyWith(
                          color: NeuColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                );
              }
              return Column(
                children: list.map((s) => PrayerScheduleCard(schedule: s)).toList(),
              );
            },
            loading: () => const Center(child: CircularProgressIndicator(color: NeuColors.primary)),
            error: (e, _) => const Text('Could not load schedules'),
          ),
        ],
      ),
    );
  }

  Widget _pointCard(BuildContext context, WidgetRef ref, PrayerPoint p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(p.title,
                          style: AppTextStyles.headlineSm
                              .copyWith(color: NeuColors.onSurface)),
                      if (p.note != null && p.note!.isNotEmpty)
                        Text(p.note!,
                            style: AppTextStyles.bodyMd
                                .copyWith(color: NeuColors.onSurfaceVariant)),
                      if (p.authorName != null)
                        Text('Added by ${p.authorName}',
                            style: AppTextStyles.bodyMd.copyWith(
                                color: NeuColors.onSurfaceVariant, fontSize: 13)),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.more_horiz,
                      color: NeuColors.onSurface, size: 22),
                  onPressed: () => _showPointMenu(context, ref, p),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ConfirmationRow(
              aDone: p.aDone,
              bDone: p.bDone,
              onToggleA: () =>
                  ref.read(prayerPointsProvider.notifier).toggleA(p),
              onToggleB: () =>
                  ref.read(prayerPointsProvider.notifier).toggleB(p),
            ),
          ],
        ),
      ),
    );
  }

  void _addPoint(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AddPrayerPointSheet(),
    );
  }

  void _editPoint(BuildContext context, PrayerPoint p) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddPrayerPointSheet(initial: p),
    );
  }

  void _showPointMenu(BuildContext context, WidgetRef ref, PrayerPoint p) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: NeuColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit_outlined,
                    color: NeuColors.onSurface),
                title: Text('Edit',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurface)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _editPoint(context, p);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                title: Text('Delete',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: Colors.redAccent)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDeletePoint(context, ref, p);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDeletePoint(BuildContext context, WidgetRef ref, PrayerPoint p) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: NeuColors.surfaceContainerHigh,
        title: Text('Delete intention?',
            style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
        content: Text(
          'This will remove this prayer point for both of you.',
          style: AppTextStyles.bodyMd
              .copyWith(color: NeuColors.onSurfaceVariant),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text('Cancel',
                style: TextStyle(color: NeuColors.onSurfaceVariant)),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext);
              ref.read(prayerPointsProvider.notifier).remove(p.id);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  void _addSchedule(BuildContext context, WidgetRef ref) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const AddPrayerScheduleSheet(),
    );
  }
}
