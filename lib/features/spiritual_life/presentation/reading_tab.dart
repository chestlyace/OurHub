import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import '../data/spiritual_life_providers.dart';
import 'reading_plan_card.dart';

class ReadingTab extends ConsumerWidget {
  const ReadingTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plans = ref.watch(readingPlansProvider);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 120),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Reading Plans',
                  style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
              const Spacer(),
              GestureDetector(
                onTap: () => _addPlan(context, ref),
                child: Row(children: [
                  const Icon(Icons.add, size: 14),
                  const SizedBox(width: 4),
                  Text('New Plan', style: AppTextStyles.labelCaps),
                ]),
              ),
            ],
          ),
          const SizedBox(height: 12),
          plans.when(
            data: (list) =>
                Column(children: list.map((p) => ReadingPlanCard(plan: p)).toList()),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => const Text('Could not load plans'),
          ),
        ],
      ),
    );
  }

  void _addPlan(BuildContext context, WidgetRef ref) {
    final titleCtl = TextEditingController();
    final chaptersCtl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Reading Plan'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: titleCtl, decoration: const InputDecoration(labelText: 'Title')),
          TextField(
              controller: chaptersCtl,
              decoration: const InputDecoration(labelText: 'Chapters'),
              keyboardType: TextInputType.number),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(
            onPressed: () {
              final ch = int.tryParse(chaptersCtl.text.trim()) ?? 0;
              if (titleCtl.text.trim().isNotEmpty && ch > 0) {
                final now = DateTime.now();
                ref.read(readingPlansProvider.notifier).create(
                      title: titleCtl.text.trim(),
                      sourceType: 'bible',
                      totalChapters: ch,
                      startDate: now,
                      endDate: now.add(Duration(days: ch - 1)),
                    );
              }
              Navigator.pop(ctx);
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }
}
