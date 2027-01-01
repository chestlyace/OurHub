import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/confirm.dart';
import '../../../shared/widgets/confirmation_row.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/reveal.dart';
import '../../../shared/widgets/try_save.dart';
import '../data/spiritual_life_providers.dart';
import '../domain/prayer_schedule.dart';
import 'add_prayer_schedule_sheet.dart';
import 'occurrence_row.dart';
import 'prayer_week.dart';
import 'sheets.dart';
import 'small_parts.dart';

/// Today's prayer and how this week goes. The other days are behind a button.
class PrayerScheduleCard extends ConsumerStatefulWidget {
  const PrayerScheduleCard({super.key, required this.schedule});
  final PrayerSchedule schedule;

  @override
  ConsumerState<PrayerScheduleCard> createState() => _PrayerScheduleCardState();
}

class _PrayerScheduleCardState extends ConsumerState<PrayerScheduleCard>
    with AutomaticKeepAliveClientMixin {
  bool _open = false;

  @override
  bool get wantKeepAlive => _open;

  PrayerSchedule get _schedule => widget.schedule;

  PrayerOccurrencesNotifier get _occurrences =>
      ref.read(prayerOccurrencesProvider(_schedule.id).notifier);

  void _toggle(PrayerOccurrence occurrence) =>
      trySave(context, () => _occurrences.toggle(occurrence));

  Future<void> _move(PrayerOccurrence occurrence, DateTime today) async {
    final from = occurrence.occurrenceDate;
    // A week later, this prayer time is no longer among those we ask for.
    final last = DateTime(from.year, from.month, from.day + 7);
    final day = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: last.isBefore(today) ? today : last,
      helpText: 'Move ${formatShortDate(from)} to',
    );
    if (day == null || !mounted) return;
    final [hour, minute, ...] =
        _schedule.time.split(':').map(int.parse).toList();
    await trySave(
        context,
        () => _occurrences.reschedule(occurrence,
            DateTime(day.year, day.month, day.day, hour, minute)));
  }

  Future<void> _delete() async {
    final confirmed = await confirmDelete(
      context,
      title: 'Delete ${_schedule.title}?',
      message: 'These prayer times and their ticks go for both of you.',
    );
    if (!confirmed || !mounted) return;
    await trySave(
        context,
        () =>
            ref.read(prayerSchedulesProvider.notifier).remove(_schedule.id));
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final loaded = ref.watch(prayerOccurrencesProvider(_schedule.id));
    final occurrences = loaded.valueOrNull ?? const <PrayerOccurrence>[];
    final today = dayOf(DateTime.now());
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
                    _schedule.title,
                    style: AppTextStyles.headlineSm
                        .copyWith(color: NeuColors.onSurface),
                  ),
                ),
                ItemMenuButton(
                  name: _schedule.title,
                  onEdit: () => showSheet(
                      context, AddPrayerScheduleSheet(initial: _schedule)),
                  onDelete: _delete,
                ),
              ],
            ),
            if (loaded.hasError && !loaded.hasValue)
              Align(
                alignment: Alignment.centerLeft,
                child: QuietButton(
                  'Couldn’t load these prayer times. Try again',
                  onTap: () => _occurrences.load(),
                ),
              )
            else
              ..._today(loaded.valueOrNull, today),
            const SizedBox(height: 12),
            PrayerWeek(week: weekOf(occurrences, today), today: today),
            const SizedBox(height: 4),
            ReminderRow(
              about: _schedule.title,
              value: _schedule.reminderEnabled,
              onChanged: (enabled) => trySave(
                  context,
                  () => ref
                      .read(prayerSchedulesProvider.notifier)
                      .setReminder(_schedule, enabled)),
            ),
            if (occurrences.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: MoreButton(
                  _open ? 'Show fewer days' : 'Show all days',
                  about: _schedule.title,
                  open: _open,
                  onTap: () {
                    setState(() => _open = !_open);
                    updateKeepAlive();
                  },
                ),
              ),
            Reveal(
              open: _open,
              child: Column(
                children: [
                  for (final occurrence in occurrences)
                    OccurrenceRow(
                      key: ValueKey(occurrence.occurrenceDate),
                      occurrence: occurrence,
                      today: today,
                      onToggle: () => _toggle(occurrence),
                      onMove: () => _move(occurrence, today),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _today(List<PrayerOccurrence>? occurrences, DateTime today) {
    final time = formatClock(_schedule.time);
    final large =
        AppTextStyles.headlineMd.copyWith(color: NeuColors.onSurface);
    if (occurrences == null) {
      // As high as what comes, so that nothing jumps.
      return [
        Text('', style: large),
        if (_schedule.weekdays.contains(today.weekday - 1))
          const SizedBox(height: 48),
      ];
    }
    final now = [
      for (final occurrence in occurrences)
        if (sameDay(occurrence.day, today)) occurrence
    ];
    if (now.isEmpty) {
      final coming = [
        for (final occurrence in occurrences)
          if (occurrence.day.isAfter(today)) occurrence.day
      ]..sort();
      final next = coming.firstOrNull;
      return [
        Text(
          next == null ? time : 'Next: ${formatComingDay(next)} $time',
          style: large,
        ),
      ];
    }
    return [
      Text('Today $time', style: large),
      for (final occurrence in now) ...[
        if (!sameDay(occurrence.occurrenceDate, today))
          Text(
            'Moved from ${formatShortDate(occurrence.occurrenceDate)}',
            style: AppTextStyles.bodyMd
                .copyWith(color: NeuColors.onSurfaceVariant),
          ),
        ConfirmationRow(
          key: ValueKey(occurrence.occurrenceDate),
          mineDone: occurrence.mineDone,
          partnerDone: occurrence.partnerDone,
          about: _schedule.title,
          onToggle: () => _toggle(occurrence),
        ),
      ],
    ];
  }
}
