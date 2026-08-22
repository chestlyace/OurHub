class JournalEntry {
  const JournalEntry({
    required this.id,
    required this.coupleId,
    required this.authorId,
    this.authorName,
    this.authorFavoriteColor,
    required this.text,
    this.mood,
    this.voiceUrl,
    this.imageUrls = const [],
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String? authorFavoriteColor;
  final String text;
  final String? mood;
  final String? voiceUrl;
  final List<String> imageUrls;
  final DateTime createdAt;

  factory JournalEntry.fromJson(Map<String, dynamic> json) => JournalEntry(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        authorId: json['author_id'] as int,
        authorName: json['author_name'] as String?,
        authorFavoriteColor: json['author_favorite_color'] as String?,
        text: json['text'] as String,
        mood: json['mood'] as String?,
        voiceUrl: json['voice_url'] as String?,
        imageUrls: (json['image_urls'] as List?)?.cast<String>() ?? [],
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'mood': mood,
        'voice_url': voiceUrl,
        'image_urls': imageUrls,
      };
}

class JournalListResponse {
  const JournalListResponse({
    required this.entries,
    required this.total,
    required this.page,
    required this.hasMore,
  });

  final List<JournalEntry> entries;
  final int total;
  final int page;
  final bool hasMore;

  factory JournalListResponse.fromJson(Map<String, dynamic> json) =>
      JournalListResponse(
        entries: (json['entries'] as List)
            .map((e) => JournalEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        total: json['total'] as int,
        page: json['page'] as int,
        hasMore: json['has_more'] as bool,
      );
}

class JournalStreak {
  const JournalStreak({
    required this.currentStreak,
    required this.longestStreak,
  });

  final int currentStreak;
  final int longestStreak;

  factory JournalStreak.fromJson(Map<String, dynamic> json) => JournalStreak(
        currentStreak: json['current_streak'] as int,
        longestStreak: json['longest_streak'] as int,
      );
}

class JournalFilter {
  const JournalFilter({
    this.from,
    this.to,
  });

  final DateTime? from;
  final DateTime? to;

  bool get isEmpty => from == null && to == null;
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
