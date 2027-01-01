import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_weekday_selector.dart';
import '../../../shared/widgets/save_button.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_schedule.dart';
import 'sheets.dart';

class AddPrayerScheduleSheet extends ConsumerStatefulWidget {
  const AddPrayerScheduleSheet({super.key, this.initial});
  final PrayerSchedule? initial;

  @override
  ConsumerState<AddPrayerScheduleSheet> createState() =>
      _AddPrayerScheduleSheetState();
}

class _AddPrayerScheduleSheetState
    extends ConsumerState<AddPrayerScheduleSheet> {
  late final _title = TextEditingController(text: widget.initial?.title);
  late List<int> _weekdays = widget.initial?.weekdays ?? const [];

  /// As the server writes it, such as "21:00".
  late String _time = widget.initial?.time ?? _clock(TimeOfDay.now());

  static String _clock(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:'
      '${time.minute.toString().padLeft(2, '0')}';

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final [hour, minute, ...] = _time.split(':').map(int.parse).toList();
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: hour, minute: minute),
    );
    if (picked != null) setState(() => _time = _clock(picked));
  }

  @override
  Widget build(BuildContext context) {
    final isNew = widget.initial == null;
    final title = _title.text.trim();
    return SheetBody(
      title: isNew ? 'New prayer time' : 'Edit prayer time',
      children: [
        TextField(
          controller: _title,
          maxLength: 200,
          textCapitalization: TextCapitalization.sentences,
          onChanged: (_) => setState(() {}),
          decoration: sheetField('Name, such as Evening prayer'),
          style: AppTextStyles.bodyLg.copyWith(color: NeuColors.onSurface),
        ),
        const SizedBox(height: 20),
        Text(
          'On these days',
          style: AppTextStyles.bodyMd
              .copyWith(color: NeuColors.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        NeuWeekdaySelector(
          selected: _weekdays,
          onChanged: (weekdays) => setState(() => _weekdays = weekdays),
        ),
        const SizedBox(height: 16),
        PickerField(
            label: 'Time', value: formatClock(_time), onTap: _pickTime),
        const SizedBox(height: 24),
        SaveButton(
          label: isNew ? 'Create' : 'Save',
          onSave: title.isEmpty || _weekdays.isEmpty
              ? null
              : () => ref.read(prayerSchedulesProvider.notifier).save(
                    widget.initial?.id,
                    title: title,
                    weekdays: _weekdays,
                    time: _time,
                  ),
        ),
      ],
    );
  }
}
