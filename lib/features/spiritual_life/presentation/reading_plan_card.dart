import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_progress_bar.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/try_save.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/bible.dart';
import '../domain/reading_plan.dart';
import 'add_reading_plan_sheet.dart';
import 'chapter_notes_sheet.dart';
import 'chapter_row.dart';
import 'row_window.dart';
import 'sheets.dart';
import 'small_parts.dart';

/// Today's chapters. The others are behind a button, from today on.
class ReadingPlanCard extends ConsumerStatefulWidget {
  const ReadingPlanCard({super.key, required this.plan});
  final ReadingPlan plan;

  @override
  ConsumerState<ReadingPlanCard> createState() => ReadingPlanCardState();
}

class ReadingPlanCardState extends ConsumerState<ReadingPlanCard>
    with AutomaticKeepAliveClientMixin {
  bool _open = false;

  /// How often the user asked for the first chapter to catch up on, since the
  /// card was opened.
  int _catchUps = 0;

  /// Stays while the card closes.
  List<ReadingChapter> _chapters = const [];

  ReadingPlan get _plan => widget.plan;

  late final _provider = readingChaptersProvider(_plan.id);

  @override
  bool get wantKeepAlive => _open;

  void _setOpen(bool open) {
    setState(() => _open = open);
    updateKeepAlive();
  }

  void open() => _setOpen(true);

  void _openOrClose() {
    if (!_open) _catchUps = 0;
    _setOpen(!_open);
  }

  void _catchUp() {
    _catchUps++;
    _setOpen(true);
  }

  /// Keeps the chapters loaded until [save] is done, also when they are not
  /// shown or this card is gone, as after the phone was turned.
  Future<void> _change(
      ProviderContainer container,
      Future<void> Function(ReadingChaptersNotifier chapters) save) async {
    final kept = container.listen(_provider, (_, _) {});
    try {
      await save(container.read(_provider.notifier));
    } finally {
      kept.close();
    }
  }

  void _toggle(ReadingChapter chapter) => trySave(
      context,
      () => ref
          .read(readingPlansProvider.notifier)
          .toggleChapter(_plan.id, chapter));

  void _editNotes(ReadingChapter chapter, String name) {
    final container = ProviderScope.containerOf(context, listen: false);
    showSheet(
      context,
      ChapterNotesSheet(
        chapter: name,
        notes: chapter.notes,
        onSave: (notes) => _change(
            container, (chapters) => chapters.saveNotes(chapter, notes)),
      ),
    );
  }

  Future<void> _move(ReadingChapter chapter, String name) async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: DateTime(now.year + 1, now.month, now.day),
      helpText: 'Move $name to',
    );
    if (day == null || !mounted) return;
    final container = ProviderScope.containerOf(context, listen: false);
    await trySave(
        context,
        () => _change(
            container, (chapters) => chapters.reschedule(chapter, day)));
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete ${_plan.title}?',
      message: 'This plan, its ticks and its notes go for both of you.',
    );
    if (!confirmed || !mounted) return;
    await trySave(context,
        () => ref.read(readingPlansProvider.notifier).remove(_plan.id));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final plan = _plan;
    final today = dayOf(DateTime.now());
    final loaded = _open ? ref.watch(_provider) : null;
    _chapters = loaded?.valueOrNull ?? _chapters;
    final quiet =
        AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    plan.title,
                    style: AppTextStyles.headlineSm
                        .copyWith(color: NeuColors.onSurface),
                  ),
                ),
                ItemMenuButton(
                  name: plan.title,
                  onEdit: () =>
                      showSheet(context, AddReadingPlanSheet(initial: plan)),
                  onDelete: _delete,
                ),
              ],
            ),
            NeuProgressBar(progress: plan.progressPct.toDouble()),
            const SizedBox(height: 8),
            Text('${plan.doneChapters} of ${plan.totalChapters} chapters',
                style: quiet),
            ReminderRow(
              about: plan.title,
              value: plan.reminderEnabled,
              onChanged: (enabled) => trySave(
                  context,
                  () => ref
                      .read(readingPlansProvider.notifier)
                      .setReminder(plan, enabled)),
            ),
            const SizedBox(height: 8),
            if (plan.today.isEmpty)
              Text(_noneToday(today), style: quiet)
            else
              RowWindow(
                count: plan.today.length,
                shown: 6,
                itemBuilder: (i) => _row(plan.today[i], today),
              ),
            if (plan.behind > 0)
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    plan.behind == 1
                        ? 'You have 1 reading to catch up on.'
                        : 'You have ${plan.behind} readings to catch up on.',
                    style: quiet,
                  ),
                  QuietButton(
                    'Go to the first',
                    label: 'Go to the first reading to catch up on, '
                        '${plan.title}',
                    onTap: _catchUp,
                  ),
                ],
              ),
            if (loaded != null && loaded.hasError && !loaded.hasValue)
              Align(
                alignment: Alignment.centerLeft,
                child: QuietButton(
                  'Couldn’t load the chapters. Try again',
                  onTap: () => ref.read(_provider.notifier).load(),
                ),
              )
            else
              Align(
                alignment: Alignment.centerLeft,
                child: MoreButton(
                  _open ? 'Show fewer chapters' : 'Show all chapters',
                  about: plan.title,
                  open: _open,
                  onTap: _openOrClose,
                ),
              ),
            Reveal(
              open: loaded?.hasValue ?? false,
              child: _others(today),
            ),
          ],
        ),
      ),
    );
  }

  String _noneToday(DateTime today) {
    if (_plan.doneChapters == _plan.totalChapters) return 'Read together.';
    if (_plan.startDate.isAfter(today)) {
      return 'Starts ${formatShortDate(_plan.startDate)}.';
    }
    return 'Nothing to read today.';
  }

  /// All but today's, which are above.
  Widget _others(DateTime today) {
    final above = {for (final chapter in _plan.today) chapter.chapterNumber};
    final others = [
      for (final chapter in _chapters)
        if (!above.contains(chapter.chapterNumber)) chapter
    ];
    final next = others.indexWhere((c) => !c.dueDate.isBefore(today));
    final from = _catchUps > 0
        ? others.indexWhere((c) => !c.mineDone && isLate(c, today))
        : next == -1
            ? others.length - 6
            : next - 2;
    return RowWindow(
      key: ValueKey(_catchUps),
      count: others.length,
      from: max(0, from),
      shown: 8,
      comesIntoView: _catchUps > 0,
      itemBuilder: (i) => _row(others[i], today),
    );
  }

  Widget _row(ReadingChapter chapter, DateTime today) {
    final name = chapterName(_plan, chapter.chapterNumber);
    return ChapterRow(
      key: ValueKey(chapter.chapterNumber),
      chapter: chapter,
      name: name,
      today: today,
      onToggle: () => _toggle(chapter),
      onNotes: () => _editNotes(chapter, name),
      onMove: () => _move(chapter, name),
    );
  }
}
