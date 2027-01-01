import 'dart:math';

import 'package:flutter/material.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/tick.dart';
import '../domain/prayer_schedule.dart';

/// How a day went, or what it still has.
enum DayMark {
  both('both prayed'),
  one('one of you prayed'),
  missed('missed'),
  coming('coming up'),
  none('no prayer');

  const DayMark(this.words);

  final String words;
}

extension PrayerDay on PrayerOccurrence {
  bool get bothDone => mineDone && partnerDone;

  bool isPast(DateTime today) => day.isBefore(today);

  DayMark mark(DateTime today) => bothDone
      ? DayMark.both
      : mineDone || partnerDone
          ? DayMark.one
          : isPast(today)
              ? DayMark.missed
              : DayMark.coming;

  String words(DateTime today, {required String partner}) {
    final only = isPast(today);
    if (bothDone) return 'Both prayed';
    if (mineDone) return only ? 'Only you prayed' : 'You prayed';
    if (partnerDone) return only ? 'Only $partner prayed' : '$partner prayed';
    if (rescheduled) return 'Moved to ${formatShortDate(day)}';
    if (only) return 'Missed';
    return sameDay(day, today) ? 'Today' : 'Coming up';
  }
}

/// The marks of the week that [today] is in, from its first day on.
List<(DateTime, DayMark)> weekOf(
    List<PrayerOccurrence> occurrences, DateTime today) {
  final first = weekStart(today);
  return [
    for (var i = 0; i < 7; i++)
      if (DateTime(first.year, first.month, first.day + i) case final day)
        (
          day,
          occurrences
                  .where((o) => sameDay(o.day, day))
                  .map((o) => o.mark(today))
                  .firstOrNull ??
              DayMark.none,
        )
  ];
}

/// A week as seven small marks.
class PrayerWeek extends StatelessWidget {
  const PrayerWeek({super.key, required this.week, required this.today});

  final List<(DateTime, DayMark)> week;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Row(
        children: [
          for (final (day, mark) in week)
            Expanded(
              child: Semantics(
                label: '${weekdayNames[day.weekday - 1]}: ${mark.words}',
                excludeSemantics: true,
                child: Column(
                  children: [
                    Text(
                      weekdayNames[day.weekday - 1][0],
                      style: AppTextStyles.labelCaps.copyWith(
                        color: sameDay(day, today)
                            ? NeuColors.primary
                            : NeuColors.onSurfaceVariant,
                        fontWeight: sameDay(day, today)
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    const SizedBox(height: 6),
                    mark == DayMark.both
                        ? const Tick(done: true, size: 20)
                        : CustomPaint(
                            size: const Size.square(20),
                            painter: _MarkPainter(mark),
                          ),
                  ],
                ),
              ),
            ),
        ],
      );
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.mark);

  final DayMark mark;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final circle = Rect.fromCircle(center: center, radius: size.width / 2 - 1);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..color = NeuColors.onSurfaceVariant;
    switch (mark) {
      case DayMark.one:
        line.color = NeuColors.primary;
        canvas
          ..drawOval(circle, line)
          ..drawArc(circle, pi / 2, pi, true, Paint()..color = line.color);
      case DayMark.missed:
        line.color = NeuColors.outline;
        canvas
          ..drawOval(circle, line)
          ..drawLine(center - const Offset(3, 0), center + const Offset(3, 0),
              line);
      case DayMark.both || DayMark.coming:
        canvas.drawOval(circle, line);
      case DayMark.none:
        canvas.drawCircle(center, 2, Paint()..color = NeuColors.outline);
    }
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.mark != mark;
}
