import 'dart:math';

/// How long before an event's start its one-shot reminder fires.
enum ReminderLead {
  none(0),
  halfHour(30),
  oneHour(60),
  oneDay(1440),
  oneWeek(10080);

  const ReminderLead(this.minutes);

  final int minutes;

  static ReminderLead fromMinutes(int? minutes) => switch (minutes) {
        null || 0 => ReminderLead.none,
        30 => ReminderLead.halfHour,
        60 => ReminderLead.oneHour,
        1440 => ReminderLead.oneDay,
        10080 => ReminderLead.oneWeek,
        _ => ReminderLead.none,
      };
}

enum EventRepeat {
  daily('Every day'),
  weekly('Every week'),
  monthly('Every month'),
  yearly('Every year');

  const EventRepeat(this.label);

  final String label;
}

/// Domain entity for a couple's calendar event.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.startAt,
    this.endAt,
    this.allDay = false,
    this.location,
    this.isMajor = false,
    this.reminderLeadMinutes,
    this.googleEventId,
    this.createdBy = 0,
    this.repeat,
    this.repeatUntil,
  });

  final int id;
  final int coupleId;
  final String title;

  /// Event start in UTC (from the API); display code converts to local.
  final DateTime startAt;
  final DateTime? endAt;
  final bool allDay;
  final String? location;
  final bool isMajor;
  final int? reminderLeadMinutes;
  final String? googleEventId;
  final int createdBy;
  final EventRepeat? repeat;

  /// The last day it can happen on, or null when it goes on.
  final DateTime? repeatUntil;

  bool get isExported => googleEventId != null && googleEventId!.isNotEmpty;

  /// When it starts on its [n]th repeat, at the same time of the day. The 29th
  /// to 31st become the last day of a month that is too short. The server's
  /// web push follows the same rules (server/calendars/repeats.py).
  DateTime _startOf(int n) {
    final first = startAt.toLocal();
    DateTime on(int year, int month, int day) => DateTime(
        year, month, day, first.hour, first.minute, first.second);
    DateTime inMonth(int month) => on(first.year, month,
        min(first.day, DateTime(first.year, month + 1, 0).day));
    return switch (repeat) {
      null => first,
      EventRepeat.daily => on(first.year, first.month, first.day + n),
      EventRepeat.weekly => on(first.year, first.month, first.day + n * 7),
      EventRepeat.monthly => inMonth(first.month + n),
      EventRepeat.yearly => inMonth(first.month + n * 12),
    };
  }

  /// The times it happens that start from [from] on and before [to].
  Iterable<EventOccurrence> occurrences(DateTime from, DateTime to) sync* {
    final first = startAt.toLocal();
    final length = endAt?.difference(startAt);
    final days = from.difference(first).inDays;
    // Close before the first one that counts; a loop from the very first
    // would get longer every day.
    var n = max(
        0,
        switch (repeat) {
              null => 0,
              EventRepeat.daily => days,
              EventRepeat.weekly => days ~/ 7,
              EventRepeat.monthly => days ~/ 31,
              EventRepeat.yearly => days ~/ 366,
            } -
            1);
    for (;; n++) {
      final start = _startOf(n);
      if (!start.isBefore(to)) return;
      if (repeatUntil case final until?
          when start.isAfter(
              DateTime(until.year, until.month, until.day, 23, 59, 59))) {
        return;
      }
      if (!start.isBefore(from)) {
        yield EventOccurrence(
            event: this, start: start, end: length == null ? null : start.add(length));
      }
      if (repeat == null) return;
    }
  }

  factory CalendarEvent.fromJson(Map<String, dynamic> json) => CalendarEvent(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        title: json['title'] as String,
        startAt: DateTime.parse(json['start_at'] as String),
        endAt: json['end_at'] == null
            ? null
            : DateTime.parse(json['end_at'] as String),
        allDay: json['all_day'] as bool? ?? false,
        location: json['location'] as String?,
        isMajor: json['is_major'] as bool? ?? false,
        reminderLeadMinutes: json['reminder_lead_minutes'] as int?,
        googleEventId: json['google_event_id'] as String?,
        createdBy: json['created_by'] as int? ?? 0,
        repeat: EventRepeat.values.asNameMap()[json['repeat']],
        repeatUntil: json['repeat_until'] == null
            ? null
            : DateTime.parse(json['repeat_until'] as String),
      );
}

/// One time that an event happens. [start] and [end] are in local time.
class EventOccurrence {
  const EventOccurrence({required this.event, required this.start, this.end});

  final CalendarEvent event;
  final DateTime start;
  final DateTime? end;
}
