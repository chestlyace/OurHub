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
    try {
      final p = await _repo.createPoint(title: title, note: note);
      state = state.whenData((list) => [p, ...list]);
    } catch (_) {}
  }

  Future<void> toggle(PrayerPoint p) async {
    try {
      final updated = await _repo.updatePoint(p.id, PrayerPointUpdate(done: true));
      state = state.whenData((list) =>
          list.map((e) => e.id == p.id ? updated : e).toList());
    } catch (_) {
      await load();
    }
  }

  Future<void> toggleA(PrayerPoint p) async {
    try {
      final updated = await _repo.updatePoint(
          p.id, const PrayerPointUpdate(done: true));
      state = state.whenData((list) =>
          list.map((e) => e.id == p.id ? updated : e).toList());
    } catch (_) {
      await load();
    }
  }

  Future<void> toggleB(PrayerPoint p) async {
    try {
      final updated = await _repo.updatePoint(
          p.id, const PrayerPointUpdate(done: true));
      state = state.whenData((list) =>
          list.map((e) => e.id == p.id ? updated : e).toList());
    } catch (_) {
      await load();
    }
  }

  Future<void> update(int id, {required String title, String? note}) async {
    try {
      final updated = await _repo.updatePoint(
        id,
        PrayerPointUpdate(title: title, note: note ?? ''),
      );
      state = state.whenData((list) =>
          list.map((e) => e.id == id ? updated : e).toList());
    } catch (_) {}
  }

  Future<void> remove(int id) async {
    state = state.whenData((list) => list.where((e) => e.id != id).toList());
    try {
      await _repo.deletePoint(id);
    } catch (_) {}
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
      for (final s in schedules.where((s) => s.reminderEnabled)) {
        unawaited(_reminders.scheduleForPrayerSchedule(s));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<List<PrayerOccurrence>> occurrences(
          int scheduleId, DateTime from, DateTime to) =>
      _repo.listOccurrences(scheduleId, from, to);

  Future<PrayerOccurrence> confirm(int scheduleId, String date) async {
    final occ = await _repo.confirmOccurrence(scheduleId, date);
    return occ;
  }

  Future<PrayerOccurrence> reschedule(int scheduleId, String date, DateTime to) async =>
      _repo.rescheduleOccurrence(scheduleId, date, to);

  Future<void> setReminder(PrayerSchedule s, bool enabled) async {
    final updated = await _repo.setScheduleReminder(s.id, enabled);
    state = state.whenData((list) =>
        list.map((e) => e.id == s.id ? updated : e).toList());
    if (enabled) {
      unawaited(_reminders.scheduleForPrayerSchedule(updated));
    } else {
      unawaited(_reminders.cancelForPrayerSchedule(updated.id));
    }
  }

  Future<void> create({
    required String title,
    required List<int> weekdays,
    required String time,
  }) async {
    try {
      await _repo.createSchedule(title: title, weekdays: weekdays, time: time);
      await load();
    } catch (_) {}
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
      for (final p in plans.where((p) => p.reminderEnabled)) {
        unawaited(_reminders.scheduleForReadingPlan(p));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<({ReadingPlan plan, List<ReadingChapter> chapters})> getPlan(int id) =>
      _repo.getPlan(id);

  Future<void> create({
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      await _repo.createPlan(
        title: title,
        sourceType: sourceType,
        totalChapters: totalChapters,
        startDate: startDate,
        endDate: endDate,
      );
      await load();
    } catch (_) {}
  }

  Future<void> update(
    int planId, {
    required String title,
    required String sourceType,
    required int totalChapters,
    required DateTime startDate,
    required DateTime endDate,
  }) async {
    try {
      await _repo.updatePlan(
        planId,
        title: title,
        sourceType: sourceType,
        totalChapters: totalChapters,
        startDate: startDate,
        endDate: endDate,
      );
      await load();
    } catch (_) {}
  }

  Future<void> remove(int planId) async {
    state = state.whenData((list) => list.where((p) => p.id != planId).toList());
    try {
      await _repo.deletePlan(planId);
      await _reminders.cancelForReadingPlan(planId);
    } catch (_) {}
  }

  Future<ReadingChapter> confirmChapter(int planId, int chapterNumber) async =>
      _repo.confirmChapter(planId, chapterNumber);

  Future<ReadingChapter> rescheduleChapter(
          int planId, int chapterNumber, DateTime to) async =>
      _repo.rescheduleChapter(planId, chapterNumber, to);

  Future<ReadingChapter> saveChapterNotes(
          int planId, int chapterNumber, String? notes) async =>
      _repo.saveChapterNotes(planId, chapterNumber, notes);

  Future<void> setReminder(ReadingPlan p, bool enabled) async {
    final updated = await _repo.setPlanReminder(p.id, enabled);
    state = state.whenData((list) =>
        list.map((e) => e.id == p.id ? updated : e).toList());
    if (enabled) {
      unawaited(_reminders.scheduleForReadingPlan(updated));
    } else {
      unawaited(_reminders.cancelForReadingPlan(updated.id));
    }
  }
}

// ---- Reading streaks ----

final readingStreakProvider = FutureProvider<Streak>((ref) async {
  final repo = ref.watch(spiritualLifeRepositoryProvider);
  return repo.getReadingStreak();
});

final readingStreakCalendarProvider =
    FutureProvider.family<StreakCalendar, ({int? month, int? year})>(
        (ref, params) async {
  final repo = ref.watch(spiritualLifeRepositoryProvider);
  return repo.getReadingStreakCalendar(month: params.month, year: params.year);
});

// ---- Prayer streaks ----

final prayerStreakProvider = FutureProvider<Streak>((ref) async {
  final repo = ref.watch(spiritualLifeRepositoryProvider);
  return repo.getPrayerStreak();
});

final prayerStreakCalendarProvider =
    FutureProvider.family<StreakCalendar, ({int? month, int? year})>(
        (ref, params) async {
  final repo = ref.watch(spiritualLifeRepositoryProvider);
  return repo.getPrayerStreakCalendar(month: params.month, year: params.year);
});
