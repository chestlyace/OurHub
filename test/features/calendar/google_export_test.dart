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
}
