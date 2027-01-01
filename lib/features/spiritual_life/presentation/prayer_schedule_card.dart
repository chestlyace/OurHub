import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/confirm_delete.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/neu_weekday_selector.dart';
import 'package:ourhub/shared/widgets/try_save.dart';
import '../../../core/services/push_reminders.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_schedule.dart';
import 'occurrence_row.dart';

class PrayerScheduleCard extends ConsumerStatefulWidget {
  const PrayerScheduleCard({super.key, required this.schedule});
  final PrayerSchedule schedule;

  @override
  ConsumerState<PrayerScheduleCard> createState() => _PrayerScheduleCardState();
}

class _PrayerScheduleCardState extends ConsumerState<PrayerScheduleCard> {
  List<PrayerOccurrence> _occurrences = [];
  bool _loading = false;
  bool _failed = false;

  PrayerSchedulesNotifier get _notifier =>
      ref.read(prayerSchedulesProvider.notifier);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 7));
    final to = now.add(const Duration(days: 21));
    try {
      _occurrences =
          await _notifier.occurrences(widget.schedule.id, from, to);
    } catch (_) {
      _failed = true;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _change(Future<PrayerOccurrence> Function() save) =>
      trySave(context, () async {
        final updated = await save();
        if (!mounted) return;
        setState(() => _occurrences = [
              for (final o in _occurrences)
                o.occurrenceDate == updated.occurrenceDate ? updated : o
            ]);
      });

  Future<void> _reschedule(PrayerOccurrence occurrence) async {
    final now = DateTime.now();
    final day = await showDatePicker(
      context: context,
      initialDate: now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (day == null || !mounted) return;
    final [hour, minute, ...] =
        widget.schedule.time.split(':').map(int.parse).toList();
    await _change(() => _notifier.reschedule(
        widget.schedule.id,
        occurrence.occurrenceDate,
        DateTime(day.year, day.month, day.day, hour, minute)));
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete schedule?',
      message:
          'This will remove this prayer schedule and its ticks for both of you.',
    );
    if (!confirmed || !mounted) return;
    await trySave(context, () => _notifier.remove(widget.schedule.id));
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: NeuCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(
                  child: Text(widget.schedule.title,
                      style: AppTextStyles.headlineSm
                          .copyWith(color: NeuColors.onSurface))),
              Text(widget.schedule.time,
                  style: AppTextStyles.bodyMd
                      .copyWith(color: NeuColors.onSurfaceVariant)),
              if (ref.watch(remindersAvailableProvider)) ...[
                const SizedBox(width: 8),
                NeuToggle(
                  value: widget.schedule.reminderEnabled,
                  onChanged: (val) => trySave(context,
                      () => _notifier.setReminder(widget.schedule, val)),
                ),
              ],
              IconButton(
                tooltip: 'Delete schedule',
                icon: const Icon(Icons.delete_outline,
                    color: NeuColors.onSurfaceVariant, size: 20),
                onPressed: _delete,
              ),
            ]),
            const SizedBox(height: 8),
            NeuWeekdaySelector(
              selected: widget.schedule.weekdays,
              onChanged: (_) {},
            ),
            const SizedBox(height: 12),
            if (_loading)
              Center(child: CircularProgressIndicator(color: NeuColors.primary))
            else if (_failed)
              TextButton(
                onPressed: _load,
                child: const Text('Could not load the prayer times. Try again'),
              )
            else
              ..._occurrences.map((occ) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OccurrenceRow(
                      occurrence: occ,
                      onToggle: () => _change(
                          () => _notifier.toggle(widget.schedule.id, occ)),
                      onReschedule: () => _reschedule(occ),
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}
