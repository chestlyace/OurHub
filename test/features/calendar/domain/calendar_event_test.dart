import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';

void main() {
  group('ReminderLead.fromMinutes', () {
    test('maps known lead times', () {
      expect(ReminderLead.fromMinutes(0), ReminderLead.none);
      expect(ReminderLead.fromMinutes(30), ReminderLead.halfHour);
      expect(ReminderLead.fromMinutes(60), ReminderLead.oneHour);
      expect(ReminderLead.fromMinutes(1440), ReminderLead.oneDay);
      expect(ReminderLead.fromMinutes(10080), ReminderLead.oneWeek);
    });

    test('falls back to none for unknown values', () {
      expect(ReminderLead.fromMinutes(null), ReminderLead.none);
      expect(ReminderLead.fromMinutes(45), ReminderLead.none);
      expect(ReminderLead.fromMinutes(-5), ReminderLead.none);
    });
  });

  group('CalendarEvent.fromJson', () {
    test('parses a timed event with location and reminder', () {
      final event = CalendarEvent.fromJson({
        'id': 7,
        'couple_id': 1,
        'created_by': 2,
        'title': 'Flight to Lisbon',
        'start_at': '2026-09-01T08:30:00Z',
        'end_at': '2026-09-01T12:00:00Z',
        'all_day': false,
        'location': 'Airport',
        'is_major': true,
        'reminder_lead_minutes': 1440,
        'google_event_id': null,
      });

      expect(event.id, 7);
      expect(event.title, 'Flight to Lisbon');
      expect(event.startAt, DateTime.utc(2026, 9, 1, 8, 30));
      expect(event.endAt, DateTime.utc(2026, 9, 1, 12));
      expect(event.allDay, isFalse);
      expect(event.location, 'Airport');
      expect(event.isMajor, isTrue);
      expect(event.reminderLeadMinutes, 1440);
      expect(event.isExported, isFalse);
    });

    test('parses an all-day exported event with nullable fields', () {
      final event = CalendarEvent.fromJson({
        'id': 8,
        'couple_id': 1,
        'created_by': 3,
        'title': 'Wedding day',
        'start_at': '2027-05-22T00:00:00Z',
        'end_at': null,
        'all_day': true,
        'location': null,
        'is_major': true,
        'reminder_lead_minutes': null,
        'google_event_id': 'abc123',
      });

      expect(event.allDay, isTrue);
      expect(event.endAt, isNull);
      expect(event.location, isNull);
      expect(event.reminderLeadMinutes, isNull);
      expect(event.googleEventId, 'abc123');
      expect(event.isExported, isTrue);
      expect(
        event.startAt,
        DateTime.parse('2027-05-22T00:00:00Z'),
      );
    });
  });

  group('CalendarEvent.occurrences', () {
    List<DateTime> starts(EventRepeat? repeat, DateTime start,
            {DateTime? until, required DateTime from, required DateTime to}) =>
        [
          for (final occurrence in CalendarEvent(
            id: 1,
            coupleId: 1,
            title: 'Dinner',
            startAt: start.toUtc(),
            endAt: start.add(const Duration(hours: 2)).toUtc(),
            repeat: repeat,
            repeatUntil: until,
          ).occurrences(from, to))
            occurrence.start,
        ];

    test('once when it does not repeat', () {
      final start = DateTime(2027, 1, 8, 19);
      expect(
          starts(null, start,
              from: DateTime(2027, 1, 8), to: DateTime(2027, 1, 9)),
          [start]);
      expect(
          starts(null, start,
              from: DateTime(2027, 1, 9), to: DateTime(2028)),
          isEmpty);
    });

    test('weekly up to and including its last day', () {
      expect(
          starts(EventRepeat.weekly, DateTime(2027, 1, 1, 19),
              until: DateTime(2027, 1, 15),
              from: DateTime(2027, 1, 2),
              to: DateTime(2028)),
          [DateTime(2027, 1, 8, 19), DateTime(2027, 1, 15, 19)]);
    });

    test('years later it is still on the right days', () {
      expect(
          starts(EventRepeat.daily, DateTime(2020, 1, 1, 7),
              from: DateTime(2027, 1, 1), to: DateTime(2027, 1, 3)),
          [DateTime(2027, 1, 1, 7), DateTime(2027, 1, 2, 7)]);
      expect(
          starts(EventRepeat.monthly, DateTime(2010, 1, 31),
              from: DateTime(2027, 1, 1), to: DateTime(2027, 4, 1)),
          [DateTime(2027, 1, 31), DateTime(2027, 2, 28), DateTime(2027, 3, 31)]);
      expect(
          starts(EventRepeat.yearly, DateTime(2024, 2, 29),
              from: DateTime(2027, 1, 1), to: DateTime(2029, 1, 1)),
          [DateTime(2027, 2, 28), DateTime(2028, 2, 29)]);
    });

    test('each time is as long as the first', () {
      final event = CalendarEvent.fromJson({
        'id': 1,
        'couple_id': 1,
        'title': 'Gym',
        'start_at': '2027-01-01T08:00:00Z',
        'end_at': '2027-01-01T09:30:00Z',
        'repeat': 'daily',
        'repeat_until': '2027-01-03',
      });
      final all = event.occurrences(DateTime(2026), DateTime(2028)).toList();
      expect(all, hasLength(3));
      expect(all.last.end!.difference(all.last.start),
          const Duration(minutes: 90));
    });
  });
}
