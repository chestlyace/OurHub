import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import '../data/spiritual_life_providers.dart';
import 'prayer_schedule_card.dart';

class PrayerTab extends ConsumerWidget {
  const PrayerTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final points = ref.watch(prayerPointsProvider);
    final schedules = ref.watch(prayerSchedulesProvider);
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
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Text('Could not load points'),
          ),
          const SizedBox(height: 28),
          Text('Prayer Schedules',
              style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 12),
          schedules.when(
            data: (list) => Column(
              children: list.map((s) => PrayerScheduleCard(schedule: s)).toList(),
            ),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Text('Could not load schedules'),
          ),
        ],
      ),
    );
  }

  Widget _pointCard(BuildContext context, WidgetRef ref, dynamic p) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Row(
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
            NeuToggle(
                value: p.done,
                onChanged: (_) =>
                    ref.read(prayerPointsProvider.notifier).toggle(p)),
          ],
        ),
      ),
    );
  }

  void _addPoint(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Intention'),
        content: TextField(
            controller: controller,
            decoration: const InputDecoration(hintText: 'What to pray for?')),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                ref.read(prayerPointsProvider.notifier).add(text);
              }
              Navigator.pop(ctx);
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }
}
