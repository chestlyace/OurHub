import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';
import 'package:ourhub/shared/widgets/neu_weekday_selector.dart';
import '../data/spiritual_life_providers.dart';

class AddPrayerScheduleSheet extends ConsumerStatefulWidget {
  const AddPrayerScheduleSheet({super.key});

  @override
  ConsumerState<AddPrayerScheduleSheet> createState() =>
      _AddPrayerScheduleSheetState();
}

class _AddPrayerScheduleSheetState
    extends ConsumerState<AddPrayerScheduleSheet> {
  final _titleCtl = TextEditingController();
  List<int> _weekdays = [];
  TimeOfDay _time = TimeOfDay.now();

  @override
  void dispose() {
    _titleCtl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, bottomPadding + 20),
      child: NeuCard(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('New Prayer Schedule',
                style: AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface)),
            const SizedBox(height: 20),
            TextField(
              controller: _titleCtl,
              decoration: InputDecoration(
                hintText: 'Schedule name',
                hintStyle: AppTextStyles.bodyMd.copyWith(
                  color: NeuColors.onSurfaceVariant.withValues(alpha: 0.5),
                ),
              ),
              style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
            ),
            const SizedBox(height: 20),
            Text('Repeat on',
                style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurfaceVariant)),
            const SizedBox(height: 12),
            NeuWeekdaySelector(
              selected: _weekdays,
              onChanged: (wd) => setState(() => _weekdays = wd),
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: () async {
                final picked = await showTimePicker(
                  context: context,
                  initialTime: _time,
                );
                if (picked != null) setState(() => _time = picked);
              },
              child: NeuWell(
                borderRadius: 12,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.access_time, size: 20, color: NeuColors.onSurfaceVariant),
                    const SizedBox(width: 10),
                    Text(
                      _time.format(context),
                      style: AppTextStyles.bodyMd.copyWith(color: NeuColors.onSurface),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: NeuButton(
                circle: false,
                onTap: () {
                  final timeStr =
                      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}';
                  ref.read(prayerSchedulesProvider.notifier).create(
                        title: _titleCtl.text.trim(),
                        weekdays: _weekdays,
                        time: timeStr,
                      );
                  Navigator.pop(context);
                },
                color: _weekdays.isEmpty || _titleCtl.text.trim().isEmpty
                    ? NeuColors.surfaceContainerHigh
                    : NeuColors.primary,
                child: Text(
                  'Create Schedule',
                  style: AppTextStyles.bodyMd.copyWith(
                    color: _weekdays.isEmpty || _titleCtl.text.trim().isEmpty
                        ? NeuColors.onSurfaceVariant
                        : NeuColors.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
