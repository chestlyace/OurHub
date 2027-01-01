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
      unawaited(_reminders.syncGoals(goals));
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

/// Changes that fail to save throw, so that the screen can say so.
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

  Future<void> toggleTask(GoalTask task) => _optimistically(
        (detail) => detail.toggling(task.id),
        () => _repo.updateTask(goalId, task.id, done: !task.done),
      );

  Future<void> addTask(String title) async {
    final task = await _repo.addTask(goalId, title);
    state = state.whenData((detail) => detail.withTasks([...detail.tasks, task]));
    _syncList();
  }

  Future<void> deleteTask(int taskId) => _optimistically(
        (detail) => detail.withoutTask(taskId),
        () => _repo.deleteTask(goalId, taskId),
      );

  /// Shows a change at once, and takes it back when saving it fails.
  Future<void> _optimistically(GoalDetail Function(GoalDetail) change,
      Future<void> Function() save) async {
    final before = state;
    state = state.whenData(change);
    try {
      await save();
    } catch (_) {
      state = before;
      rethrow;
    }
    await refreshCounters();
  }

  Future<void> setReminder(ReminderCadence? cadence, int hour, int minute) async {
    final goal = await _repo.setReminder(goalId, cadence,
        hour: hour, minute: minute);
    _showGoal(goal);
    unawaited(_reminders.scheduleForGoal(goal));
  }

  Future<void> saveEdits({
    String? title,
    String? description,
    GoalPeriod? period,
    DateTime? deadline,
    bool clearDeadline = false,
  }) async {
    _showGoal(await _repo.updateGoal(
      goalId,
      title: title,
      description: description,
      period: period,
      deadline: deadline,
      clearDeadline: clearDeadline,
    ));
  }

  Future<void> deleteGoal() async {
    await _repo.deleteGoal(goalId);
    unawaited(_reminders.cancelForGoal(goalId));
    _listNotifier.remove(goalId);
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

  void _showGoal(Goal goal) {
    state = state.whenData(
      (detail) => GoalDetail(goal: goal, tasks: detail.tasks),
    );
    _syncList();
  }

  void _syncList() {
    state.whenData((detail) => _listNotifier.upsert(detail.goal));
  }
}
