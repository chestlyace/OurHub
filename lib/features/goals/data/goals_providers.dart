import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/reminder_service.dart';
import '../domain/goal.dart';
import '../domain/goal_task.dart';
import 'goals_repository.dart';

/// Which segment is active on the goals list screen.
final goalsFilterProvider = StateProvider<GoalOwnerType>((ref) {
  return GoalOwnerType.mine;
});

final goalsProvider =
    StateNotifierProvider<GoalsNotifier, AsyncValue<List<Goal>>>(
  (ref) => GoalsNotifier(ref),
);

class GoalsNotifier extends StateNotifier<AsyncValue<List<Goal>>> {
  GoalsNotifier(this._ref) : super(const AsyncValue.loading());

  final Ref _ref;

  GoalsRepository get _repo => _ref.read(goalsRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final goals = await _repo.listGoals();
      state = AsyncValue.data(goals);
      for (final goal in goals.where((g) => g.hasReminder)) {
        unawaited(_reminders.scheduleForGoal(goal));
      }
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Insert or replace [goal] in the cached list.
  void upsert(Goal goal) {
    state = state.whenData((goals) {
      final index = goals.indexWhere((g) => g.id == goal.id);
      if (index == -1) return [goal, ...goals];
      return [
        ...goals.sublist(0, index),
        goal,
        ...goals.sublist(index + 1),
      ];
    });
  }

  void remove(int goalId) {
    state = state.whenData(
      (goals) => goals.where((g) => g.id != goalId).toList(),
    );
  }

  Future<void> refresh() => load();
}

/// Goals for the currently selected segment.
final filteredGoalsProvider = Provider<List<Goal>>((ref) {
  final filter = ref.watch(goalsFilterProvider);
  final goalsAsync = ref.watch(goalsProvider);
  return goalsAsync.valueOrNull
          ?.where((g) => g.ownerType == filter)
          .toList() ??
      const <Goal>[];
});

final goalDetailProvider =
    StateNotifierProvider.family<GoalDetailNotifier, AsyncValue<GoalDetail>, int>(
  (ref, goalId) => GoalDetailNotifier(ref, goalId),
);

class GoalDetailNotifier extends StateNotifier<AsyncValue<GoalDetail>> {
  GoalDetailNotifier(this._ref, this.goalId) : super(const AsyncValue.loading()) {
    load();
  }

  final Ref _ref;
  final int goalId;

  GoalsRepository get _repo => _ref.read(goalsRepositoryProvider);
  LocalReminderService get _reminders => _ref.read(reminderServiceProvider);

  GoalsNotifier get _listNotifier =>
      _ref.read(goalsProvider.notifier);

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final detail = await _repo.getGoal(goalId);
      state = AsyncValue.data(detail);
      _syncList();
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> toggleTask(GoalTask task) async {
    _updateState((detail) => detail.toggling(task.id));

    try {
      await _repo.updateTask(goalId, task.id, done: !task.done);
      await refreshCounters();
    } catch (_) {
      await load();
    }
  }

  Future<void> addTask(String title) async {
    if (title.trim().isEmpty) return;
    try {
      final task = await _repo.addTask(goalId, title.trim());
      state = state.whenData((detail) => detail.withTasks([...detail.tasks, task]));
    } catch (_) {
      // Keep current state; next load picks the task up.
    }
  }

  Future<void> deleteTask(int taskId) async {
    _updateState((detail) => detail.withoutTask(taskId));
    try {
      await _repo.deleteTask(goalId, taskId);
      await refreshCounters();
    } catch (_) {
      // Optimistic state kept; reload fixes any drift.
    }
  }

  Future<void> setReminder(ReminderCadence? cadence, int hour, int minute) async {
    try {
      final goal = await _repo.setReminder(goalId, cadence,
          hour: hour, minute: minute);
      state = state.whenData(
        (detail) => GoalDetail(goal: goal, tasks: detail.tasks),
      );
      _syncList();
      if (goal.hasReminder) {
        unawaited(_reminders.scheduleForGoal(goal));
      } else {
        unawaited(_reminders.cancelForGoal(goal.id));
      }
    } catch (_) {
      // Reminder change failed; UI keeps showing last known value.
    }
  }

  Future<void> saveEdits({
    String? title,
    String? description,
    GoalPeriod? period,
    DateTime? deadline,
    bool clearDeadline = false,
  }) async {
    try {
      final goal = await _repo.updateGoal(
        goalId,
        title: title,
        description: description,
        period: period,
        deadline: deadline,
        clearDeadline: clearDeadline,
      );
      state = state.whenData(
        (detail) => GoalDetail(goal: goal, tasks: detail.tasks),
      );
      _syncList();
    } catch (_) {
      // Edits failed; keep showing last known values.
    }
  }

  /// Deletes the goal. Returns true when it was actually removed.
  Future<bool> deleteGoal() async {
    try {
      await _repo.deleteGoal(goalId);
      unawaited(_reminders.cancelForGoal(goalId));
      _listNotifier.remove(goalId);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> refreshCounters() async {
    try {
      final detail = await _repo.getGoal(goalId);
      state = AsyncValue.data(detail);
      _syncList();
    } catch (_) {
      // Transient failure; keep optimistic state.
    }
  }

  void _updateState(GoalDetail Function(GoalDetail) transform) {
    state = state.whenData(transform);
  }

  void _syncList() {
    state.whenData((detail) => _listNotifier.upsert(detail.goal));
  }
}
