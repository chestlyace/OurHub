import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_card.dart';
import '../../../shared/widgets/neu_toggle.dart';
import '../../../shared/widgets/neu_well.dart';
import '../../../shared/widgets/streak_badge.dart';
import '../../../core/providers/couple_provider.dart';
import '../../journal/data/journal_providers.dart';
import '../data/calendar_providers.dart';
import '../data/calendar_repository.dart';
import '../domain/calendar_event.dart';
import '../presentation/event_form_sheet.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});

  @override
  ConsumerState<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends ConsumerState<CalendarScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.read(calendarEventsProvider.notifier).load());
  }

  @override
  Widget build(BuildContext context) {
    final displayedMonth = ref.watch(displayedMonthProvider);
    final weekView = ref.watch(weekViewModeProvider);
    final selectedDay = ref.watch(selectedDayProvider);
    final eventsAsync = ref.watch(calendarEventsProvider);
    final streak = ref.watch(journalStreakProvider).valueOrNull;

    return Scaffold(
      backgroundColor: NeuColors.background,
      body: Stack(
        children: [
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              padding: const EdgeInsets.only(top: 100, bottom: 120),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight - 220),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          children: [
                            NeuCard(
                              padding: const EdgeInsets.all(8),
                              borderRadius: 9999,
                              child: const SizedBox(
                                width: 24,
                                height: 24,
                                child: Icon(
                                  Icons.person,
                                  color: NeuColors.onSurfaceVariant,
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Twofold',
                              style: AppTextStyles.display.copyWith(
                                color: NeuColors.onSurface,
                              ),
                            ),
                            const Spacer(),
                            if (streak != null && streak.currentStreak > 0)
                              StreakBadge(count: streak.currentStreak),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Row(
                          children: [
                            GestureDetector(
                              onTap: () => _shiftMonth(ref, displayedMonth, -1),
                              child: NeuButton(
                                onTap: () => _shiftMonth(ref, displayedMonth, -1),
                                child: const Icon(
                                  Icons.chevron_left,
                                  color: NeuColors.onSurface,
                                  size: 22,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Center(
                                child: Text(
                                  _monthLabel(displayedMonth),
                                  style: AppTextStyles.headlineLgMobile.copyWith(
                                    color: NeuColors.onSurface,
                                  ),
                                ),
                              ),
                            ),
                            NeuButton(
                              onTap: () => _shiftMonth(ref, displayedMonth, 1),
                              child: const Icon(
                                Icons.chevron_right,
                                color: NeuColors.onSurface,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            NeuWell(
                              borderRadius: 9999,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    weekView ? 'Week' : 'Month',
                                    style: AppTextStyles.labelCaps.copyWith(
                                      color: NeuColors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  NeuToggle(
                                    value: weekView,
                                    onChanged: (v) =>
                                        ref.read(weekViewModeProvider.notifier).state = v,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: eventsAsync.when(
                          loading: () => const Center(
                            child: CircularProgressIndicator(color: NeuColors.primary),
                          ),
                          error: (error, _) => Center(
                            child: NeuCard(
                              padding: const EdgeInsets.all(24),
                              onTap: () =>
                                  ref.read(calendarEventsProvider.notifier).load(),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Could not load events',
                                    style: AppTextStyles.bodyMd.copyWith(
                                      color: NeuColors.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    'Tap to retry',
                                    style: AppTextStyles.labelCaps.copyWith(
                                      color: NeuColors.primary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          data: (events) => weekView
                              ? _buildWeekStrip(ref, displayedMonth, selectedDay, events)
                              : _buildMonthGrid(ref, displayedMonth, selectedDay, events),
                        ),
                      ),
                      const SizedBox(height: 24),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Text(
                          selectedDay == null
                              ? 'Upcoming'
                              : _dayLabel(selectedDay),
                          style: AppTextStyles.headlineSm.copyWith(
                            color: NeuColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      eventsAsync.when(
                        loading: () => const SizedBox.shrink(),
                        error: (_, _) => const SizedBox.shrink(),
                        data: (events) => _buildEventList(
                          ref,
                          events,
                          selectedDay,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            bottom: 100,
            right: 20,
            child: NeuButton(
              onTap: () => _openEventForm(ref, null),
              size: 56,
              circle: true,
              color: NeuColors.primary,
              child: const Icon(
                Icons.add,
                color: NeuColors.onPrimary,
                size: 28,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _shiftMonth(WidgetRef ref, DateTime month, int delta) {
    ref.read(displayedMonthProvider.notifier).state =
        DateTime(month.year, month.month + delta);
  }

  Future<void> _openEventForm(WidgetRef ref, CalendarEvent? event) async {
    final result = await EventFormSheet.show(
      context,
      initial: event,
      anchorDay: ref.read(selectedDayProvider) ?? ref.read(displayedMonthProvider),
    );
    if (result == null || !mounted) return;

    final notifier = ref.read(calendarEventsProvider.notifier);
    try {
      final saved = result.id == 0
          ? await ref.read(calendarRepositoryProvider).createEvent(
                title: result.title,
                startAt: result.startAt,
                endAt: result.endAt,
                allDay: result.allDay,
                location: result.location,
                isMajor: result.isMajor,
                reminderLeadMinutes: result.reminderLeadMinutes,
              )
          : await ref.read(calendarRepositoryProvider).updateEvent(
                result.id,
                title: result.title,
                startAt: result.startAt,
                endAt: result.endAt,
                clearEndAt: result.endAt == null,
                allDay: result.allDay,
                location: result.location,
                clearLocation: result.location == null || result.location!.isEmpty,
                isMajor: result.isMajor,
                reminderLeadMinutes: result.reminderLeadMinutes,
                clearReminder: result.reminderLeadMinutes == null,
              );
      notifier.upsert(saved);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: NeuColors.errorContainer,
            content: Text(
              'Could not save event. Try again.',
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.onErrorContainer,
              ),
            ),
          ),
        );
      }
    }
  }

  Widget _buildMonthGrid(
    WidgetRef ref,
    DateTime month,
    DateTime? selectedDay,
    List<CalendarEvent> events,
  ) {
    final firstOfMonth = DateTime(month.year, month.month, 1);
    final leadingBlanks = firstOfMonth.weekday % 7; // Sunday-first.
    final daysInMonth = _daysInMonth(month.year, month.month);
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    return NeuCard(
      padding: const EdgeInsets.all(16),
      borderRadius: 16,
      child: Column(
        children: [
          Row(
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                .map(
                  (d) => Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          d,
                          style: AppTextStyles.labelCaps.copyWith(
                            color: NeuColors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          ...List.generate(totalCells ~/ 7, (rowIndex) {
            return Row(
              children: List.generate(7, (colIndex) {
                final cellIndex = rowIndex * 7 + colIndex;
                final dayNumber = cellIndex - leadingBlanks + 1;
                if (dayNumber < 1 || dayNumber > daysInMonth) {
                  return const Expanded(child: SizedBox(height: 48));
                }
                final day = DateTime(month.year, month.month, dayNumber);
                final isToday = _isSameDay(day, DateTime.now());
                final isSelected = selectedDay != null && _isSameDay(day, selectedDay);
                final dayEvents = eventsOnDay(events, day);
                final dots = _dotColors(dayEvents);

                return Expanded(
                  child: SizedBox(
                    height: 48,
                    child: Center(
                      child: GestureDetector(
                        onTap: () => ref.read(selectedDayProvider.notifier).state = day,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? NeuColors.primaryContainer.withValues(alpha: 0.2)
                                    : Colors.transparent,
                                shape: BoxShape.circle,
                                border: isToday && !isSelected
                                    ? Border.all(color: NeuColors.primary.withValues(alpha: 0.6))
                                    : null,
                              ),
                              child: Center(
                                child: Text(
                                  '$dayNumber',
                                  style: AppTextStyles.bodyMd.copyWith(
                                    color: isSelected
                                        ? NeuColors.primary
                                        : isToday
                                            ? NeuColors.primary
                                            : NeuColors.onSurface,
                                    fontWeight: isToday || isSelected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                            ),
                            if (dots.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: dots
                                      .map(
                                        (color) => Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 1),
                                          child: Container(
                                            width: 5,
                                            height: 5,
                                            decoration: BoxDecoration(
                                              color: color,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                        ),
                                      )
                                      .toList(),
                                ),
                              )
                            else
                              const SizedBox(height: 7),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildWeekStrip(
    WidgetRef ref,
    DateTime month,
    DateTime? selectedDay,
    List<CalendarEvent> events,
  ) {
    // Week containing the selected day (or today).
    final anchor = selectedDay ?? DateTime.now();
    final startOfWeek = anchor.subtract(Duration(days: anchor.weekday % 7));

    return Row(
      children: List.generate(7, (i) {
        final day = startOfWeek.add(Duration(days: i));
        final isToday = _isSameDay(day, DateTime.now());
        final isSelected = selectedDay != null && _isSameDay(day, selectedDay);
        final dayEvents = eventsOnDay(events, day);
        final dots = _dotColors(dayEvents);

        return Expanded(
          child: GestureDetector(
            onTap: () => ref.read(selectedDayProvider.notifier).state = day,
            child: Column(
              children: [
                Text(
                  _weekdayLabel(day),
                  style: AppTextStyles.labelCaps.copyWith(
                    color: isSelected
                        ? NeuColors.primary
                        : NeuColors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  height: 52,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? NeuColors.primaryContainer.withValues(alpha: 0.2)
                        : NeuColors.surfaceContainerLow,
                    shape: BoxShape.circle,
                    border: isToday && !isSelected
                        ? Border.all(color: NeuColors.primary.withValues(alpha: 0.6))
                        : null,
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '${day.day}',
                          style: AppTextStyles.bodyMd.copyWith(
                            color: isSelected || isToday
                                ? NeuColors.primary
                                : NeuColors.onSurface,
                            fontWeight:
                                isToday || isSelected ? FontWeight.w600 : FontWeight.w400,
                          ),
                        ),
                        if (dots.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: dots
                                  .map(
                                    (color) => Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 1),
                                      child: Container(
                                        width: 4,
                                        height: 4,
                                        decoration: BoxDecoration(
                                          color: color,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                    ),
                                  )
                                  .toList(),
                            ),
                          )
                        else
                          const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildEventList(
    WidgetRef ref,
    List<CalendarEvent> events,
    DateTime? selectedDay,
  ) {
    final list = selectedDay == null
        ? upcomingEvents(events, DateTime.now(), 10)
        : eventsOnDay(events, selectedDay);

    if (list.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: NeuWell(
          borderRadius: 24,
          padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
          child: Center(
            child: Text(
              selectedDay == null
                  ? 'No upcoming events'
                  : 'Nothing planned for this day',
              style: AppTextStyles.bodyMd.copyWith(
                color: NeuColors.onSurfaceVariant,
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        children: [
          for (var i = 0; i < list.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _buildEventCard(ref, list[i], selectedDay),
          ],
        ],
      ),
    );
  }

  Widget _buildEventCard(WidgetRef ref, CalendarEvent event, DateTime? selectedDay) {
    // Major events keep the tertiary accent; otherwise the creator's color.
    final accent = event.isMajor ? NeuColors.tertiaryContainer : _eventColor(event);
    final dayText = event.startAt.toLocal().day.toString();
    final subtitle = event.allDay
        ? 'All day${event.location != null && event.location!.isNotEmpty ? ' • ${event.location}' : ''}'
        : '${_formatTime(event.startAt.toLocal())}'
            '${event.endAt != null ? ' – ${_formatTime(event.endAt!.toLocal())}' : ''}'
            '${event.location != null && event.location!.isNotEmpty ? ' • ${event.location}' : ''}';

    return NeuCard(
      padding: const EdgeInsets.all(16),
      onTap: () => _openEventForm(ref, event),
      child: Row(
        children: [
          NeuWell(
            borderRadius: 9999,
            child: Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Text(
                  dayText,
                  style: AppTextStyles.headlineMd.copyWith(
                    color: event.isMajor ? NeuColors.tertiary : accent,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (event.isMajor)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.star_rounded,
                          color: NeuColors.tertiary,
                          size: 16,
                        ),
                      ),
                    if (event.hasReminder)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Icon(
                          Icons.notifications_active_outlined,
                          color: NeuColors.onSurfaceVariant,
                          size: 14,
                        ),
                      ),
                    Expanded(
                      child: Text(
                        event.title,
                        style: AppTextStyles.headlineSm.copyWith(
                          color: NeuColors.onSurface,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTextStyles.bodyMd.copyWith(
                    color: NeuColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (event.isExported)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: Icon(
                Icons.cloud_done_outlined,
                color: NeuColors.onSurfaceVariant,
                size: 18,
              ),
            ),
        ],
      ),
    );
  }

  List<Color> _dotColors(List<CalendarEvent> dayEvents) {
    if (dayEvents.isEmpty) return const [];
    // Major events always stand out in the tertiary accent.
    if (dayEvents.any((e) => e.isMajor)) {
      return [NeuColors.tertiaryContainer];
    }
    // Otherwise show the color of each event's creator, like the chat bubbles.
    final colors = dayEvents.map(_eventColor).toSet().toList();
    return colors.length > 3 ? colors.take(3).toList() : colors;
  }

  /// The creator's favorite color (same token used for chat bubbles), falling
  /// back to the primary accent when unavailable.
  Color _eventColor(CalendarEvent event) {
    final me = ref.watch(currentUserProvider);
    final partner = ref.watch(currentPartnerProvider);
    final user = me?.id == event.createdBy
        ? me
        : (partner?.id == event.createdBy ? partner : null);
    final hex = user?.favoriteColor?.replaceFirst('#', '');
    if (hex != null && hex.length == 6) {
      try {
        return Color(int.parse('FF$hex', radix: 16));
      } catch (_) {
        // Fall through to the default accent on a malformed value.
      }
    }
    return NeuColors.primaryContainer;
  }

  bool _isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  int _daysInMonth(int year, int month) {
    final firstNext = month == 12 ? DateTime(year + 1, 1, 1) : DateTime(year, month + 1, 1);
    return firstNext.subtract(const Duration(days: 1)).day;
  }

  String _monthLabel(DateTime month) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    return '${months[month.month - 1]} ${month.year}';
  }

  String _weekdayLabel(DateTime day) {
    const labels = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
    return labels[day.weekday % 7];
  }

  String _dayLabel(DateTime day) {
    const months = [
      'January', 'February', 'March', 'April', 'May', 'June',
      'July', 'August', 'September', 'October', 'November', 'December',
    ];
    const weekdays = [
      'Sunday', 'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday',
    ];
    return '${weekdays[day.weekday % 7]}, ${months[day.month - 1]} ${day.day}';
  }

  String _formatTime(DateTime t) {
    final hour = t.hour == 0
        ? 12
        : (t.hour > 12 ? t.hour - 12 : t.hour);
    final period = t.hour < 12 ? 'AM' : 'PM';
    final minute = t.minute.toString().padLeft(2, '0');
    return '$hour:$minute $period';
  }
}
