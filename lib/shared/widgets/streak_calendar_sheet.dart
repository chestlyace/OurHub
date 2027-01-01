import 'package:flutter/material.dart';
import 'package:ourhub/shared/models/streak.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

typedef LoadStreakCalendar = Future<StreakCalendar> Function(
    {int? month, int? year});

class StreakCalendarSheet extends StatelessWidget {
  const StreakCalendarSheet({super.key, required this.load});

  final LoadStreakCalendar load;

  static void show(BuildContext context, {required LoadStreakCalendar load}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StreakCalendarSheet(load: load),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) => Container(
        decoration: const BoxDecoration(
          color: NeuColors.background,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: NeuColors.onSurfaceVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
              child: Text(
                'Streak Calendar',
                style: AppTextStyles.headlineLgMobile.copyWith(
                  color: NeuColors.onSurface,
                ),
              ),
            ),
            Expanded(
              child: ListView(
                controller: scrollController,
                padding: const EdgeInsets.all(20),
                children: [StreakCalendarView(load: load)],
              ),
            ),
          ],
        ),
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
  DateTime _currentMonth = DateTime.now();
  late Future<StreakCalendar> _calendar = _load();

  Future<StreakCalendar> _load() =>
      widget.load(month: _currentMonth.month, year: _currentMonth.year);

  void _changeMonth(int by) {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + by);
      _calendar = _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final monthNames = [
      '', 'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December'
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildMonthNav(monthNames),
        const SizedBox(height: 16),
        FutureBuilder(
          future: _calendar,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(
                child: CircularProgressIndicator(
                    color: NeuColors.primary),
              );
            }
            final calendar = snapshot.data;
            if (calendar == null) {
              return Center(
                child: TextButton(
                  onPressed: () => _changeMonth(0),
                  child: const Text(
                      'Could not load this month. Try again'),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildStats(calendar),
                const SizedBox(height: 20),
                _buildCalendarGrid(calendar),
                const SizedBox(height: 20),
                _buildPartnerLegend(calendar),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildMonthNav(List<String> monthNames) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton(
          onPressed: () => _changeMonth(-1),
          icon: const Icon(Icons.chevron_left_rounded, size: 28),
          color: NeuColors.onSurface,
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${monthNames[_currentMonth.month]} ${_currentMonth.year}',
              style: AppTextStyles.headlineSm.copyWith(
                color: NeuColors.onSurface,
              ),
            ),
          ),
        ),
        IconButton(
          onPressed: () => _changeMonth(1),
          icon: const Icon(Icons.chevron_right_rounded, size: 28),
          color: NeuColors.onSurface,
        ),
      ],
    );
  }

  Widget _buildStats(StreakCalendar calendar) {
    return Row(
      children: [
        Expanded(
          child: NeuWell(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Text(
                  '${calendar.currentStreak}',
                  style: AppTextStyles.headlineLgMobile.copyWith(
                    color: NeuColors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Current',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: NeuWell(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Text(
                  '${calendar.longestStreak}',
                  style: AppTextStyles.headlineLgMobile.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Best',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: NeuWell(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Text(
                  '${calendar.totalCompleteDays}',
                  style: AppTextStyles.headlineLgMobile.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Total',
                  style: AppTextStyles.labelCaps.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCalendarGrid(StreakCalendar calendar) {
    final firstDay = DateTime(_currentMonth.year, _currentMonth.month, 1);
    final startWeekday = firstDay.weekday % 7;
    final daysInMonth =
        DateTime(_currentMonth.year, _currentMonth.month + 1, 0).day;

    final dayMap = <String, StreakCalendarDay>{};
    for (final d in calendar.days) {
      dayMap[d.date] = d;
    }

    final today = DateTime.now();
    final todayStr =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    final cells = <Widget>[];
    for (final dayName in ['S', 'M', 'T', 'W', 'T', 'F', 'S']) {
      cells.add(
        Center(
          child: Text(
            dayName,
            style: AppTextStyles.labelCaps.copyWith(
              color: NeuColors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      );
    }

    for (int i = 0; i < startWeekday; i++) {
      cells.add(const SizedBox.shrink());
    }

    for (int day = 1; day <= daysInMonth; day++) {
      final dateStr =
          '${_currentMonth.year}-${_currentMonth.month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
      final calDay = dayMap[dateStr];
      final isToday = dateStr == todayStr;
      final isComplete = calDay?.isComplete ?? false;
      final authorCount = calDay?.authors.length ?? 0;

      cells.add(
        GestureDetector(
          onTap: calDay != null ? () => _showDayDetail(calDay, calendar.partners) : null,
          child: Container(
            decoration: BoxDecoration(
              color: isComplete
                  ? NeuColors.primary.withValues(alpha: 0.15)
                  : authorCount > 0
                      ? Colors.orange.withValues(alpha: 0.1)
                      : null,
              shape: BoxShape.circle,
              border: isToday
                  ? Border.all(color: NeuColors.primary, width: 2)
                  : null,
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$day',
                    style: AppTextStyles.bodyMd.copyWith(
                      color: isComplete
                          ? NeuColors.primary
                          : NeuColors.onSurface,
                      fontWeight:
                          isToday ? FontWeight.w700 : FontWeight.w400,
                    ),
                  ),
                  if (authorCount > 0)
                    Container(
                      width: 4,
                      height: 4,
                      margin: const EdgeInsets.only(top: 2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isComplete
                            ? NeuColors.primary
                            : Colors.orange,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return NeuWell(
      padding: const EdgeInsets.all(12),
      child: GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        childAspectRatio: 1,
        children: cells,
      ),
    );
  }

  Widget _buildPartnerLegend(StreakCalendar calendar) {
    if (calendar.partners.isEmpty) return const SizedBox.shrink();

    return NeuWell(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Legend',
            style: AppTextStyles.labelCaps.copyWith(
              color: NeuColors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 16,
            runSpacing: 4,
            children: [
              _legendDot(NeuColors.primary, 'Both posted'),
              _legendDot(Colors.orange, 'One posted'),
              _legendDot(
                  NeuColors.onSurfaceVariant.withValues(alpha: 0.3), 'Missed'),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: NeuColors.outlineVariant),
          const SizedBox(height: 12),
          ...calendar.partners.map((p) {
            final color = p.favoriteColor != null &&
                    p.favoriteColor!.replaceFirst('#', '').length == 6
                ? Color(int.parse(
                    'FF${p.favoriteColor!.replaceFirst('#', '')}',
                    radix: 16))
                : NeuColors.primary;

            int daysPosted = 0;
            for (final d in calendar.days) {
              if (d.authors.contains(p.userId)) daysPosted++;
            }

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: color,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      p.name,
                      style: AppTextStyles.bodyMd.copyWith(
                        color: NeuColors.onSurface,
                      ),
                    ),
                  ),
                  Text(
                    '$daysPosted days',
                    style: AppTextStyles.labelCaps.copyWith(
                      color: NeuColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(shape: BoxShape.circle, color: color),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTextStyles.labelCaps.copyWith(
            color: NeuColors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  void _showDayDetail(
      StreakCalendarDay day, List<StreakCalendarPartner> partners) {
    final date = DateTime.parse(day.date);
    final monthNames = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final dayLabel = '${monthNames[date.month]} ${date.day}';

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        margin: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: NeuColors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(16),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  day.isComplete
                      ? Icons.check_circle_rounded
                      : day.authors.isNotEmpty
                          ? Icons.info_outline_rounded
                          : Icons.cancel_rounded,
                  color: day.isComplete
                      ? NeuColors.primary
                      : day.authors.isNotEmpty
                          ? Colors.orange
                          : NeuColors.onSurfaceVariant,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Text(
                  dayLabel,
                  style: AppTextStyles.headlineSm.copyWith(
                    color: NeuColors.onSurface,
                  ),
                ),
                const Spacer(),
                if (day.isComplete)
                  Text(
                    'Streak day!',
                    style: AppTextStyles.labelCaps.copyWith(
                      color: NeuColors.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            ...partners.map((p) {
              final posted = day.authors.contains(p.userId);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  children: [
                    Icon(
                      posted
                          ? Icons.check_circle_rounded
                          : Icons.cancel_rounded,
                      color: posted ? NeuColors.primary : NeuColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      p.name,
                      style: AppTextStyles.bodyMd.copyWith(
                        color: NeuColors.onSurface,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      posted ? 'Posted' : 'Missed',
                      style: AppTextStyles.labelCaps.copyWith(
                        color: posted
                            ? NeuColors.primary
                            : NeuColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}
