import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../shared/models/streak.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import '../domain/reading_plan.dart';

class SpiritualLifeRepository {
  SpiritualLifeRepository(this._dio);
  final Dio _dio;

  // ---- Prayer points ----
  Future<List<PrayerPoint>> listPoints() async {
    final resp = await _dio.get('/prayer/points');
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['points'] as List)
        .map((e) => PrayerPoint.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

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
  Future<List<PrayerSchedule>> listSchedules() async {
    final resp = await _dio.get('/prayer/schedules');
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['schedules'] as List)
        .map((e) => PrayerSchedule.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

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

  Future<List<PrayerOccurrence>> listOccurrences(
      int scheduleId, DateTime from, DateTime to) async {
    final resp = await _dio.get('/prayer/schedules/$scheduleId/occurrences',
        queryParameters: {
          'from': _date(from),
          'to': _date(to),
        });
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['occurrences'] as List)
        .map((e) => PrayerOccurrence.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> deleteSchedule(int scheduleId) async {
    await _dio.delete('/prayer/schedules/$scheduleId');
  }

  Future<PrayerOccurrence> setOccurrenceDone(
      int scheduleId, DateTime date, bool done) async {
    final path =
        '/prayer/schedules/$scheduleId/occurrences/${_date(date)}/confirm';
    final resp = await (done ? _dio.post(path) : _dio.delete(path));
    return PrayerOccurrence.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerOccurrence> rescheduleOccurrence(
      int scheduleId, DateTime date, DateTime to) async {
    final resp = await _dio.post(
        '/prayer/schedules/$scheduleId/occurrences/${_date(date)}/reschedule',
        data: {'to': to.toUtc().toIso8601String()});
    return PrayerOccurrence.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<PrayerSchedule> setScheduleReminder(int scheduleId, bool enabled) async {
    final resp = await _dio
        .post('/prayer/schedules/$scheduleId/reminder', data: {'enabled': enabled});
    return PrayerSchedule.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  // ---- Reading plans ----
  Future<List<ReadingPlan>> listPlans() async {
    final resp = await _dio.get('/reading/plans');
    final data = Map<String, dynamic>.from(resp.data as Map);
    return (data['plans'] as List)
        .map((e) => ReadingPlan.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<ReadingPlan> createPlan({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final resp = await _dio.post('/reading/plans', data: {
      'title': title,
      'source_type': sourceType,
      'total_chapters': totalChapters,
      'start_date': _date(startDate),
      'end_date': _date(endDate),
    });
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<ReadingPlan> updatePlan(
    int planId, {
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    final resp = await _dio.patch('/reading/plans/$planId', data: {
      'title': title,
      'source_type': sourceType,
      'total_chapters': totalChapters,
      'start_date': _date(startDate),
      'end_date': _date(endDate),
    });
    return ReadingPlan.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  Future<void> deletePlan(int planId) async {
    await _dio.delete('/reading/plans/$planId');
  }

  Future<({ReadingPlan plan, List<ReadingChapter> chapters})> getPlan(
      int planId) async {
    final resp = await _dio.get('/reading/plans/$planId');
    final data = Map<String, dynamic>.from(resp.data as Map);
    final plan = ReadingPlan.fromJson(data);
    final chapters = (data['chapters'] as List)
        .map((c) => ReadingChapter.fromJson(Map<String, dynamic>.from(c as Map)))
        .toList();
    return (plan: plan, chapters: chapters);
  }

  Future<void> setChapterDone(int planId, int chapterNumber, bool done) async {
    final path = '/reading/plans/$planId/chapters/$chapterNumber/confirm';
    await (done ? _dio.post(path) : _dio.delete(path));
  }

  Future<ReadingChapter> rescheduleChapter(
      int planId, int chapterNumber, DateTime to) async {
    final resp = await _dio.post(
        '/reading/plans/$planId/chapters/$chapterNumber/reschedule',
        data: {'to': _date(to)});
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
      if (month != null) 'month': month,
      if (year != null) 'year': year,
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
      if (month != null) 'month': month,
      if (year != null) 'year': year,
    });
    return StreakCalendar.fromJson(Map<String, dynamic>.from(resp.data as Map));
  }

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

final spiritualLifeRepositoryProvider = Provider<SpiritualLifeRepository>((ref) {
  return SpiritualLifeRepository(ref.watch(apiClientProvider));
});
