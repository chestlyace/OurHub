/// A checklist item belonging to a goal.
class GoalTask {
  const GoalTask({
    required this.id,
    required this.goalId,
    required this.title,
    this.done = false,
    this.sortOrder = 0,
  });

  final int id;
  final int goalId;
  final String title;
  final bool done;
  final int sortOrder;

  GoalTask copyWith({bool? done, String? title}) => GoalTask(
        id: id,
        goalId: goalId,
        title: title ?? this.title,
        done: done ?? this.done,
        sortOrder: sortOrder,
      );

  static GoalTask fromJson(Map<String, dynamic> json) => GoalTask(
        id: json['id'] as int,
        goalId: json['goal_id'] as int,
        title: json['title'] as String,
        done: json['done'] as bool? ?? false,
        sortOrder: json['sort_order'] as int? ?? 0,
      );
}
