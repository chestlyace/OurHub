import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../domain/goal.dart';
import '../domain/goal_task.dart';

/// A goal with its task checklist.
class GoalDetail {
  const GoalDetail({required this.goal, required this.tasks});

  final Goal goal;
  final List<GoalTask> tasks;

  factory GoalDetail.fromJson(Map<String, dynamic> json) => GoalDetail(
        goal: Goal.fromJson(json),
        tasks: (json['tasks'] as List? ?? [])
            .map((t) => GoalTask.fromJson(Map<String, dynamic>.from(t as Map)))
            .toList(),
      );

  int get doneCount => tasks.where((t) => t.done).length;
  int get totalCount => tasks.length;

  double get progress =>
      totalCount == 0 ? 0 : doneCount / totalCount;

  /// Optimistically flips a task's done state and recomputes progress.
  GoalDetail toggling(int taskId) {
    final index = tasks.indexWhere((t) => t.id == taskId);
    if (index == -1) return this;
    final next = [...tasks];
    next[index] = next[index].copyWith(done: !next[index].done);
    return withTasks(next);
  }

  GoalDetail withoutTask(int taskId) =>
      withTasks(tasks.where((t) => t.id != taskId).toList());

  GoalDetail withTasks(List<GoalTask> nextTasks) => GoalDetail(
        goal: goal.withCounts(
          doneCount: nextTasks.where((t) => t.done).length,
          totalCount: nextTasks.length,
        ),
        tasks: nextTasks,
      );
}

class GoalsRepository {
  GoalsRepository(this._dio);

  final Dio _dio;

  Future<List<Goal>> listGoals() async {
    final response = await _dio.get('/goals');
    final data = Map<String, dynamic>.from(response.data as Map);
    return (data['goals'] as List)
        .map((g) => Goal.fromJson(Map<String, dynamic>.from(g as Map)))
        .toList();
  }

  Future<Goal> createGoal({
    required String title,
    String? description,
    required bool joint,
    required GoalPeriod period,
    DateTime? deadline,
  }) async {
    final response = await _dio.post(
      '/goals',
      data: {
        'title': title,
        if (description != null && description.isNotEmpty)
          'description': description,
        'owner_type': joint ? 'joint' : 'mine',
        'period': period.name,
        if (deadline != null)
          'deadline': _dateStr(deadline),
      },
    );
    return Goal.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<GoalDetail> getGoal(int goalId) async {
    final response = await _dio.get('/goals/$goalId');
    return GoalDetail.fromJson(
      Map<String, dynamic>.from(response.data as Map),
    );
  }

  Future<Goal> updateGoal(
    int goalId, {
    String? title,
    String? description,
    GoalPeriod? period,
    DateTime? deadline,
    bool clearDeadline = false,
  }) async {
    final response = await _dio.patch(
      '/goals/$goalId',
      data: {
        if (title != null) 'title': title,
        if (description != null) 'description': description,
        if (period != null) 'period': period.name,
        if (deadline != null || clearDeadline)
          'deadline': deadline == null ? null : _dateStr(deadline),
      },
    );
    return Goal.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  /// Sets or clears the reminder. Passing a null cadence clears it.
  Future<Goal> setReminder(
    int goalId,
    ReminderCadence? cadence, {
    int hour = 9,
    int minute = 0,
  }) async {
    final response = await _dio.patch(
      '/goals/$goalId',
      data: {
        'reminder_cadence': cadence?.name,
        if (cadence != null) 'reminder_hour': hour,
        if (cadence != null) 'reminder_minute': minute,
      },
    );
    return Goal.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> deleteGoal(int goalId) async {
    await _dio.delete('/goals/$goalId');
  }

  Future<GoalTask> addTask(int goalId, String title) async {
    final response = await _dio.post(
      '/goals/$goalId/tasks',
      data: {'title': title},
    );
    return GoalTask.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<GoalTask> updateTask(
    int goalId,
    int taskId, {
    String? title,
    bool? done,
  }) async {
    final response = await _dio.patch(
      '/goals/$goalId/tasks/$taskId',
      data: {
        if (title != null) 'title': title,
        if (done != null) 'done': done,
      },
    );
    return GoalTask.fromJson(Map<String, dynamic>.from(response.data as Map));
  }

  Future<void> deleteTask(int goalId, int taskId) async {
    await _dio.delete('/goals/$goalId/tasks/$taskId');
  }

  static String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

final goalsRepositoryProvider = Provider<GoalsRepository>((ref) {
  return GoalsRepository(ref.watch(apiClientProvider));
});
