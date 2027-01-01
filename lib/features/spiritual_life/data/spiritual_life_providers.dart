import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/reminder_service.dart';
import '../../../shared/models/streak.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import '../domain/reading_plan.dart';
import 'spiritual_life_repository.dart';

final prayerPointsProvider =
    StateNotifierProvider<PrayerPointsNotifier, AsyncValue<List<PrayerPoint>>>(
  (ref) => PrayerPointsNotifier(ref),
);

/// Changes that fail to save throw, so that the screen can say so.
class PrayerPointsNotifier extends StateNotifier<AsyncValue<List<PrayerPoint>>> {
  PrayerPointsNotifier(this._ref) : super(const AsyncValue.loading()) {
    load();
  }
  final Ref _ref;
  SpiritualLifeRepository get _repo => _ref.read(spiritualLifeRepositoryProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      state = AsyncValue.data(await _repo.listPoints());
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> add(String title, {String? note}) async {
    final p = await _repo.createPoint(title: title, note: note);
    state = state.whenData((list) => [p, ...list]);
  }

  /// Sets or undoes your own tick.
  Future<void> toggle(PrayerPoint p) async {
    _replace(
        await _repo.updatePoint(p.id, PrayerPointUpdate(done: !p.mineDone)));
    _ref.invalidate(prayerStreakProvider);
  }

  Future<void> update(int id, {required String title, String? note}) async {
    _replace(await _repo.updatePoint(
      id,
      PrayerPointUpdate(title: title, note: note ?? ''),
    ));
  }

  Future<void> remove(int id) async {
    await _repo.deletePoint(id);
    state = state.whenData((list) => list.where((e) => e.id != id).toList());
    _ref.invalidate(prayerStreakProvider);
  }

  void _replace(PrayerPoint updated) {
    state = state.whenData((list) =>
        list.map((e) => e.id == updated.id ? updated : e).toList());
  }
}

final prayerSchedulesProvider =
    StateNotifierProvider<PrayerSchedulesNotifier, AsyncValue<List<PrayerSchedule>>>(
  (ref) => PrayerSchedulesNotifier(ref),
);

class PrayerSchedulesNotifier extends StateNotifier<AsyncValue<List<PrayerSchedule>>> {
  PrayerSchedulesNotifier(this._ref) : super(const AsyncValue.loading()) {
    load();
  }
  final Ref _ref;
  SpiritualLifeRepository get _repo => _ref.read(spiritualLifeRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final schedules = await _repo.listSchedules();
      state = AsyncValue.data(schedules);
      unawaited(_reminders.syncPrayerSchedules(schedules));
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<List<PrayerOccurrence>> occurrences(
          int scheduleId, DateTime from, DateTime to) =>
      _repo.listOccurrences(scheduleId, from, to);

  /// Sets or undoes your own tick.
  Future<PrayerOccurrence> toggle(
      int scheduleId, PrayerOccurrence occurrence) async {
    final updated = await _repo.setOccurrenceDone(
        scheduleId, occurrence.occurrenceDate, !occurrence.mineDone);
    _ref.invalidate(prayerStreakProvider);
    return updated;
  }

  Future<PrayerOccurrence> reschedule(
          int scheduleId, DateTime date, DateTime to) =>
      _repo.rescheduleOccurrence(scheduleId, date, to);

  Future<void> setReminder(PrayerSchedule s, bool enabled) async {
    final updated = await _repo.setScheduleReminder(s.id, enabled);
    state = state.whenData((list) =>
        list.map((e) => e.id == s.id ? updated : e).toList());
    unawaited(_reminders.scheduleForPrayerSchedule(updated));
  }

  Future<void> create({
    required String title,
    required List<int> weekdays,
    required String time,
  }) async {
    await _repo.createSchedule(title: title, weekdays: weekdays, time: time);
    await load();
  }

  Future<void> remove(int scheduleId) async {
    await _repo.deleteSchedule(scheduleId);
    unawaited(_reminders.cancelForPrayerSchedule(scheduleId));
    state = state.whenData(
        (list) => list.where((s) => s.id != scheduleId).toList());
    _ref.invalidate(prayerStreakProvider);
  }
}

final readingPlansProvider =
    StateNotifierProvider<ReadingPlansNotifier, AsyncValue<List<ReadingPlan>>>(
  (ref) => ReadingPlansNotifier(ref),
);

class ReadingPlansNotifier extends StateNotifier<AsyncValue<List<ReadingPlan>>> {
  ReadingPlansNotifier(this._ref) : super(const AsyncValue.loading()) {
    load();
  }
  final Ref _ref;
  SpiritualLifeRepository get _repo => _ref.read(spiritualLifeRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final plans = await _repo.listPlans();
      state = AsyncValue.data(plans);
      unawaited(_reminders.syncReadingPlans(plans));
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// The chapters of a plan. Also brings its progress in the list up to date.
  Future<List<ReadingChapter>> chapters(int planId) async {
    final result = await _repo.getPlan(planId);
    _replace(result.plan);
    return result.chapters;
  }

  Future<void> create({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    await _repo.createPlan(
      title: title,
      sourceType: sourceType,
      totalChapters: totalChapters,
      startDate: startDate,
      endDate: endDate,
    );
    await load();
  }

  Future<void> update(
    int planId, {
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    await _repo.updatePlan(
      planId,
      title: title,
      sourceType: sourceType,
      totalChapters: totalChapters,
      startDate: startDate,
      endDate: endDate,
    );
    await load();
  }

  Future<void> remove(int planId) async {
    await _repo.deletePlan(planId);
    unawaited(_reminders.cancelForReadingPlan(planId));
    state = state.whenData((list) => list.where((p) => p.id != planId).toList());
    _ref.invalidate(readingStreakProvider);
  }

  /// Sets or undoes your own tick.
  Future<void> toggleChapter(int planId, ReadingChapter chapter) async {
    await _repo.setChapterDone(planId, chapter.chapterNumber, !chapter.mineDone);
    _ref.invalidate(readingStreakProvider);
  }

  Future<ReadingChapter> rescheduleChapter(
          int planId, int chapterNumber, DateTime to) =>
      _repo.rescheduleChapter(planId, chapterNumber, to);

  Future<ReadingChapter> saveChapterNotes(
          int planId, int chapterNumber, String? notes) =>
      _repo.saveChapterNotes(planId, chapterNumber, notes);

  Future<void> setReminder(ReadingPlan p, bool enabled) async {
    final updated = await _repo.setPlanReminder(p.id, enabled);
    _replace(updated);
    unawaited(_reminders.scheduleForReadingPlan(updated));
  }

  void _replace(ReadingPlan updated) {
    state = state.whenData((list) =>
        list.map((e) => e.id == updated.id ? updated : e).toList());
  }
}

final readingStreakProvider = FutureProvider<Streak>((ref) async {
  final repo = ref.watch(spiritualLifeRepositoryProvider);
  return repo.getReadingStreak();
});

final prayerStreakProvider = FutureProvider<Streak>((ref) async {
  final repo = ref.watch(spiritualLifeRepositoryProvider);
  return repo.getPrayerStreak();
});
