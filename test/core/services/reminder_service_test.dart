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
    await service.syncEvents([
      CalendarEvent(
        id: 1,
        coupleId: 1,
        title: 'Dinner',
        startAt: DateTime.now().add(const Duration(days: 2)),
        reminderLeadMinutes: 60,
      ),
    ]);
  });

  group('eventReminders', () {
    final now = DateTime(2027, 1, 1, 12);
    CalendarEvent event(int id, DateTime start,
            {int? lead = 60, EventRepeat? repeat, DateTime? until}) =>
        CalendarEvent(
          id: id,
          coupleId: 1,
          title: 'Event $id',
          startAt: start.toUtc(),
          reminderLeadMinutes: lead,
          repeat: repeat,
          repeatUntil: until,
        );

    test('each time an event repeats has its own, the soonest first', () {
      final reminders = eventReminders([
        event(1, DateTime(2027, 1, 1, 9),
            repeat: EventRepeat.weekly, until: DateTime(2027, 1, 15)),
        event(2, DateTime(2027, 1, 9, 9), lead: 1440),
        event(3, DateTime(2027, 1, 2, 9), lead: null),
      ], now);
      expect([for (final r in reminders) (r.event.id, r.at)], [
        (1, DateTime(2027, 1, 8, 8)),
        (2, DateTime(2027, 1, 8, 9)),
        (1, DateTime(2027, 1, 15, 8)),
      ]);
    });

    test('leaves out those whose moment has passed', () {
      expect(eventReminders([event(1, DateTime(2027, 1, 1, 12, 30))], now),
          isEmpty);
    });

    test('are limited, so that one daily event does not hide the next', () {
      final reminders = eventReminders([
        event(1, DateTime(2026, 1, 1, 9), repeat: EventRepeat.daily),
        event(2, DateTime(2027, 1, 3, 9)),
      ], now);
      expect(reminders, hasLength(maxEventReminders));
      expect(reminders.where((r) => r.event.id == 2), hasLength(1));
    });
  });
}
