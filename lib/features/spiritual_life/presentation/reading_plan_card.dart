import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_progress_bar.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/reading_plan.dart';

class ReadingPlanCard extends ConsumerStatefulWidget {
  const ReadingPlanCard({super.key, required this.plan});
  final ReadingPlan plan;

  @override
  ConsumerState<ReadingPlanCard> createState() => _ReadingPlanCardState();
}

class _ReadingPlanCardState extends ConsumerState<ReadingPlanCard> {
  bool _expanded = false;
  List<ReadingChapter> _chapters = [];
  bool _loading = false;

  Future<void> _loadChapters() async {
    setState(() => _loading = true);
    try {
      final result = await ref.read(readingPlansProvider.notifier).getPlan(widget.plan.id);
      _chapters = result.chapters;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = widget.plan;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onTap: () {
                setState(() => _expanded = !_expanded);
                if (_expanded && _chapters.isEmpty) _loadChapters();
              },
              child: Row(children: [
                Expanded(
                    child: Text(plan.title,
                        style: AppTextStyles.headlineSm
                            .copyWith(color: NeuColors.onSurface))),
                Text('${plan.doneChapters}/${plan.totalChapters}',
                    style: AppTextStyles.labelCaps
                        .copyWith(color: NeuColors.onSurfaceVariant)),
                const SizedBox(width: 8),
                NeuToggle(
                  value: plan.reminderEnabled,
                  onChanged: (val) => ref
                      .read(readingPlansProvider.notifier)
                      .setReminder(plan, val),
                ),
              ]),
            ),
            const SizedBox(height: 8),
            NeuProgressBar(progress: plan.progressPct.toDouble()),
            if (_expanded) ...[
              const SizedBox(height: 12),
              if (_loading)
                const Center(child: CircularProgressIndicator(color: NeuColors.primary))
              else
                ..._chapters.map((c) => _chapterRow(c)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _chapterRow(ReadingChapter c) {
    final statusColor = c.status == ChapterStatus.done
        ? NeuColors.primary
        : c.status == ChapterStatus.missed
            ? NeuColors.error
            : c.status == ChapterStatus.rescheduled
                ? NeuColors.tertiary
                : NeuColors.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: NeuWell(
        borderRadius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          Icon(c.aDone ? Icons.check_circle : Icons.circle_outlined,
              color: c.aDone ? NeuColors.primary : NeuColors.onSurfaceVariant,
              size: 18),
          const SizedBox(width: 4),
          Icon(c.bDone ? Icons.check_circle : Icons.circle_outlined,
              color: c.bDone ? NeuColors.primary : NeuColors.onSurfaceVariant,
              size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                    'Chapter ${c.chapterNumber}',
                    style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface)),
                Text(
                    'Due ${c.effectiveDueDate.toLocal().toString().split(' ')[0]}',
                    style: AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(color: statusColor.withValues(alpha: 0.4))),
            child: Text(c.status.name,
                style: AppTextStyles.labelCaps.copyWith(color: statusColor)),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.check, size: 18),
            onPressed: () async {
              await ref
                  .read(readingPlansProvider.notifier)
                  .confirmChapter(widget.plan.id, c.chapterNumber);
              await _loadChapters();
            },
          ),
          if (c.status == ChapterStatus.missed)
            IconButton(
              icon: const Icon(Icons.schedule, size: 18),
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now().add(const Duration(days: 1)),
                  firstDate: DateTime.now(),
                  lastDate: DateTime.now().add(const Duration(days: 365)),
                );
                if (picked != null) {
                  await ref
                      .read(readingPlansProvider.notifier)
                      .rescheduleChapter(widget.plan.id, c.chapterNumber, picked);
                  await _loadChapters();
                }
              },
            ),
        ]),
      ),
    );
  }
}
