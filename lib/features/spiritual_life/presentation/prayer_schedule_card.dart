import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';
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

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    final from = now.subtract(const Duration(days: 7));
    final to = now.add(const Duration(days: 21));
    try {
      _occurrences = await ref
          .read(prayerSchedulesProvider.notifier)
          .occurrences(widget.schedule.id, from, to);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final wdNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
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
            ]),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              children: widget.schedule.weekdays
                  .map((wd) => Chip(
                      label: Text(wdNames[wd]),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap))
                  .toList(),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(child: CircularProgressIndicator())
            else
              ..._occurrences.map((occ) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: OccurrenceRow(
                      occurrence: occ,
                      onConfirm: () async {
                        await ref.read(prayerSchedulesProvider.notifier).confirm(
                            widget.schedule.id,
                            occ.occurrenceDate.toIso8601String().split('T')[0]);
                        await _load();
                      },
                      onReschedule: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime.now().add(const Duration(days: 1)),
                          firstDate: DateTime.now(),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) {
                          await ref
                              .read(prayerSchedulesProvider.notifier)
                              .reschedule(
                                  widget.schedule.id,
                                  occ.occurrenceDate.toIso8601String().split('T')[0],
                                  picked);
                          await _load();
                        }
                      },
                    ),
                  )),
          ],
        ),
      ),
    );
  }
}
