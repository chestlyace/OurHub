import 'package:flutter/material.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/shared/widgets/save_button.dart';
import '../domain/reading_plan.dart';

class AddReadingPlanSheet extends StatefulWidget {
  const AddReadingPlanSheet({super.key, required this.onSubmit, this.initial});
  final ReadingPlan? initial;
  final Future<void> Function({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) onSubmit;

  @override
  State<AddReadingPlanSheet> createState() => _AddReadingPlanSheetState();
}

class _AddReadingPlanSheetState extends State<AddReadingPlanSheet> {
  late final _titleCtl = TextEditingController(text: widget.initial?.title);
  late final _chaptersCtl =
      TextEditingController(text: widget.initial?.totalChapters.toString());
  late String _sourceType = widget.initial?.sourceType ?? 'bible';
  late DateTime _startDate = widget.initial?.startDate ?? DateUtils.dateOnly(DateTime.now());
  late DateTime? _endDate = widget.initial?.endDate;

  bool get _isEditing => widget.initial != null;

  @override
  void dispose() {
    _titleCtl.dispose();
    _chaptersCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chapters = int.tryParse(_chaptersCtl.text) ?? 0;
    // Without a chosen end: a chapter a day, or a week until the count is known.
    final end = _endDate ??
        DateUtils.addDaysToDate(_startDate, chapters > 0 ? chapters - 1 : 6);
    // Rounded, because a day is 23 or 25 hours long when the clocks change.
    final days = (end.difference(_startDate).inHours / 24).round() + 1;
    final perDay = chapters > 0 ? (chapters / days).toStringAsFixed(1) : null;
    final canCreate = chapters > 0 && _titleCtl.text.trim().isNotEmpty;

    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding + 20),
      child: NeuCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_isEditing ? 'Edit Reading Plan' : 'New Reading Plan',
                style:
                    AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
            const SizedBox(height: 20),
            TextField(
              controller: _titleCtl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: 'Plan title (e.g., Gospel of John)',
                hintStyle: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              children: ['bible', 'book'].map((type) {
                final isActive = _sourceType == type;
                return Expanded(
                  child: GestureDetector(
                    onTap: () => setState(() => _sourceType = type),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: isActive
                            ? NeuColors.primaryContainer
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: isActive
                                ? NeuColors.primary
                                : NeuColors.outlineVariant),
                      ),
                      child: Center(
                        child: Text(
                          type[0].toUpperCase() + type.substring(1),
                          style: AppTextStyles.bodyMd.copyWith(
                            color: isActive
                                ? NeuColors.onPrimary
                                : NeuColors.onSurfaceVariant,
                            fontWeight:
                                isActive ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _chaptersCtl,
              decoration: InputDecoration(
                hintText: 'Total chapters',
                hintStyle: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
              keyboardType: TextInputType.number,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _dateButton('Start', _startDate, (d) {
                    setState(() {
                      _startDate = d;
                      if (_endDate?.isBefore(d) ?? false) _endDate = null;
                    });
                  }),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _dateButton(
                      'End', end, (d) => setState(() => _endDate = d),
                      first: _startDate),
                ),
              ],
            ),
            if (perDay != null) ...[
              const SizedBox(height: 12),
              Text(
                '$chapters chapters over $days days ($perDay/day)',
                style:
                    AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant),
              ),
            ],
            const SizedBox(height: 24),
            SaveButton(
              label: _isEditing ? 'Save Changes' : 'Create',
              onSave: canCreate
                  ? () => widget.onSubmit(
                        title: _titleCtl.text.trim(),
                        sourceType: _sourceType,
                        totalChapters: chapters,
                        startDate: _startDate,
                        endDate: end,
                      )
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _dateButton(String label, DateTime date, ValueChanged<DateTime> onPicked,
      {DateTime? first}) {
    return GestureDetector(
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: first ?? DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (picked != null) onPicked(picked);
      },
      child: NeuWell(
        borderRadius: 12,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style:
                    AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant)),
            const SizedBox(height: 4),
            Text(
              '${date.month}/${date.day}/${date.year}',
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
          ],
        ),
      ),
    );
  }
}
