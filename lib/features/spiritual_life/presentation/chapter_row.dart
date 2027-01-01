import 'package:flutter/material.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/confirmation_row.dart';
import '../domain/reading_plan.dart';
import 'small_parts.dart';

/// Whether [chapter] still waits for one of you after its day.
bool isLate(ReadingChapter chapter, DateTime today) =>
    !(chapter.mineDone && chapter.partnerDone) &&
    chapter.effectiveDueDate.isBefore(today);

class ChapterRow extends StatelessWidget {
  const ChapterRow({
    super.key,
    required this.chapter,
    required this.name,
    required this.today,
    required this.onToggle,
    required this.onNotes,
    required this.onMove,
  });

  final ReadingChapter chapter;

  /// Such as "John 3".
  final String name;
  final DateTime today;
  final VoidCallback onToggle;
  final VoidCallback onNotes;
  final VoidCallback onMove;

  @override
  Widget build(BuildContext context) {
    final hasNotes = chapter.notes != null;
    final day = formatComingDay(chapter.effectiveDueDate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: AppTextStyles.headlineSm
                          .copyWith(color: NeuColors.onSurface),
                    ),
                    Text(
                      chapter.rescheduled ? '$day, moved' : day,
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ),
            if (isLate(chapter, today))
              QuietButton('Move', label: 'Move $name', onTap: onMove),
            IconButton(
              tooltip: '${hasNotes ? 'Notes' : 'Add notes'} for $name',
              icon: Icon(
                hasNotes ? Icons.sticky_note_2 : Icons.sticky_note_2_outlined,
                size: 20,
                color:
                    hasNotes ? NeuColors.tertiary : NeuColors.onSurfaceVariant,
              ),
              onPressed: onNotes,
            ),
          ],
        ),
        ConfirmationRow(
          mineDone: chapter.mineDone,
          partnerDone: chapter.partnerDone,
          about: name,
          onToggle: onToggle,
        ),
      ],
    );
  }
}
