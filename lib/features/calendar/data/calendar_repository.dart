import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/calendar_event.dart';

class CalendarRepository {
  CalendarRepository(this._dio);

  final Dio _dio;

  /// All events for the couple, ordered by start time.
  Future<List<CalendarEvent>> listEvents() async {
    final response = await _dio.get('/calendar');
    final data = Map<String, dynamic>.from(response.data as Map);
    return (data['events'] as List)
        .map((e) => CalendarEvent.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<CalendarEvent> createEvent({
    required String title,
    required DateTime startAt,
    DateTime? endAt,
    bool allDay = false,
    String? location,
    bool isMajor = false,
    int? reminderLeadMinutes,
  }) async {
    final response = await _dio.post(
      '/calendar',
      data: {
        'title': title,
        'start_at': startAt.toUtc().toIso8601String(),
        if (endAt != null) 'end_at': endAt.toUtc().toIso8601String(),
        'all_day': allDay,
        if (location != null && location.isNotEmpty) 'location': location,
        'is_major': isMajor,
        'reminder_lead_minutes': reminderLeadMinutes,
      },
    );
    return CalendarEvent.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<CalendarEvent> updateEvent(
    int eventId, {
    String? title,
    DateTime? startAt,
    DateTime? endAt,
    bool clearEndAt = false,
    bool? allDay,
    String? location,
    bool clearLocation = false,
    bool? isMajor,
    int? reminderLeadMinutes,
    bool clearReminder = false,
  }) async {
    final response = await _dio.patch(
      '/calendar/$eventId',
      data: {
        if (title != null) 'title': title,
        if (startAt != null) 'start_at': startAt.toUtc().toIso8601String(),
        if (endAt != null || clearEndAt)
          'end_at': endAt == null ? null : endAt.toUtc().toIso8601String(),
        if (allDay != null) 'all_day': allDay,
        if (location != null || clearLocation) 'location': location,
        if (isMajor != null) 'is_major': isMajor,
        if (reminderLeadMinutes != null || clearReminder)
          'reminder_lead_minutes': reminderLeadMinutes,
      },
    );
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
