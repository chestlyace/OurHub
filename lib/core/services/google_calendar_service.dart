import 'package:flutter/foundation.dart';
import 'package:extension_google_sign_in_as_googleapis_auth/extension_google_sign_in_as_googleapis_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/calendar/v3.dart' as gcal;

import '../../features/calendar/domain/calendar_event.dart';
import '../config/app_config.dart';

/// Google rejects an event that has both a date and a time. For all-day events
/// its end is the day after the last one.
gcal.Event toGoogleEvent(CalendarEvent event) {
  final start = event.startAt.toLocal();
  final end = event.endAt?.toLocal();
  final last = end ?? start;
  final location = event.location ?? '';
  return gcal.Event(
    summary: event.title,
    location: location.isEmpty ? null : location,
    start: event.allDay
        ? gcal.EventDateTime(date: DateTime(start.year, start.month, start.day))
        : gcal.EventDateTime(dateTime: start),
    end: event.allDay
        ? gcal.EventDateTime(
            date: DateTime(last.year, last.month, last.day + 1))
        : gcal.EventDateTime(
            dateTime: end ?? start.add(const Duration(hours: 1))),
  );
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
      final created =
          await gcal.CalendarApi(client).events.insert(toGoogleEvent(event), 'primary');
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
