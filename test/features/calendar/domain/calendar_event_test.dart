import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';

CalendarEvent _event({
  int id = 1,
  required DateTime startAt,
  DateTime? endAt,
  bool allDay = false,
  bool isMajor = false,
  int? reminderLeadMinutes,
  String? googleEventId,
}) {
  return CalendarEvent(
    id: id,
    coupleId: 1,
    createdBy: 2,
    title: 'Anniversary dinner',
    startAt: startAt,
    endAt: endAt,
    allDay: allDay,
    location: null,
    isMajor: isMajor,
    reminderLeadMinutes: reminderLeadMinutes,
    googleEventId: googleEventId,
  );
}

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

  group('CalendarEvent.reminderFireAt', () {
    final start = DateTime(2026, 8, 24, 18, 30);

    test('returns null when no reminder is set', () {
      expect(_event(startAt: start).reminderFireAt, isNull);
    });

    test('subtracts the lead time from the start', () {
      expect(
        _event(startAt: start, reminderLeadMinutes: 30).reminderFireAt,
        DateTime(2026, 8, 24, 18),
      );
      expect(
        _event(startAt: start, reminderLeadMinutes: 1440).reminderFireAt,
        DateTime(2026, 8, 23, 18, 30),
      );
      expect(
        _event(startAt: start, reminderLeadMinutes: 10080).reminderFireAt,
        DateTime(2026, 8, 17, 18, 30),
      );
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

  group('CalendarEvent.copyWith', () {
    test('overrides provided fields only', () {
      final original = _event(startAt: DateTime(2026, 9, 1, 9));
      final updated = original.copyWith(title: 'Renamed');

      expect(updated.id, original.id);
      expect(updated.title, 'Renamed');
      expect(updated.startAt, original.startAt);
      expect(updated.allDay, isFalse);
    });

    test('clears nullable fields via clear flags', () {
      final original = _event(
        startAt: DateTime(2026, 9, 1, 9),
        reminderLeadMinutes: 60,
      );
      final cleared = original.copyWith(clearLocation: true);

      expect(cleared.reminderLeadMinutes, 60);
      expect(cleared.location, isNull);
    });
  });
}
