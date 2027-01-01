import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/services/google_calendar_service.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';

void main() {
  CalendarEvent event({required bool allDay}) => CalendarEvent(
        id: 1,
        coupleId: 1,
        title: 'Trip',
        startAt: DateTime(2027, 1, 31, allDay ? 0 : 9).toUtc(),
        allDay: allDay,
      );

  test('all-day events send dates only, ending the next day', () {
    final json = toGoogleEvent(event(allDay: true));
    expect(json.start!.toJson(), {'date': '2027-01-31'});
    expect(json.end!.toJson(), {'date': '2027-02-01'});
  });

  test('timed events send moments only, an hour long by default', () {
    final json = toGoogleEvent(event(allDay: false));
    expect(json.start!.toJson().keys, ['dateTime']);
    expect(json.end!.dateTime!.difference(json.start!.dateTime!),
        const Duration(hours: 1));
  });

  group('an event that repeats', () {
    String rule(EventRepeat repeat, DateTime start,
            {DateTime? until, bool allDay = true}) =>
        toGoogleEvent(CalendarEvent(
          id: 1,
          coupleId: 1,
          title: 'Trip',
          startAt: start.toUtc(),
          allDay: allDay,
          repeat: repeat,
          repeatUntil: until,
        )).recurrence!.single;

    test('has a rule', () {
      final start = DateTime(2027, 1, 20);
      expect([for (final repeat in EventRepeat.values) rule(repeat, start)], [
        'RRULE:FREQ=DAILY',
        'RRULE:FREQ=WEEKLY',
        'RRULE:FREQ=MONTHLY',
        'RRULE:FREQ=YEARLY',
      ]);
    });

    test('from the 29th on falls on the last day of shorter months', () {
      String monthly(int day) =>
          rule(EventRepeat.monthly, DateTime(2027, 1, day));
      expect(monthly(28), 'RRULE:FREQ=MONTHLY');
      expect(monthly(29),
          'RRULE:FREQ=MONTHLY;BYMONTHDAY=28,29;BYSETPOS=-1');
      expect(monthly(30),
          'RRULE:FREQ=MONTHLY;BYMONTHDAY=28,29,30;BYSETPOS=-1');
      expect(monthly(31),
          'RRULE:FREQ=MONTHLY;BYMONTHDAY=28,29,30,31;BYSETPOS=-1');
      expect(rule(EventRepeat.yearly, DateTime(2028, 2, 29)),
          'RRULE:FREQ=YEARLY;BYMONTH=2;BYMONTHDAY=28,29;BYSETPOS=-1');
      expect(rule(EventRepeat.yearly, DateTime(2027, 1, 31)),
          'RRULE:FREQ=YEARLY');
    });

    test('ends after its last day', () {
      final until = DateTime(2027, 3, 5);
      expect(rule(EventRepeat.weekly, DateTime(2027, 1, 1), until: until),
          'RRULE:FREQ=WEEKLY;UNTIL=20270305');
      final end = DateTime(2027, 3, 5, 23, 59, 59).toUtc();
      final timed = rule(EventRepeat.weekly, DateTime(2027, 1, 1, 9),
          until: until, allDay: false);
      expect(timed, matches(r';UNTIL=\d{8}T\d{6}Z$'));
      expect(DateTime.parse(timed.split('UNTIL=').last), end);
    });

    test('names its time zone only when it has a time', () {
      Map<String, dynamic> start({EventRepeat? repeat, bool allDay = false}) =>
          toGoogleEvent(
            CalendarEvent(
              id: 1,
              coupleId: 1,
              title: 'Trip',
              startAt: DateTime(2027, 1, 20).toUtc(),
              allDay: allDay,
              repeat: repeat,
            ),
            timeZone: 'Africa/Lagos',
          ).start!.toJson();
      expect(start(repeat: EventRepeat.daily)['timeZone'], 'Africa/Lagos');
      expect(start().keys, ['dateTime']);
      expect(start(repeat: EventRepeat.daily, allDay: true).keys, ['date']);
    });
  });
}
