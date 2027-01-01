import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../shared/dates.dart';
import '../../../shared/models/streak.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import '../domain/reading_plan.dart';

/// What the form of a reading plan sends.
class ReadingPlanDraft {
  const ReadingPlanDraft({
    required this.title,
    required this.sourceType,
    required this.totalChapters,
    required this.startDate,
    required this.endDate,
    this.firstChapter,
  });

  final String title;
  final String sourceType;
  final int totalChapters;
  final DateTime startDate;
  final DateTime endDate;
  final int? firstChapter;

  Map<String, dynamic> toJson() => {
        'title': title,
        'source_type': sourceType,
        'total_chapters': totalChapters,
        'start_date': isoDay(startDate),
        'end_date': isoDay(endDate),
        'first_chapter': firstChapter,
      };
}

class SpiritualLifeRepository {
  SpiritualLifeRepository(this._dio);
  final Dio _dio;

  // ---- Prayer points ----
  Future<PrayerPoint> createPoint({required String title, String? note}) async {
    final resp = await _dio.post('/prayer/points',
        data: {'title': title, if (note != null && note.isNotEmpty) 'note': note});
    return PrayerPoint.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerPoint> updatePoint(int id, PrayerPointUpdate u) async {
    final resp = await _dio.patch('/prayer/points/$id', data: u.toJson());
    return PrayerPoint.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<void> deletePoint(int id) async {
    await _dio.delete('/prayer/points/$id');
  }

  // ---- Prayer schedules ----
  Future<PrayerSchedule> createSchedule({
    required String title,
    required List<int> weekdays,
    required String time,
    int graceMinutes = 60,
  }) async {
    final resp = await _dio.post('/prayer/schedules', data: {
      'title': title,
      'weekdays': weekdays,
      'time': time,
      'grace_minutes': graceMinutes,
    });
    return PrayerSchedule.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerSchedule> updateSchedule(
    int scheduleId, {
    required String title,
    required List<int> weekdays,
    required String time,
  }) async {
    final resp = await _dio.patch('/prayer/schedules/$scheduleId',
        data: {'title': title, 'weekdays': weekdays, 'time': time});
    return PrayerSchedule.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<void> deleteSchedule(int scheduleId) async {
    await _dio.delete('/prayer/schedules/$scheduleId');
  }

  Future<PrayerOccurrence> setOccurrenceDone(
      int scheduleId, DateTime date, bool done) async {
    final path =
        '/prayer/schedules/$scheduleId/occurrences/${isoDay(date)}/confirm';
    final resp = await (done ? _dio.post(path) : _dio.delete(path));
    return PrayerOccurrence.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerOccurrence> rescheduleOccurrence(
      int scheduleId, DateTime date, DateTime to) async {
    final resp = await _dio.post(
        '/prayer/schedules/$scheduleId/occurrences/${isoDay(date)}/reschedule',
        data: {'to': to.toUtc().toIso8601String()});
    return PrayerOccurrence.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerSchedule> setScheduleReminder(int scheduleId, bool enabled) async {
    final resp = await _dio
        .post('/prayer/schedules/$scheduleId/reminder', data: {'enabled': enabled});
    return PrayerSchedule.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  // ---- Reading plans ----
  Future<ReadingPlan> createPlan(ReadingPlanDraft draft) async {
    final resp = await _dio.post('/reading/plans', data: draft.toJson());
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<ReadingPlan> updatePlan(int planId, ReadingPlanDraft draft) async {
    final resp =
        await _dio.patch('/reading/plans/$planId', data: draft.toJson());
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<void> deletePlan(int planId) async {
    await _dio.delete('/reading/plans/$planId');
  }

  Future<void> setChapterDone(int planId, int chapterNumber, bool done) async {
    final path = '/reading/plans/$planId/chapters/$chapterNumber/confirm';
    await (done ? _dio.post(path) : _dio.delete(path));
  }

  Future<ReadingChapter> rescheduleChapter(
      int planId, int chapterNumber, DateTime to) async {
    final resp = await _dio.post(
        '/reading/plans/$planId/chapters/$chapterNumber/reschedule',
        data: {'to': isoDay(to)});
    return ReadingChapter.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<ReadingChapter> saveChapterNotes(
      int planId, int chapterNumber, String? notes) async {
    final resp = await _dio.put(
        '/reading/plans/$planId/chapters/$chapterNumber/notes',
        data: {'notes': notes});
    return ReadingChapter.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<ReadingPlan> setPlanReminder(int planId, bool enabled) async {
    final resp = await _dio
        .post('/reading/plans/$planId/reminder', data: {'enabled': enabled});
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  // ---- Reading streaks ----
  Future<Streak> getReadingStreak() async {
    final resp = await _dio.get('/reading/streak');
    return Streak.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<StreakCalendar> getReadingStreakCalendar({int? month, int? year}) async {
    final resp = await _dio.get('/reading/streak/calendar', queryParameters: {
      'month': ?month,
      'year': ?year,
    });
    return StreakCalendar.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  // ---- Prayer streaks ----
  Future<Streak> getPrayerStreak() async {
    final resp = await _dio.get('/prayer/streak');
    return Streak.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<StreakCalendar> getPrayerStreakCalendar({int? month, int? year}) async {
    final resp = await _dio.get('/prayer/streak/calendar', queryParameters: {
      'month': ?month,
      'year': ?year,
    });
    return StreakCalendar.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

}

final spiritualLifeRepositoryProvider = Provider<SpiritualLifeRepository>((ref) {
  return SpiritualLifeRepository(ref.watch(apiClientProvider));
});
