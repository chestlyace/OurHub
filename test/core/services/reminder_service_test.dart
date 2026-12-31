import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';
import 'package:ourhub/features/goals/domain/goal.dart';
import 'package:ourhub/core/services/reminder_service.dart';

void main() {
  group('nextOccurrence', () {
    test('daily returns today when the time is still ahead', () {
      final now = DateTime(2026, 8, 20, 8, 0);
      final next = nextOccurrence(
        ReminderCadence.daily,
        9,
        30,
        now,
      );
      expect(next, DateTime(2026, 8, 20, 9, 30));
    });

    test('daily returns tomorrow when the time has passed', () {
      final now = DateTime(2026, 8, 20, 10, 0);
      final next = nextOccurrence(
        ReminderCadence.daily,
        9,
        0,
        now,
      );
      expect(next, DateTime(2026, 8, 21, 9, 0));
    });

    test('weekly returns the coming Monday', () {
      // Aug 20 2026 is a Thursday.
      final now = DateTime(2026, 8, 20, 10, 0);
      final next = nextOccurrence(
        ReminderCadence.weekly,
        9,
        0,
        now,
      );
      expect(next.weekday, DateTime.monday);
      expect(next, DateTime(2026, 8, 24, 9, 0));
    });

    test('weekly returns today when today is Monday before the time', () {
      // Aug 17 2026 is a Monday.
      final now = DateTime(2026, 8, 17, 7, 0);
      final next = nextOccurrence(
        ReminderCadence.weekly,
        9,
        0,
        now,
      );
      expect(next, DateTime(2026, 8, 17, 9, 0));
    });

    test('monthly returns this month when the time is still ahead', () {
      final now = DateTime(2026, 8, 10, 8, 0);
      final next = nextOccurrence(
        ReminderCadence.monthly,
        9,
        0,
        now,
      );
      expect(next, DateTime(2026, 8, 10, 9, 0));
    });

    test('monthly rolls to next month and clamps short months', () {
      final now = DateTime(2026, 1, 31, 12, 0);
      final next = nextOccurrence(
        ReminderCadence.monthly,
        9,
        0,
        now,
      );
      expect(next, DateTime(2026, 2, 28, 9, 0));
    });
  });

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
