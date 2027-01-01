import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/live_changes.dart';
import '../../../core/providers/live_notifier.dart';
import '../../../core/services/reminder_service.dart';
import '../../../shared/dates.dart';
import '../../../shared/models/streak.dart';
import '../domain/prayer_point.dart';
import '../domain/prayer_schedule.dart';
import '../domain/reading_plan.dart';
import 'spiritual_life_repository.dart';

final prayerPointsProvider =
    StateNotifierProvider<PrayerPointsNotifier, AsyncValue<List<PrayerPoint>>>(
        PrayerPointsNotifier.new);

class PrayerPointsNotifier extends LiveNotifier<List<PrayerPoint>> {
  PrayerPointsNotifier(super.ref)
      : super(path: '/prayer/points', area: LiveArea.prayer);

  SpiritualLifeRepository get _repo => ref.read(spiritualLifeRepositoryProvider);

  @override
  List<PrayerPoint> parse(Json json) => [
        for (final point in json['points'] as List)
          PrayerPoint.fromJson(point as Json)
      ];

  static List<PrayerPoint> _replace(List<PrayerPoint> points, int id,
          PrayerPoint Function(PrayerPoint point) change) =>
      [for (final point in points) point.id == id ? change(point) : point];

  Future<void> add(String title, {String? note}) => change<PrayerPoint>(
        send: () => _repo.createPoint(title: title, note: note),
        then: (points, saved) => [saved, ...points],
      );

  Future<void> update(int id, {required String title, String? note}) => change<PrayerPoint>(
        send: () => _repo.updatePoint(
            id, PrayerPointUpdate(title: title, note: note ?? '')),
        then: (points, saved) => _replace(points, id, (_) => saved),
      );

  /// Sets or undoes your own tick for today.
  Future<void> toggle(PrayerPoint point) {
    final done = !point.mineDone;
    return change<PrayerPoint>(
      now: (points) => _replace(points, point.id, (p) => p.withMine(done)),
      send: () => _repo.updatePoint(point.id, PrayerPointUpdate(done: done)),
      then: (points, saved) => _replace(points, point.id, (_) => saved),
    );
  }

  Future<void> setAnswered(PrayerPoint point, bool answered) => change<PrayerPoint>(
        now: (points) =>
            _replace(points, point.id, (p) => p.withAnswered(answered)),
        send: () =>
            _repo.updatePoint(point.id, PrayerPointUpdate(answered: answered)),
        then: (points, saved) => _replace(points, point.id, (_) => saved),
      );

  Future<void> remove(int id) => change(
        now: (points) => [
          for (final point in points)
            if (point.id != id) point,
        ],
        send: () => _repo.deletePoint(id),
      );
}

final prayerSchedulesProvider = StateNotifierProvider<PrayerSchedulesNotifier,
    AsyncValue<List<PrayerSchedule>>>(PrayerSchedulesNotifier.new);

class PrayerSchedulesNotifier extends LiveNotifier<List<PrayerSchedule>> {
  PrayerSchedulesNotifier(super.ref)
      : super(path: '/prayer/schedules', area: LiveArea.prayer);

  SpiritualLifeRepository get _repo => ref.read(spiritualLifeRepositoryProvider);

  @override
  List<PrayerSchedule> parse(Json json) => [
        for (final schedule in json['schedules'] as List)
          PrayerSchedule.fromJson(schedule as Json)
      ];

  @override
  void onConfirmed(List<PrayerSchedule> value) =>
      unawaited(ref.read(reminderServiceProvider).syncPrayerSchedules(value));

  /// Without an [id] it is a new schedule.
  Future<void> save(
    int? id, {
    required String title,
    required List<int> weekdays,
    required String time,
  }) async {
    await change<PrayerSchedule>(
      send: () => id == null
          ? _repo.createSchedule(title: title, weekdays: weekdays, time: time)
          : _repo.updateSchedule(id,
              title: title, weekdays: weekdays, time: time),
      then: (schedules, saved) => id == null
          ? [...schedules, saved]
          : [for (final s in schedules) s.id == id ? saved : s],
    );
    final occurrences = id == null ? null : prayerOccurrencesProvider(id);
    if (occurrences != null && ref.exists(occurrences)) {
      unawaited(ref.read(occurrences.notifier).load());
    }
  }

  Future<void> setReminder(PrayerSchedule schedule, bool enabled) => change(
        now: (schedules) => [
          for (final s in schedules)
            s.id == schedule.id ? s.withReminder(enabled) : s,
        ],
        send: () => _repo.setScheduleReminder(schedule.id, enabled),
      );

  Future<void> remove(int id) async {
    await change(
      now: (schedules) => [
        for (final s in schedules)
          if (s.id != id) s,
      ],
      send: () => _repo.deleteSchedule(id),
    );
    ref.invalidate(prayerStreakProvider);
  }
}

/// The prayer times of a schedule, from a week ago to three weeks from now.
final prayerOccurrencesProvider = StateNotifierProvider.autoDispose.family<
    PrayerOccurrencesNotifier,
    AsyncValue<List<PrayerOccurrence>>,
    int>(PrayerOccurrencesNotifier.new);

class PrayerOccurrencesNotifier extends LiveNotifier<List<PrayerOccurrence>> {
  PrayerOccurrencesNotifier(super.ref, this.scheduleId)
      : super(
            path: '/prayer/schedules/$scheduleId/occurrences',
            area: LiveArea.prayer);

  final int scheduleId;

  SpiritualLifeRepository get _repo => ref.read(spiritualLifeRepositoryProvider);

  @override
  Json get query {
    final now = DateTime.now();
    return {
      'from': isoDay(DateTime(now.year, now.month, now.day - 7)),
      'to': isoDay(DateTime(now.year, now.month, now.day + 21)),
    };
  }

  @override
  List<PrayerOccurrence> parse(Json json) => [
        for (final occurrence in json['occurrences'] as List)
          PrayerOccurrence.fromJson(occurrence as Json)
      ];

  static List<PrayerOccurrence> _replace(
          List<PrayerOccurrence> all,
          PrayerOccurrence which,
          PrayerOccurrence Function(PrayerOccurrence occurrence) change) =>
      [
        for (final o in all)
          o.occurrenceDate == which.occurrenceDate ? change(o) : o
      ];

  /// Sets or undoes your own tick.
  Future<void> toggle(PrayerOccurrence occurrence) async {
    final done = !occurrence.mineDone;
    await change<PrayerOccurrence>(
      now: (all) => _replace(all, occurrence, (o) => o.withMine(done)),
      send: () => _repo.setOccurrenceDone(
          scheduleId, occurrence.occurrenceDate, done),
      then: (all, saved) => _replace(all, occurrence, (_) => saved),
    );
    if (mounted) ref.invalidate(prayerStreakProvider);
  }

  Future<void> reschedule(PrayerOccurrence occurrence, DateTime to) => change<PrayerOccurrence>(
        send: () => _repo.rescheduleOccurrence(
            scheduleId, occurrence.occurrenceDate, to),
        then: (all, saved) => _replace(all, occurrence, (_) => saved),
      );
}

final readingPlansProvider =
    StateNotifierProvider<ReadingPlansNotifier, AsyncValue<List<ReadingPlan>>>(
        ReadingPlansNotifier.new);

class ReadingPlansNotifier extends LiveNotifier<List<ReadingPlan>> {
  ReadingPlansNotifier(super.ref)
      : super(path: '/reading/plans', area: LiveArea.reading);

  SpiritualLifeRepository get _repo => ref.read(spiritualLifeRepositoryProvider);

  @override
  List<ReadingPlan> parse(Json json) => [
        for (final plan in json['plans'] as List)
          ReadingPlan.fromJson(plan as Json)
      ];

  @override
  void onConfirmed(List<ReadingPlan> value) =>
      unawaited(ref.read(reminderServiceProvider).syncReadingPlans(value));

  /// Without an [id] it is a new plan.
  Future<void> save(int? id, ReadingPlanDraft draft) async {
    await change<ReadingPlan>(
      send: () =>
          id == null ? _repo.createPlan(draft) : _repo.updatePlan(id, draft),
      then: (plans, saved) => id == null
          ? [...plans, saved]
          : [for (final plan in plans) plan.id == id ? saved : plan],
    );
    final chapters = id == null ? null : readingChaptersProvider(id);
    if (chapters != null && ref.exists(chapters)) {
      unawaited(ref.read(chapters.notifier).load());
    }
    // Only the list tells which chapters are for today.
    unawaited(load());
  }

  /// Sets or undoes your own tick.
  Future<void> toggleChapter(int planId, ReadingChapter chapter) async {
    final done = !chapter.mineDone;
    final chapters = readingChaptersProvider(planId);
    // The same request for the plan and for its open list of chapters.
    late final sent = _repo.setChapterDone(planId, chapter.chapterNumber, done);
    await Future.wait([
      change(
        now: (plans) => [
          for (final plan in plans)
            plan.id == planId ? plan.withMine(chapter, done) : plan,
        ],
        send: () => sent,
      ),
      if (ref.exists(chapters))
        ref
            .read(chapters.notifier)
            ._change(chapter, (c) => c.withMine(done), () => sent),
    ]);
    if (mounted) ref.invalidate(readingStreakProvider);
  }

  Future<void> setReminder(ReadingPlan plan, bool enabled) => change(
        now: (plans) => [
          for (final p in plans) p.id == plan.id ? p.withReminder(enabled) : p,
        ],
        send: () => _repo.setPlanReminder(plan.id, enabled),
      );

  Future<void> remove(int id) async {
    await change(
      now: (plans) => [
        for (final plan in plans)
          if (plan.id != id) plan,
      ],
      send: () => _repo.deletePlan(id),
    );
    ref.invalidate(readingStreakProvider);
  }
}

/// The chapters of a plan, while it is open.
final readingChaptersProvider = StateNotifierProvider.autoDispose.family<
    ReadingChaptersNotifier,
    AsyncValue<List<ReadingChapter>>,
    int>(ReadingChaptersNotifier.new);

class ReadingChaptersNotifier extends LiveNotifier<List<ReadingChapter>> {
  ReadingChaptersNotifier(super.ref, this.planId)
      : super(path: '/reading/plans/$planId', area: LiveArea.reading);

  final int planId;

  SpiritualLifeRepository get _repo => ref.read(spiritualLifeRepositoryProvider);

  /// The whole Bible has 1189 of them.
  @override
  bool get keepsCopy => false;

  @override
  List<ReadingChapter> parse(Json json) => [
        for (final chapter in json['chapters'] as List)
          ReadingChapter.fromJson(chapter as Json)
      ];

  Future<void> _change(
          ReadingChapter which,
          ReadingChapter Function(ReadingChapter chapter) now,
          Future<void> Function() send) =>
      change(
        now: (chapters) => [
          for (final c in chapters)
            c.chapterNumber == which.chapterNumber ? now(c) : c,
        ],
        send: send,
      );

  Future<void> _replaceBy(Future<ReadingChapter> Function() send) => change<ReadingChapter>(
        send: send,
        then: (chapters, saved) => [
          for (final c in chapters)
            c.chapterNumber == saved.chapterNumber ? saved : c,
        ],
      );

  Future<void> reschedule(ReadingChapter chapter, DateTime to) async {
    await _replaceBy(
        () => _repo.rescheduleChapter(planId, chapter.chapterNumber, to));
    unawaited(ref.read(readingPlansProvider.notifier).load());
  }

  Future<void> saveNotes(ReadingChapter chapter, String? notes) async {
    await _replaceBy(
        () => _repo.saveChapterNotes(planId, chapter.chapterNumber, notes));
    unawaited(ref.read(readingPlansProvider.notifier).load());
  }
}

final readingStreakProvider = FutureProvider<Streak>((ref) {
  ref.reloadOn(LiveArea.reading);
  return ref.watch(spiritualLifeRepositoryProvider).getReadingStreak();
});

final prayerStreakProvider = FutureProvider<Streak>((ref) {
  ref.reloadOn(LiveArea.prayer);
  return ref.watch(spiritualLifeRepositoryProvider).getPrayerStreak();
});
