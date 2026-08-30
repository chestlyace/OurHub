import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/goals/domain/goal.dart';
import 'package:ourhub/features/goals/domain/goal_task.dart';

void main() {
  group('Goal.fromJson', () {
    test('parses a joint goal with deadline and reminder', () {
      final goal = Goal.fromJson({
        'id': 3,
        'couple_id': 1,
        'owner_id': null,
        'owner_type': 'joint',
        'title': 'Save for Paris',
        'description': 'Romantic getaway',
        'period': 'monthly',
        'deadline': '2026-10-15',
        'reminder_cadence': 'weekly',
        'reminder_hour': 9,
        'reminder_minute': 30,
        'progress_pct': 50,
        'done_count': 1,
        'total_count': 2,
        'created_at': '2026-01-01T10:00:00Z',
      });

      expect(goal.id, 3);
      expect(goal.coupleId, 1);
      expect(goal.ownerType, GoalOwnerType.joint);
      expect(goal.title, 'Save for Paris');
      expect(goal.description, 'Romantic getaway');
      expect(goal.period, GoalPeriod.monthly);
      expect(goal.deadline, DateTime(2026, 10, 15));
      expect(goal.reminderCadence, ReminderCadence.weekly);
      expect(goal.reminderHour, 9);
      expect(goal.reminderMinute, 30);
      expect(goal.progressPct, 50);
      expect(goal.doneCount, 1);
      expect(goal.totalCount, 2);
    });

    test('maps owner types mine and his', () {
      final mine = Goal.fromJson({
        'id': 1,
        'couple_id': 1,
        'owner_id': 5,
        'owner_type': 'mine',
        'title': 'Mine',
        'description': null,
        'period': 'weekly',
        'deadline': null,
        'reminder_cadence': null,
        'reminder_hour': null,
        'reminder_minute': null,
        'progress_pct': 0,
        'done_count': 0,
        'total_count': 0,
        'created_at': '2026-01-01T10:00:00Z',
      });
      final his = Goal.fromJson({
        ...mineJson,
        'id': 2,
        'owner_type': 'his',
        'title': 'His',
      });

      expect(mine.ownerType, GoalOwnerType.mine);
      expect(his.ownerType, GoalOwnerType.his);
      expect(mine.reminderCadence, isNull);
      expect(mine.deadline, isNull);
    });
  });

  group('GoalTask.fromJson', () {
    test('parses task fields', () {
      final task = GoalTask.fromJson({
        'id': 7,
        'goal_id': 3,
        'title': 'Book flights',
        'done': true,
        'sort_order': 0,
      });

      expect(task.id, 7);
      expect(task.goalId, 3);
      expect(task.title, 'Book flights');
      expect(task.done, isTrue);
      expect(task.sortOrder, 0);
    });
  });
}

final mineJson = {
  'id': 1,
  'couple_id': 1,
  'owner_id': 5,
  'owner_type': 'mine',
  'title': 'Mine',
  'description': null,
  'period': 'weekly',
  'deadline': null,
  'reminder_cadence': null,
  'reminder_hour': null,
  'reminder_minute': null,
  'progress_pct': 0,
  'done_count': 0,
  'total_count': 0,
  'created_at': '2026-01-01T10:00:00Z',
};
