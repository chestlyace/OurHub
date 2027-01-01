import 'package:flutter/material.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/save_button.dart';
import 'sheets.dart';

class ChapterNotesSheet extends StatefulWidget {
  const ChapterNotesSheet({
    super.key,
    required this.chapter,
    required this.notes,
    required this.onSave,
  });

  /// Such as "John 3".
  final String chapter;
  final String? notes;

  /// Gets null when there is nothing left.
  final Future<void> Function(String? notes) onSave;

  @override
  State<ChapterNotesSheet> createState() => _ChapterNotesSheetState();
}

class _ChapterNotesSheetState extends State<ChapterNotesSheet> {
  late final _notes = TextEditingController(text: widget.notes);

  @override
  void dispose() {
    _notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SheetBody(
        title: 'Notes for ${widget.chapter}',
        children: [
          TextField(
            controller: _notes,
            autofocus: widget.notes == null,
            minLines: 3,
            maxLines: 10,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: sheetField('What you both want to remember'),
            style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
          ),
          const SizedBox(height: 24),
          SaveButton(
            label: 'Save',
            onSave: () {
              final notes = _notes.text.trim();
              return widget.onSave(notes.isEmpty ? null : notes);
            },
          ),
        ],
      );
}
