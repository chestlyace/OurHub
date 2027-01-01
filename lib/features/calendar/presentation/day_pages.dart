import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/dates.dart';
import '../../../shared/theme/app_theme.dart';
import '../../../shared/theme/motion.dart';
import '../../../shared/widgets/pressable.dart';
import '../data/calendar_providers.dart';
import '../domain/calendar_event.dart';
import 'event_card.dart';

/// What one page of days shows. Pages are counted from January 2000.
enum CalendarView {
  month('Month'),
  week('Week');

  const CalendarView(this.label);

  final String label;

  int pageOf(DateTime day) => switch (this) {
        month => (day.year - 2000) * 12 + day.month - 1,
        week =>
          daysUntil(weekStart(day), now: weekStart(DateTime(2000))) ~/ 7,
      };

  DateTime firstDay(int page) => switch (this) {
        month => DateTime(2000, 1 + page),
        week => weekStart(DateTime(2000, 1, 1 + page * 7)),
      };

  /// The day after the last one.
  DateTime endOf(int page) => firstDay(page + 1);

  int rows(int page) => switch (this) {
        month => (daysUntil(endOf(page), now: weekStart(firstDay(page))) / 7)
            .ceil(),
        week => 1,
      };

  /// "January 2027", or "28 Dec – 3 Jan".
  String title(int page) {
    final first = firstDay(page);
    if (this == month) return formatMonth(first);
    final end = endOf(page);
    final last = DateTime(end.year, end.month, end.day - 1);
    String withoutWeekday(String date) => date.substring(date.indexOf(' ') + 1);
    return '${withoutWeekday(formatShortDate(first, now: first))} – '
        '${withoutWeekday(formatShortDate(last))}';
  }
}

/// "Friday 8 January" or "Friday, January 8".
String formatFullDay(DateTime day) {
  final weekday = weekdayNames[day.weekday - 1];
  final month = monthNames[day.month - 1];
  return formatShortDate(day, now: day)
      .replaceFirst(weekday.substring(0, 3), weekday)
      .replaceFirst(month.substring(0, 3), month);
}

const dayHeight = 48.0;

/// Months or weeks that follow the finger. [page] can also be changed from
/// outside: the next one slides in, one further away is just there.
class DayPages extends StatefulWidget {
  const DayPages({
    super.key,
    required this.view,
    required this.page,
    required this.onPage,
    required this.events,
    required this.selected,
    required this.onTap,
  });

  final CalendarView view;
  final int page;
  final ValueChanged<int> onPage;
  final List<CalendarEvent> events;
  final DateTime? selected;
  final ValueChanged<DateTime> onTap;

  @override
  State<DayPages> createState() => _DayPagesState();
}

class _DayPagesState extends State<DayPages> {
  late final _pages = PageController(initialPage: widget.page);
  late int _page;
  int _moving = 0;

  @override
  void initState() {
    super.initState();
    _page = widget.page;
  }

  @override
  void didUpdateWidget(DayPages old) {
    super.didUpdateWidget(old);
    if (widget.page != _page) _moveTo(widget.page);
  }

  Future<void> _moveTo(int page) async {
    _page = page;
    _moving++;
    if (Motion.isReduced(context) || (page - _pages.page!).abs() >= 2) {
      _pages.jumpToPage(page);
      _moving--;
      return;
    }
    await _pages.animateToPage(page,
        duration: Motion.settle, curve: Motion.curve);
    _moving--;
    // A finger may have stopped it on the way.
    if (mounted) _report();
  }

  void _report() {
    final page = _pages.page!.round();
    if (_moving > 0 || page == _page) return;
    _page = page;
    widget.onPage(page);
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageView.builder(
        controller: _pages,
        physics: const _QuickPages(),
        onPageChanged: (_) => _report(),
        // Keeps its full height while the room for it opens or closes.
        itemBuilder: (context, page) => OverflowBox(
          alignment: Alignment.topCenter,
          minHeight: 0,
          maxHeight: double.infinity,
          child: _Days(
            view: widget.view,
            page: page,
            events: widget.events,
            selected: widget.selected,
            onTap: widget.onTap,
          ),
        ),
      );
}

/// Settles within [Motion.settle]; the usual pages take twice as long.
class _QuickPages extends ScrollPhysics {
  const _QuickPages({super.parent});

  @override
  _QuickPages applyTo(ScrollPhysics? ancestor) =>
      _QuickPages(parent: buildParent(ancestor));

  @override
  SpringDescription get spring =>
      SpringDescription.withDampingRatio(mass: 1, stiffness: 2000);
}

class _Days extends StatelessWidget {
  const _Days({
    required this.view,
    required this.page,
    required this.events,
    required this.selected,
    required this.onTap,
  });

  final CalendarView view;
  final int page;
  final List<CalendarEvent> events;
  final DateTime? selected;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final first = view.firstDay(page), end = view.endOf(page);
    final start = weekStart(first);
    final byDay = <DateTime, List<CalendarEvent>>{};
    for (final occurrence in occurrencesBetween(events, first, end)) {
      (byDay[dayOf(occurrence.start)] ??= []).add(occurrence.event);
    }

    Widget cell(DateTime day) => day.isBefore(first) || !day.isBefore(end)
        ? const SizedBox.shrink()
        : _Day(
            day: day,
            events: byDay[day] ?? const [],
            selected: selected != null && sameDay(day, selected!),
            onTap: () => onTap(day),
          );

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var row = 0; row < view.rows(page); row++)
          SizedBox(
            height: dayHeight,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: cell(DateTime(
                        start.year, start.month, start.day + row * 7 + i)),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Day extends ConsumerWidget {
  const _Day({
    required this.day,
    required this.events,
    required this.selected,
    required this.onTap,
  });

  final DateTime day;
  final List<CalendarEvent> events;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = sameDay(day, DateTime.now());
    final major = events.where((event) => event.isMajor).length;
    final colors = {for (final event in events) creatorOf(ref, event).color};
    return Pressable(
      onTap: onTap,
      selected: selected,
      label: [
        if (today) 'Today',
        formatFullDay(day),
        if (events.isNotEmpty)
          events.length == 1 ? '1 event' : '${events.length} events',
        if (major > 0) '$major major',
      ].join(', '),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? NeuColors.primary : null,
              border: today && !selected
                  ? Border.all(color: NeuColors.primary, width: 1.5)
                  : null,
            ),
            child: Text(
              '${day.day}',
              style: AppTextStyles.bodyMd.copyWith(
                color: selected
                    ? NeuColors.onPrimary
                    : today
                        ? NeuColors.primary
                        : NeuColors.onSurface,
                fontWeight:
                    today || selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ),
          SizedBox(
            height: 12,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (major > 0)
                  const Icon(Icons.star_rounded,
                      size: 12, color: NeuColors.tertiary),
                for (final color in colors)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: CreatorDot(color: color, size: 6),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
