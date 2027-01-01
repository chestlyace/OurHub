/// Who a goal belongs to, relative to the viewing user.
enum GoalOwnerType { mine, his, joint }

/// Cadence of a goal's scope.
enum GoalPeriod { yearly, monthly, weekly }

/// How often a goal reminder repeats (local notifications).
enum ReminderCadence { daily, weekly, monthly }

/// Domain entity for an individual or shared goal.
class Goal {
  const Goal({
    required this.id,
    required this.coupleId,
    this.ownerId,
    required this.ownerType,
    required this.title,
    this.description,
    required this.period,
    this.deadline,
    this.reminderCadence,
    this.reminderHour,
    this.reminderMinute,
    this.progressPct = 0,
    this.doneCount = 0,
    this.totalCount = 0,
    required this.createdAt,
  });

  final int id;
  final int coupleId;

  /// The owning user, or null for a joint goal.
  final int? ownerId;
  final GoalOwnerType ownerType;
  final String title;
  final String? description;
  final GoalPeriod period;
  final DateTime? deadline;
  final ReminderCadence? reminderCadence;
  final int? reminderHour;
  final int? reminderMinute;
  final int progressPct;
  final int doneCount;
  final int totalCount;

  /// In local time. Monthly reminders fire on this day of the month.
  final DateTime createdAt;

  bool get hasReminder => reminderCadence != null;

  /// Copy with updated checklist counters after task mutations.
  Goal withCounts({required int doneCount, required int totalCount}) {
    return Goal(
      id: id,
      coupleId: coupleId,
      ownerId: ownerId,
      ownerType: ownerType,
      title: title,
      description: description,
      period: period,
      deadline: deadline,
      reminderCadence: reminderCadence,
      reminderHour: reminderHour,
      reminderMinute: reminderMinute,
      progressPct:
          totalCount == 0 ? 0 : (100 * doneCount / totalCount).round(),
      doneCount: doneCount,
      totalCount: totalCount,
      createdAt: createdAt,
    );
  }

  static GoalOwnerType _owner(String s) => switch (s) {
        'mine' => GoalOwnerType.mine,
        'his' => GoalOwnerType.his,
        _ => GoalOwnerType.joint,
      };

  static GoalPeriod _period(String s) => switch (s) {
        'yearly' => GoalPeriod.yearly,
        'monthly' => GoalPeriod.monthly,
        _ => GoalPeriod.weekly,
      };

  static ReminderCadence? _cadence(String? s) => switch (s) {
        'daily' => ReminderCadence.daily,
        'weekly' => ReminderCadence.weekly,
        'monthly' => ReminderCadence.monthly,
        _ => null,
      };

  static DateTime? _date(String? s) =>
      s == null ? null : DateTime.parse(s.length > 10 ? s : '${s}T00:00:00');

  factory Goal.fromJson(Map<String, dynamic> json) => Goal(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        ownerId: json['owner_id'] as int?,
        ownerType: _owner(json['owner_type'] as String),
        title: json['title'] as String,
        description: json['description'] as String?,
        period: _period(json['period'] as String),
        deadline: _date(json['deadline'] as String?),
        reminderCadence: _cadence(json['reminder_cadence'] as String?),
        reminderHour: json['reminder_hour'] as int?,
        reminderMinute: json['reminder_minute'] as int?,
        progressPct: json['progress_pct'] as int? ?? 0,
        doneCount: json['done_count'] as int? ?? 0,
        totalCount: json['total_count'] as int? ?? 0,
        createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      );
}
