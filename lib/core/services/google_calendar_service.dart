import 'package:flutter/foundation.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;

import '../../features/calendar/domain/calendar_event.dart';
import '../config/app_config.dart';
import 'device_time_zone.dart';

/// Google rejects an event that has both a date and a time. For all-day events
/// its end is the day after the last one. One that repeats at a time also needs
/// a [timeZone], so that it keeps its time when summer time begins or ends.
gcal.Event toGoogleEvent(CalendarEvent event, {String? timeZone}) {
  final start = event.startAt.toLocal();
  final end = event.endAt?.toLocal();
  final last = end ?? start;
  final location = event.location ?? '';
  gcal.EventDateTime at(DateTime time) => gcal.EventDateTime(
      dateTime: time, timeZone: event.repeat == null ? null : timeZone);
  return gcal.Event(
    summary: event.title,
    location: location.isEmpty ? null : location,
    start: event.allDay
        ? gcal.EventDateTime(date: DateTime(start.year, start.month, start.day))
        : at(start),
    end: event.allDay
        ? gcal.EventDateTime(
            date: DateTime(last.year, last.month, last.day + 1))
        : at(end ?? start.add(const Duration(hours: 1))),
    recurrence: event.repeat == null ? null : [_rule(event)],
  );
}

/// The same days as [CalendarEvent.occurrences]: Google would skip the months
/// that are too short for the 29th to 31st.
String _rule(CalendarEvent event) {
  final start = event.startAt.toLocal();
  final lastOf = [for (var day = 28; day <= start.day; day++) day].join(',');
  final orLastDay = ';BYMONTHDAY=$lastOf;BYSETPOS=-1';
  final rule = switch (event.repeat!) {
    EventRepeat.daily => 'FREQ=DAILY',
    EventRepeat.weekly => 'FREQ=WEEKLY',
    EventRepeat.monthly => 'FREQ=MONTHLY${start.day > 28 ? orLastDay : ''}',
    EventRepeat.yearly => 'FREQ=YEARLY'
        '${start.month == 2 && start.day == 29 ? ';BYMONTH=2$orLastDay' : ''}',
  };
  return 'RRULE:$rule${_until(event)}';
}

String _until(CalendarEvent event) {
  final until = event.repeatUntil;
  if (until == null) return '';
  String digits(DateTime time) =>
      time.toIso8601String().split('.').first.replaceAll(RegExp('[-:]'), '');
  if (event.allDay) return ';UNTIL=${digits(until).split('T').first}';
  final end = DateTime(until.year, until.month, until.day, 23, 59, 59);
  return ';UNTIL=${digits(end.toUtc())}Z';
}

/// One-way export of OurHub events into the user's primary Google Calendar.
/// Deliberately no two-way sync: we only insert and remember the remote id.
class GoogleCalendarService {
  /// Browsers need their own OAuth client ID; phones read theirs from the
  /// platform project.
  bool get available => !kIsWeb || AppConfig.googleWebClientId.isNotEmpty;

  late final GoogleSignIn _signIn = GoogleSignIn(
    clientId: kIsWeb ? AppConfig.googleWebClientId : null,
    scopes: [gcal.CalendarApi.calendarEventsScope],
  );

  /// Signs in (showing the account picker when needed) and inserts [event]
  /// into the primary calendar. Returns the created Google event id.
  Future<String> exportEvent(CalendarEvent event) async {
    final account = await _signIn.signIn();
    if (account == null) {
      throw const GoogleExportCancelledException();
    }

    final client = await _signIn.authenticatedClient();
    if (client == null) {
      throw GoogleExportException('Google sign-in did not yield an auth client');
    }

    try {
      final created = await gcal.CalendarApi(client).events.insert(
          toGoogleEvent(event, timeZone: deviceTimeZone() ?? 'UTC'), 'primary');
      return created.id!;
    } finally {
      client.close();
    }
  }
}

final googleCalendarServiceProvider = Provider<GoogleCalendarService>((ref) {
  return GoogleCalendarService();
});

class GoogleExportException implements Exception {
  const GoogleExportException(this.message);

  final String message;

  @override
  String toString() => message;
}

class GoogleExportCancelledException extends GoogleExportException {
  const GoogleExportCancelledException() : super('Export cancelled');
}
