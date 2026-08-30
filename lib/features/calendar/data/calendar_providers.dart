import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/reminder_service.dart';
import '../domain/calendar_event.dart';
import 'calendar_repository.dart';

/// Month shown by the calendar grid.
final displayedMonthProvider = StateProvider<DateTime>((ref) {
  final now = DateTime.now();
  return DateTime(now.year, now.month);
});

/// The day the user tapped; null means "no explicit selection".
final selectedDayProvider = StateProvider<DateTime?>((ref) => null);

/// False = month grid, true = week strip.
final weekViewModeProvider = StateProvider<bool>((ref) => false);

final calendarEventsProvider =
    StateNotifierProvider<CalendarEventsNotifier, AsyncValue<List<CalendarEvent>>>(
  (ref) => CalendarEventsNotifier(ref),
);

class CalendarEventsNotifier extends StateNotifier<AsyncValue<List<CalendarEvent>>> {
  CalendarEventsNotifier(this._ref) : super(const AsyncValue.loading());

  final Ref _ref;

  CalendarRepository get _repo => _ref.read(calendarRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final events = await _repo.listEvents();
      state = AsyncValue.data(events);
      for (final event in events.where((e) => e.hasReminder)) {
        unawaited(_reminders.scheduleForEvent(event));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Insert or replace [event] in the cached list and reschedule its reminder.
  void upsert(CalendarEvent event) {
    state = state.whenData((events) {
      final index = events.indexWhere((e) => e.id == event.id);
      final next = index == -1
          ? [event, ...events]
          : [...events.sublist(0, index), event, ...events.sublist(index + 1)];
      return next;
    });
    if (event.hasReminder && event.reminderFireAt!.isAfter(DateTime.now())) {
      unawaited(_reminders.scheduleForEvent(event));
    } else {
      unawaited(_reminders.cancelForEvent(event.id));
    }
  }

  void remove(int eventId) {
    unawaited(_reminders.cancelForEvent(eventId));
    state = state.whenData(
      (events) => events.where((e) => e.id != eventId).toList(),
    );
  }

  Future<void> refresh() => load();
}

/// Events starting on [day], in local time. All-day events count for their
/// local calendar date.
List<CalendarEvent> eventsOnDay(List<CalendarEvent> events, DateTime day) {
  bool sameDay(CalendarEvent e) {
    final start = e.startAt.toLocal();
    return start.year == day.year && start.month == day.month && start.day == day.day;
  }

  return events.where(sameDay).toList()
    ..sort((a, b) {
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      return a.startAt.compareTo(b.startAt);
    });
}

/// Upcoming events from today onward (used when no day is selected).
List<CalendarEvent> upcomingEvents(
  List<CalendarEvent> events,
  DateTime now,
  int limit,
) {
  final today = DateTime(now.year, now.month, now.day);
  final future = events
      .where((e) => !e.startAt.toLocal().isBefore(today))
      .toList()
    ..sort((a, b) => a.startAt.compareTo(b.startAt));
  return future.take(limit).toList();
}
