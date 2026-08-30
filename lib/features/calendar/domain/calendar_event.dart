/// How long before an event's start its one-shot reminder fires.
enum ReminderLead {
  none(0),
  halfHour(30),
  oneHour(60),
  oneDay(1440),
  oneWeek(10080);

  const ReminderLead(this.minutes);

  final int minutes;

  static ReminderLead fromMinutes(int? minutes) => switch (minutes) {
        null || 0 => ReminderLead.none,
        30 => ReminderLead.halfHour,
        60 => ReminderLead.oneHour,
        1440 => ReminderLead.oneDay,
        10080 => ReminderLead.oneWeek,
        _ => ReminderLead.none,
      };

  /// When a reminder for [lead] minutes before [start] should fire, or null
  /// when [lead] is [none].
  DateTime? reminderFireAt(DateTime start) =>
      this == ReminderLead.none ? null : start.subtract(Duration(minutes: minutes));
}

/// Domain entity for a couple's calendar event.
class CalendarEvent {
  const CalendarEvent({
    required this.id,
    required this.coupleId,
    required this.title,
    required this.startAt,
    this.endAt,
    this.allDay = false,
    this.location,
    this.isMajor = false,
    this.reminderLeadMinutes,
    this.googleEventId,
    this.createdBy = 0,
  });

  final int id;
  final int coupleId;
  final String title;

  /// Event start in UTC (from the API); display code converts to local.
  final DateTime startAt;
  final DateTime? endAt;
  final bool allDay;
  final String? location;
  final bool isMajor;
  final int? reminderLeadMinutes;
  final String? googleEventId;
  final int createdBy;

  bool get hasReminder => reminderLeadMinutes != null;
  bool get isExported => googleEventId != null && googleEventId!.isNotEmpty;

  /// When the local notification should fire, or null if none/past.
  DateTime? get reminderFireAt {
    final lead = reminderLeadMinutes;
    if (lead == null) return null;
    return startAt.subtract(Duration(minutes: lead));
  }

  CalendarEvent copyWith({
    String? title,
    DateTime? startAt,
    DateTime? endAt,
    bool clearEndAt = false,
    bool? allDay,
    String? location,
    bool clearLocation = false,
    bool? isMajor,
    int? reminderLeadMinutes,
    bool clearReminder = false,
    String? googleEventId,
  }) =>
      CalendarEvent(
        id: id,
        coupleId: coupleId,
        title: title ?? this.title,
        startAt: startAt ?? this.startAt,
        endAt: clearEndAt ? null : (endAt ?? this.endAt),
        allDay: allDay ?? this.allDay,
        location: clearLocation ? null : (location ?? this.location),
        isMajor: isMajor ?? this.isMajor,
        reminderLeadMinutes: clearReminder
            ? null
            : (reminderLeadMinutes ?? this.reminderLeadMinutes),
        googleEventId: googleEventId ?? this.googleEventId,
        createdBy: createdBy,
      );

  factory CalendarEvent.fromJson(Map<String, dynamic> json) => CalendarEvent(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        title: json['title'] as String,
        startAt: DateTime.parse(json['start_at'] as String),
        endAt: json['end_at'] == null
            ? null
            : DateTime.parse(json['end_at'] as String),
        allDay: json['all_day'] as bool? ?? false,
        location: json['location'] as String?,
        isMajor: json['is_major'] as bool? ?? false,
        reminderLeadMinutes: json['reminder_lead_minutes'] as int?,
        googleEventId: json['google_event_id'] as String?,
        createdBy: json['created_by'] as int? ?? 0,
      );
}
