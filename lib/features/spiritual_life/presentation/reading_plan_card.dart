import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_progress_bar.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import '../../../core/services/push_reminders.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/reading_plan.dart';
import 'add_reading_plan_sheet.dart';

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

  Future<void> _editPlan() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddReadingPlanSheet(
        initial: widget.plan,
        onSubmit: ({required title, required sourceType, required totalChapters,
            required startDate, required endDate}) {
          ref.read(readingPlansProvider.notifier).update(
                widget.plan.id,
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

  void _showPlanMenu() {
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
                title: Text('Edit plan',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.onSurface)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _editPlan();
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline,
                    color: Colors.redAccent),
                title: Text('Delete plan',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: Colors.redAccent)),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _confirmDeletePlan();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDeletePlan() {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: NeuColors.surfaceContainerHigh,
        title: Text('Delete plan?',
            style: AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface)),
        content: Text(
          'This will remove the reading plan and its chapters for both of you.',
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
              ref.read(readingPlansProvider.notifier).remove(widget.plan.id);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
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
                IconButton(
                  icon: const Icon(Icons.more_horiz,
                      color: NeuColors.onSurface, size: 22),
                  onPressed: _showPlanMenu,
                ),
                if (ref.watch(remindersAvailableProvider)) ...[
                  const SizedBox(width: 4),
                  NeuToggle(
                    value: plan.reminderEnabled,
                    onChanged: (val) => ref
                        .read(readingPlansProvider.notifier)
                        .setReminder(plan, val),
                  ),
                ],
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

  Future<void> _editChapterNotes(ReadingChapter c) async {
    final result = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: NeuColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ChapterNotesSheet(
        chapter: c,
        startEditing: (c.notes ?? '').isEmpty,
      ),
    );
    if (result == null || !mounted) return;
    await ref.read(readingPlansProvider.notifier).saveChapterNotes(
        widget.plan.id, c.chapterNumber,
        result.trim().isEmpty ? null : result.trim());
    await _loadChapters();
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
          const SizedBox(width: 4),
          IconButton(
            icon: Icon(
              c.notes == null || c.notes!.isEmpty
                  ? Icons.sticky_note_2_outlined
                  : Icons.sticky_note_2,
              size: 18,
              color: (c.notes == null || c.notes!.isEmpty)
                  ? NeuColors.onSurfaceVariant
                  : NeuColors.tertiary,
            ),
            onPressed: () => _editChapterNotes(c),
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

class _ChapterNotesSheet extends StatefulWidget {
  const _ChapterNotesSheet({required this.chapter, this.startEditing = false});
  final ReadingChapter chapter;
  final bool startEditing;

  @override
  State<_ChapterNotesSheet> createState() => _ChapterNotesSheetState();
}

class _ChapterNotesSheetState extends State<_ChapterNotesSheet> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.chapter.notes ?? '');
  late bool _editing = widget.startEditing;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _editing ? _buildEdit(context) : _buildRead(context);
  }

  Widget _buildRead(BuildContext context) {
    final c = widget.chapter;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Notes for Chapter ${c.chapterNumber}',
              style:
                  AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 4),
          Text('Shared between you and your partner.',
              style: AppTextStyles.labelCaps
                  .copyWith(color: NeuColors.onSurfaceVariant)),
          const SizedBox(height: 16),
          NeuWell(
            borderRadius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: SelectableText(
              c.notes ?? '',
              style: AppTextStyles.bodyLg
                  .copyWith(color: NeuColors.onSurface, height: 1.6),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: NeuButton(
                  expanded: true,
                  circle: false,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  color: NeuColors.surfaceContainerHigh,
                  onTap: () => Navigator.pop(context, null),
                  child: Text('Close',
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurfaceVariant)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: NeuButton(
                  expanded: true,
                  circle: false,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  color: NeuColors.primary,
                  onTap: () => setState(() => _editing = true),
                  child: Text('Edit',
                      style: AppTextStyles.bodyMd.copyWith(
                          color: NeuColors.onPrimary,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEdit(BuildContext context) {
    final c = widget.chapter;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 20, 20, bottomInset + 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Notes for Chapter ${c.chapterNumber}',
              style:
                  AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
          const SizedBox(height: 4),
          Text('Shared between you and your partner.',
              style: AppTextStyles.labelCaps
                  .copyWith(color: NeuColors.onSurfaceVariant)),
          const SizedBox(height: 16),
          NeuWell(
            borderRadius: 12,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: TextField(
              controller: _controller,
              minLines: 2,
              maxLines: 5,
              maxLength: 2000,
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
              decoration: const InputDecoration(
                hintText: 'What did you read together today?',
                border: InputBorder.none,
                counterText: '',
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: NeuButton(
                  expanded: true,
                  circle: false,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  color: NeuColors.surfaceContainerHigh,
                  onTap: () => Navigator.pop(context, null),
                  child: Text('Cancel',
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurfaceVariant)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: NeuButton(
                  expanded: true,
                  circle: false,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  color: NeuColors.primary,
                  onTap: () => Navigator.pop(context, _controller.text),
                  child: Text('Save',
                      style: AppTextStyles.bodyMd.copyWith(
                          color: NeuColors.onPrimary,
                          fontWeight: FontWeight.w600)),
                ),
              ),
            ],
          ),
          if ((c.notes ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => Navigator.pop(context, ''),
                child: Text('Clear notes',
                    style: AppTextStyles.bodyMd
                        .copyWith(color: NeuColors.error)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
