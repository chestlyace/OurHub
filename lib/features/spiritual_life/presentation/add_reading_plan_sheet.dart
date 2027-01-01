import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/save_button.dart';
import '../data/spiritual_life_providers.dart';
import '../data/spiritual_life_repository.dart';
import '../domain/bible.dart';
import '../domain/reading_plan.dart';
import 'sheets.dart';
import 'small_parts.dart';

/// A new plan starts from a ready-made one or from nothing; either way
/// everything can still be changed.
class AddReadingPlanSheet extends ConsumerStatefulWidget {
  const AddReadingPlanSheet({super.key, this.initial});
  final ReadingPlan? initial;

  @override
  ConsumerState<AddReadingPlanSheet> createState() =>
      _AddReadingPlanSheetState();
}

class _AddReadingPlanSheetState extends ConsumerState<AddReadingPlanSheet> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _chapters =
      TextEditingController(text: widget.initial?.totalChapters.toString());
  late String _sourceType = widget.initial?.sourceType ?? 'bible';
  late int? _firstChapter = widget.initial?.firstChapter;
  late DateTime _start = widget.initial?.startDate ?? dayOf(DateTime.now());
  late DateTime? _end = widget.initial?.endDate;

  /// How long the chosen ready-made plan takes.
  int? _days;
  late bool _choosing = widget.initial == null;

  bool get _isBible => _sourceType == 'bible';

  @override
  void dispose() {
    _title.dispose();
    _chapters.dispose();
    super.dispose();
  }

  void _useTemplate(PlanTemplate template) => setState(() {
        _title.text = template.title;
        _chapters.text = '${template.totalChapters}';
        _sourceType = 'bible';
        _firstChapter = template.firstChapter;
        _days = template.days;
        _end = null;
        _choosing = false;
      });

  void _useBook(BibleBook book) => setState(() {
        _firstChapter = firstChapterOf(book);
        // The chapters of a plan that exists may have ticks and notes.
        if (widget.initial != null) return;
        final names = {'', for (final book in bibleBooks) book.name};
        if (names.contains(_title.text.trim())) _title.text = book.name;
        _chapters.text = '${book.chapters}';
        _days = null;
      });

  @override
  Widget build(BuildContext context) => _choosing ? _choices() : _form();

  Widget _choices() {
    Widget choice(String title, String details, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: NeuCard(
            onTap: onTap,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: SizedBox(
              width: double.infinity,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: AppTextStyles.headlineSm
                          .copyWith(color: NeuColors.onSurface)),
                  Text(details,
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        );
    return SheetBody(
      title: 'New reading plan',
      children: [
        choice('Your own', 'Any book, at your own pace',
            () => setState(() => _choosing = false)),
        for (final template in planTemplates)
          choice(
            template.title,
            '${template.totalChapters} chapters, ${template.days} days',
            () => _useTemplate(template),
          ),
      ],
    );
  }

  Widget _form() {
    final chapters = int.tryParse(_chapters.text) ?? 0;
    // Without a chosen end: a chapter a day, or a week until we know how many.
    final end = _end ??
        DateUtils.addDaysToDate(
            _start, (_days ?? (chapters > 0 ? chapters : 7)) - 1);
    final days = daysUntil(end, now: _start) + 1;
    final first = _isBible ? _firstChapter : null;
    final last = first == null ? null : first + chapters - 1;
    final tooFar = last != null && last > bibleChapters;
    final canSave =
        chapters > 0 && !tooFar && _title.text.trim().isNotEmpty;
    final style = AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface);
    return SheetBody(
      title: widget.initial == null ? 'New reading plan' : 'Edit reading plan',
      onBack: widget.initial == null
          ? () => setState(() => _choosing = true)
          : null,
      children: [
        Choice(
          options: const {'bible': 'The Bible', 'book': 'Another book'},
          value: _sourceType,
          onChanged: (type) => setState(() => _sourceType = type),
        ),
        if (_isBible) ...[
          const SizedBox(height: 12),
          DropdownButtonFormField<BibleBook>(
            key: ValueKey(_firstChapter),
            initialValue: first == null ? null : bookAt(first),
            isExpanded: true,
            menuMaxHeight: 400,
            dropdownColor: NeuColors.surfaceContainerHigh,
            decoration: sheetField('Starts with'),
            style: style,
            items: [
              for (final book in bibleBooks)
                DropdownMenuItem(value: book, child: Text(book.name)),
            ],
            onChanged: (book) => _useBook(book!),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _title,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          decoration: sheetField('Name of the plan'),
          style: style,
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _chapters,
          decoration: sheetField('Number of chapters'),
          style: style,
          keyboardType: TextInputType.number,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        PickerField(
          label: 'First day',
          value: formatDate(_start),
          onTap: () => _pickDate(_start, DateTime(2000), (day) {
            _start = day;
            if (_end?.isBefore(day) ?? false) _end = null;
          }),
        ),
        const SizedBox(height: 12),
        PickerField(
          label: 'Last day',
          value: formatDate(end),
          onTap: () => _pickDate(end, _start, (day) => _end = day),
        ),
        if (chapters > 0) ...[
          const SizedBox(height: 12),
          Text(
            tooFar
                ? 'That goes past the end of the Bible.'
                : [
                    if (last != null)
                      '${bibleChapter(first!)} to ${bibleChapter(last)}.',
                    _pace(chapters, days),
                  ].join(' '),
            style: AppTextStyles.bodyMd.copyWith(
                color: tooFar ? NeuColors.error : NeuColors.onSurfaceVariant),
          ),
        ],
        const SizedBox(height: 24),
        SaveButton(
          label: widget.initial == null ? 'Create' : 'Save',
          onSave: canSave
              ? () => ref.read(readingPlansProvider.notifier).save(
                    widget.initial?.id,
                    ReadingPlanDraft(
                      title: _title.text.trim(),
                      sourceType: _sourceType,
                      totalChapters: chapters,
                      startDate: _start,
                      endDate: end,
                      firstChapter: first,
                    ),
                  )
              : null,
        ),
      ],
    );
  }

  String _pace(int chapters, int days) {
    final perDay = chapters / days;
    if (perDay < 1) return '$chapters chapters in $days days.';
    return switch (perDay.round()) {
      1 => 'About a chapter a day.',
      final count => 'About $count chapters a day.',
    };
  }

  Future<void> _pickDate(
      DateTime date, DateTime first, ValueChanged<DateTime> onPicked) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: date,
      firstDate: first,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => onPicked(picked));
  }
}
