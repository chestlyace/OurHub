import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/live_changes.dart';
import '../../../core/providers/live_notifier.dart';
import '../../../core/services/reminder_service.dart';
import '../domain/calendar_event.dart';
import 'calendar_repository.dart';

final calendarEventsProvider = StateNotifierProvider<CalendarEventsNotifier,
    AsyncValue<List<CalendarEvent>>>(CalendarEventsNotifier.new);

class CalendarEventsNotifier extends LiveNotifier<List<CalendarEvent>> {
  CalendarEventsNotifier(super.ref)
      : super(path: '/calendar', area: LiveArea.calendar);

  CalendarRepository get _repo => ref.read(calendarRepositoryProvider);

  @override
  List<CalendarEvent> parse(Json json) => [
        for (final event in json['events'] as List)
          CalendarEvent.fromJson(event as Json)
      ];

  @override
  void onConfirmed(List<CalendarEvent> value) =>
      unawaited(ref.read(reminderServiceProvider).syncEvents(value));

  /// Without an [id] it is a new event. Shows once it is saved.
  Future<CalendarEvent> save(int? id, EventDraft draft) => change<CalendarEvent>(
        send: () => id == null
            ? _repo.createEvent(draft)
            : _repo.updateEvent(id, draft),
        then: (events, saved) => [
          for (final event in events)
            if (event.id != saved.id) event,
          saved,
        ],
      );

  Future<void> remove(int id) => change(
        now: (events) => [
          for (final event in events)
            if (event.id != id) event,
        ],
        send: () => _repo.deleteEvent(id),
      );

  Future<void> markExported(int id, String googleEventId) => change<CalendarEvent>(
        send: () => _repo.markGoogleExported(id, googleEventId),
        then: (events, saved) => [
          for (final event in events) event.id == id ? saved : event,
        ],
      );
}

int _byTime(EventOccurrence a, EventOccurrence b) {
  if (a.event.allDay != b.event.allDay &&
      a.start.year == b.start.year &&
      a.start.month == b.start.month &&
      a.start.day == b.start.day) {
    return a.event.allDay ? -1 : 1;
  }
  return a.start.compareTo(b.start);
}

/// What happens from [from] on and before [to], in order.
List<EventOccurrence> occurrencesBetween(
        List<CalendarEvent> events, DateTime from, DateTime to) =>
    [for (final event in events) ...event.occurrences(from, to)]
      ..sort(_byTime);

List<EventOccurrence> eventsOnDay(List<CalendarEvent> events, DateTime day) =>
    occurrencesBetween(events, DateTime(day.year, day.month, day.day),
        DateTime(day.year, day.month, day.day + 1));

/// The next [limit] things from today on. Of an event that repeats, only the
/// next time, or it would be the whole list.
List<EventOccurrence> upcomingEvents(
    List<CalendarEvent> events, DateTime now, int limit) {
  final today = DateTime(now.year, now.month, now.day);
  final next = [
    for (final event in events)
      ?event
          .occurrences(today, DateTime(now.year + 100, now.month, now.day))
          .firstOrNull,
  ]..sort(_byTime);
  return next.take(limit).toList();
}
