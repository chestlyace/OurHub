import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';
import 'package:ourhub/features/notes/domain/note_page.dart'
    show ReminderCadence;
import 'package:ourhub/features/spiritual_life/domain/reading_plan.dart';
import 'package:ourhub/core/services/reminder_service.dart';

void main() {
  group('nextOccurrence', () {
    DateTime next(ReminderCadence cadence, DateTime now,
            {int hour = 9, int anchorDay = 1}) =>
        nextOccurrence(cadence, hour, 0, now, anchorDay: anchorDay);

    test('daily is today while the time is ahead, else tomorrow', () {
      expect(next(ReminderCadence.daily, DateTime(2026, 8, 20, 8)),
          DateTime(2026, 8, 20, 9));
      expect(next(ReminderCadence.daily, DateTime(2026, 8, 20, 10)),
          DateTime(2026, 8, 21, 9));
    });

    test('weekly is always a Monday', () {
      // Aug 20 2026 is a Thursday, Aug 17 a Monday.
      expect(next(ReminderCadence.weekly, DateTime(2026, 8, 20, 10)),
          DateTime(2026, 8, 24, 9));
      expect(next(ReminderCadence.weekly, DateTime(2026, 8, 20, 8)),
          DateTime(2026, 8, 24, 9));
      expect(next(ReminderCadence.weekly, DateTime(2026, 8, 17, 7)),
          DateTime(2026, 8, 17, 9));
      expect(next(ReminderCadence.weekly, DateTime(2026, 8, 17, 10)),
          DateTime(2026, 8, 24, 9));
    });

    test('monthly is on the day the page was made, not on today', () {
      expect(
          next(ReminderCadence.monthly, DateTime(2026, 8, 10, 8),
              anchorDay: 15),
          DateTime(2026, 8, 15, 9));
      expect(
          next(ReminderCadence.monthly, DateTime(2026, 8, 20, 8),
              anchorDay: 15),
          DateTime(2026, 9, 15, 9));
    });

    test('monthly on the 31st uses the last day of a shorter month', () {
      expect(
          next(ReminderCadence.monthly, DateTime(2026, 1, 31, 12),
              anchorDay: 31),
          DateTime(2026, 2, 28, 9));
      expect(
          next(ReminderCadence.monthly, DateTime(2026, 2, 28, 12),
              anchorDay: 31),
          DateTime(2026, 3, 31, 9));
    });
  });

  test('no two reminders share a notification ID', () {
    final ids = [
      for (var id = 1; id <= 50; id++) ...[
        id,
        eventNotificationId(id),
        for (var weekday = 0; weekday < 7; weekday++)
          prayerNotificationId(id, weekday),
        for (var i = 0; i < maxReadingReminders; i++)
          readingNotificationId(id, i),
      ]
    ];
    expect(ids.toSet(), hasLength(ids.length));
  });

  test('reading reminders come at 8:00 on the days left in the plan', () {
    ReadingPlan plan(DateTime start, DateTime end) => ReadingPlan(
          id: 1,
          coupleId: 1,
          createdBy: 1,
          title: 'John',
          sourceType: 'bible',
          totalChapters: 21,
          startDate: start,
          endDate: end,
          reminderEnabled: true,
          doneChapters: 0,
          progressPct: 0,
        );
    final now = DateTime(2026, 8, 20, 10);
    expect(
        readingReminderTimes(
            plan(DateTime(2026, 8, 1), DateTime(2026, 8, 22)), now),
        [DateTime(2026, 8, 21, 8), DateTime(2026, 8, 22, 8)]);
    expect(
        readingReminderTimes(
            plan(DateTime(2026, 8, 25), DateTime(2027, 8, 25)), now),
        hasLength(maxReadingReminders));
  });

  for (final platform in [TargetPlatform.linux, TargetPlatform.windows]) {
    test('is off on ${platform.name}, which cannot schedule', () {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
      expect(LocalReminderService().supported, isFalse);
    });
  }

  test('does nothing where the platform cannot schedule notifications',
      () async {
    final service = LocalReminderService(supported: false);
    await service.init();
    await service.scheduleForEvent(CalendarEvent(
      id: 1,
      coupleId: 1,
      createdBy: 1,
      title: 'Dinner',
      startAt: DateTime.now().add(const Duration(days: 2)),
      reminderLeadMinutes: 60,
    ));
    await service.cancelForEvent(1);
  });
}
