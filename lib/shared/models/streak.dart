class Streak {
  const Streak({required this.currentStreak, required this.longestStreak});

  final int currentStreak;
  final int longestStreak;

  factory Streak.fromJson(Map<String, dynamic> json) => Streak(
        currentStreak: json['current_streak'] as int,
        longestStreak: json['longest_streak'] as int,
      );
}

class StreakCalendarDay {
  const StreakCalendarDay({
    required this.date,
    required this.authors,
    required this.isComplete,
  });

  final String date;
  final List<int> authors;
  final bool isComplete;

  factory StreakCalendarDay.fromJson(Map<String, dynamic> json) =>
      StreakCalendarDay(
        date: json['date'] as String,
        authors: (json['authors'] as List).cast<int>(),
        isComplete: json['is_complete'] as bool,
      );
}

class StreakCalendarPartner {
  const StreakCalendarPartner({
    required this.userId,
    required this.name,
    this.favoriteColor,
  });

  final int userId;
  final String name;
  final String? favoriteColor;

  factory StreakCalendarPartner.fromJson(Map<String, dynamic> json) =>
      StreakCalendarPartner(
        userId: json['user_id'] as int,
        name: json['name'] as String,
        favoriteColor: json['favorite_color'] as String?,
      );
}

class StreakCalendar {
  const StreakCalendar({
    required this.days,
    required this.currentStreak,
    required this.longestStreak,
    required this.totalCompleteDays,
    required this.partners,
  });

  final List<StreakCalendarDay> days;
  final int currentStreak;
  final int longestStreak;
  final int totalCompleteDays;
  final List<StreakCalendarPartner> partners;

  factory StreakCalendar.fromJson(Map<String, dynamic> json) =>
      StreakCalendar(
        days: (json['days'] as List)
            .map((e) => StreakCalendarDay.fromJson(e as Map<String, dynamic>))
            .toList(),
        currentStreak: json['current_streak'] as int,
        longestStreak: json['longest_streak'] as int,
        totalCompleteDays: json['total_complete_days'] as int,
        partners: (json['partners'] as List)
            .map((e) =>
                StreakCalendarPartner.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
