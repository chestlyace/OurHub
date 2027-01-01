import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/save_button.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_point.dart';
import 'sheets.dart';

class AddPrayerPointSheet extends ConsumerStatefulWidget {
  const AddPrayerPointSheet({super.key, this.initial});
  final PrayerPoint? initial;

  @override
  ConsumerState<AddPrayerPointSheet> createState() =>
      _AddPrayerPointSheetState();
}

class _AddPrayerPointSheetState extends ConsumerState<AddPrayerPointSheet> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late final _note = TextEditingController(text: widget.initial?.note);

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _save() {
    final notifier = ref.read(prayerPointsProvider.notifier);
    final title = _title.text.trim();
    final note = _note.text.trim();
    return switch (widget.initial) {
      null => notifier.add(title, note: note),
      final point => notifier.update(point.id, title: title, note: note),
    };
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.initial == null;
    final style = AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface);
    return SheetBody(
      title: isNew ? 'New prayer point' : 'Edit prayer point',
      children: [
        TextField(
          controller: _title,
          autofocus: isNew,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: sheetField('What to pray for'),
          style: style,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: sheetField('Notes (optional)'),
          style: style,
        ),
        const SizedBox(height: 24),
        SaveButton(
          label: isNew ? 'Add' : 'Save',
          onSave: _title.text.trim().isEmpty ? null : _save,
        ),
      ],
    );
  }
}
