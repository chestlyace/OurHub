import 'package:flutter/material.dart';
import 'package:ourhub/shared/models/streak.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

import '../dates.dart';
import 'pressable.dart';
import 'tick.dart';

typedef LoadStreakCalendar = Future<StreakCalendar> Function(
    {int? month, int? year});

class StreakCalendarSheet extends StatelessWidget {
  const StreakCalendarSheet({super.key, required this.load});

  final LoadStreakCalendar load;

  static void show(BuildContext context, {required LoadStreakCalendar load}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: NeuColors.surfaceContainerLow,
      builder: (_) => StreakCalendarSheet(load: load),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Your streak',
              style: AppTextStyles.headlineMd
                  .copyWith(color: NeuColors.onSurface),
            ),
          ),
          const SizedBox(height: 8),
          StreakCalendarView(load: load),
        ],
      ),
    );
  }
}

/// One month of a streak, with buttons to the other months.
class StreakCalendarView extends StatefulWidget {
  const StreakCalendarView({super.key, required this.load});

  final LoadStreakCalendar load;

  @override
  State<StreakCalendarView> createState() => _StreakCalendarViewState();
}

class _StreakCalendarViewState extends State<StreakCalendarView> {
  final _today = dayOf(DateTime.now());
  late DateTime _month = DateTime(_today.year, _today.month);
  late Future<StreakCalendar> _calendar = _load();

  Future<StreakCalendar> _load() =>
      widget.load(month: _month.month, year: _month.year);

  void _changeMonth(int by) {
    setState(() {
      _month = DateTime(_month.year, _month.month + by);
      _calendar = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: _calendar,
      // Until another month is there, what was known stays.
      builder: (context, snapshot) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _monthNav(),
          const SizedBox(height: 8),
          if (snapshot.hasError)
            TextButton(
              onPressed: () => _changeMonth(0),
              child: const Text('Couldn’t load this month. Try again'),
            )
          else
            _stats(snapshot.data),
          const SizedBox(height: 16),
          _days(snapshot.data),
          const SizedBox(height: 16),
          _legend(snapshot.data),
        ],
      ),
    );
  }

  Widget _monthNav() {
    final isNow = _month.year == _today.year && _month.month == _today.month;
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous month',
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left_rounded, size: 28),
          color: NeuColors.onSurface,
        ),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatMonth(_month),
              style:
                  AppTextStyles.headlineSm.copyWith(color: NeuColors.onSurface),
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next month',
          onPressed: isNow ? null : () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right_rounded, size: 28),
          color: NeuColors.onSurface,
          disabledColor: NeuColors.outlineVariant,
        ),
      ],
    );
  }

  Widget _stats(StreakCalendar? calendar) => Row(
        children: [
          for (final (i, (name, count)) in [
            ('Now', calendar?.currentStreak),
            ('Best', calendar?.longestStreak),
            ('In all', calendar?.totalCompleteDays),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
              child: MergeSemantics(
                child: NeuWell(
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
                  child: Column(
                    children: [
                      Text(
                        '${count ?? '–'}',
                        style: AppTextStyles.headlineLgMobile.copyWith(
                          color:
                              i == 0 ? NeuColors.primary : NeuColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        name,
                        style: AppTextStyles.labelCaps
                            .copyWith(color: NeuColors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      );

  Widget _days(StreakCalendar? calendar) {
    final days = {
      for (final day in calendar?.days ?? const <StreakCalendarDay>[])
        day.date: day
    };
    final before = weekOrder.indexOf(_month.weekday);
    final count = DateTime(_month.year, _month.month + 1, 0).day;
    return NeuWell(
      padding: const EdgeInsets.all(8),
      child: Column(
        children: [
          ExcludeSemantics(
            child: Row(
              children: [
                for (final weekday in weekOrder)
                  Expanded(
                    child: Text(
                      weekdayNames[weekday - 1][0],
                      textAlign: TextAlign.center,
                      style: AppTextStyles.labelCaps
                          .copyWith(color: NeuColors.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 7, mainAxisExtent: 44),
            itemCount: before + count,
            itemBuilder: (context, i) {
              if (i < before) return const SizedBox.shrink();
              final date = DateTime(_month.year, _month.month, i - before + 1);
              return _day(date, days[isoDay(date)], calendar);
            },
          ),
        ],
      ),
    );
  }

  Widget _day(DateTime date, StreakCalendarDay? day, StreakCalendar? calendar) {
    final isToday = date == _today;
    final color = switch (day) {
      StreakCalendarDay(isComplete: true) => NeuColors.primary,
      StreakCalendarDay(authors: [_, ...]) => NeuColors.tertiary,
      _ => null,
    };
    final who = [
      for (final partner in calendar?.partners ?? const <StreakCalendarPartner>[])
        if (day?.authors.contains(partner.userId) ?? false) partner.name
    ];
    return Pressable(
      label: [
        '${weekdayNames[date.weekday - 1]} ${formatDate(date)}',
        if (isToday) 'today',
        ...who,
      ].join(', '),
      radius: 22,
      onTap: color == null ? null : () => _showDay(date, day!, calendar!),
      child: Container(
        margin: const EdgeInsets.all(2),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color?.withValues(alpha: 0.15),
          shape: BoxShape.circle,
          border: isToday ? Border.all(color: NeuColors.primary, width: 2) : null,
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${date.day}',
                style: AppTextStyles.bodyMd.copyWith(
                  color: color ?? NeuColors.onSurface,
                  fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                ),
              ),
              // One dot for each of you who took part.
              if (color != null)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < (day!.isComplete ? 2 : 1); i++)
                      _dot(color, size: 4),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _dot(Color color, {double size = 8}) => Container(
        width: size,
        height: size,
        margin: const EdgeInsets.symmetric(horizontal: 1),
        decoration: BoxDecoration(shape: BoxShape.circle, color: color),
      );

  Widget _legend(StreakCalendar? calendar) {
    final small =
        AppTextStyles.labelCaps.copyWith(color: NeuColors.onSurfaceVariant);
    return NeuWell(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              for (final (color, text) in const [
                (NeuColors.primary, 'Both of you'),
                (NeuColors.tertiary, 'One of you'),
              ])
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _dot(color),
                    const SizedBox(width: 4),
                    Text(text, style: small),
                  ],
                ),
            ],
          ),
          for (final partner
              in calendar?.partners ?? const <StreakCalendarPartner>[])
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      partner.name,
                      style: AppTextStyles.bodyMd
                          .copyWith(color: NeuColors.onSurface),
                    ),
                  ),
                  Text(
                    switch (calendar!.days
                        .where((day) => day.authors.contains(partner.userId))
                        .length) {
                      1 => '1 day',
                      final days => '$days days',
                    },
                    style: small,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showDay(DateTime date, StreakCalendarDay day, StreakCalendar calendar) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: NeuColors.surfaceContainerHigh,
      builder: (_) => SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              header: true,
              child: Text(
                formatShortDate(date),
                style: AppTextStyles.headlineSm
                    .copyWith(color: NeuColors.onSurface),
              ),
            ),
            for (final partner in calendar.partners)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Row(
                  children: [
                    Tick(done: day.authors.contains(partner.userId)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        day.authors.contains(partner.userId)
                            ? '${partner.name} took part'
                            : '${partner.name} did not take part',
                        style: AppTextStyles.bodyMd
                            .copyWith(color: NeuColors.onSurface),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
