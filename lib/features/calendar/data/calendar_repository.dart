import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../shared/dates.dart';
import '../domain/calendar_event.dart';

/// What the form sends. What is null is cleared.
class EventDraft {
  const EventDraft({
    required this.title,
    required this.startAt,
    this.endAt,
    this.allDay = false,
    this.location,
    this.isMajor = false,
    this.reminderLeadMinutes,
    this.repeat,
    this.repeatUntil,
  });

  final String title;
  final DateTime startAt;
  final DateTime? endAt;
  final bool allDay;
  final String? location;
  final bool isMajor;
  final int? reminderLeadMinutes;
  final EventRepeat? repeat;
  final DateTime? repeatUntil;

  Map<String, dynamic> toJson() => {
        'title': title,
        'start_at': startAt.toUtc().toIso8601String(),
        'end_at': endAt?.toUtc().toIso8601String(),
        'all_day': allDay,
        'location': location,
        'is_major': isMajor,
        'reminder_lead_minutes': reminderLeadMinutes,
        'repeat': repeat?.name,
        'repeat_until': repeatUntil == null ? null : isoDay(repeatUntil!),
      };
}

class CalendarRepository {
  CalendarRepository(this._dio);

  final Dio _dio;

  Future<CalendarEvent> createEvent(EventDraft draft) async {
    final response = await _dio.post('/calendar', data: draft.toJson());
    return CalendarEvent.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<CalendarEvent> updateEvent(int eventId, EventDraft draft) async {
    final response =
        await _dio.patch('/calendar/$eventId', data: draft.toJson());
    return CalendarEvent.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> deleteEvent(int eventId) async {
    await _dio.delete('/calendar/$eventId');
  }

  /// Persists the Google Calendar event id created by a device-side export.
  Future<CalendarEvent> markGoogleExported(int eventId, String googleEventId) async {
    final response = await _dio.post(
      '/calendar/$eventId/google-exported',
      data: {'google_event_id': googleEventId},
    );
    return CalendarEvent.fromJson(Map<String, dynamic>.from(response.data as Map));
  }
}

final calendarRepositoryProvider = Provider<CalendarRepository>((ref) {
  return CalendarRepository(ref.watch(apiClientProvider));
});
