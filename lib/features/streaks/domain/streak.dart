/// Domain entity for a user's activity streak.
class Streak {
  const Streak({
    required this.userId,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastEntryDate,
  });

  final String userId;
  final int currentStreak;
  final int longestStreak;
  final DateTime? lastEntryDate;
}

/// DTO for [Streak].
class StreakModel {
  const StreakModel._();

  static Streak fromJson(Map<String, dynamic> json) => Streak(
        userId: json['user_id'] as String,
        currentStreak: json['current_streak'] as int? ?? 0,
        longestStreak: json['longest_streak'] as int? ?? 0,
        lastEntryDate: json['last_entry_date'] == null
            ? null
            : DateTime.parse(json['last_entry_date'] as String),
      );

  static Map<String, dynamic> toJson(Streak s) => {
        'user_id': s.userId,
        'current_streak': s.currentStreak,
        'longest_streak': s.longestStreak,
        'last_entry_date': s.lastEntryDate?.toIso8601String().split('T').first,
      };

  static Map<String, dynamic> upsertJson({
    required String userId,
    required int currentStreak,
    required int longestStreak,
    DateTime? lastEntryDate,
  }) =>
      {
        'user_id': userId,
        'current_streak': currentStreak,
        'longest_streak': longestStreak,
        'last_entry_date': lastEntryDate?.toIso8601String().split('T').first,
      };
}
