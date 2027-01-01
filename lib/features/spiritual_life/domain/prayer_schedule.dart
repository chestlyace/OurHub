import 'partner_ticks.dart';

enum OccurrenceStatus { pending, done, missed, rescheduled }

class PrayerSchedule {
  const PrayerSchedule({
    required this.id,
    required this.coupleId,
    required this.createdBy,
    required this.title,
    required this.weekdays,
    required this.time,
    required this.graceMinutes,
    required this.reminderEnabled,
  });

  final int id;
  final int coupleId;
  final int createdBy;
  final String title;
  final List<int> weekdays;
  final String time;
  final int graceMinutes;
  final bool reminderEnabled;

  factory PrayerSchedule.fromJson(Map<String, dynamic> json) => PrayerSchedule(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        createdBy: json['created_by'] as int,
        title: json['title'] as String,
        weekdays: (json['weekdays'] as List).cast<int>(),
        time: json['time'] as String,
        graceMinutes: json['grace_minutes'] as int,
        reminderEnabled: json['reminder_enabled'] as bool,
      );
}

class PrayerOccurrence with PartnerTicks {
  const PrayerOccurrence({
    required this.occurrenceDate,
    required this.dueAt,
    required this.effectiveDueAt,
    required this.status,
    required this.aDone,
    required this.bDone,
    required this.mySlot,
    required this.rescheduled,
  });

  final DateTime occurrenceDate;
  final DateTime dueAt;
  final DateTime effectiveDueAt;
  final OccurrenceStatus status;
  @override
  final bool aDone;
  @override
  final bool bDone;
  @override
  final String mySlot;
  final bool rescheduled;

  factory PrayerOccurrence.fromJson(Map<String, dynamic> json) =>
      PrayerOccurrence(
        occurrenceDate: DateTime.parse(json['occurrence_date'] as String),
        dueAt: DateTime.parse(json['due_at'] as String),
        effectiveDueAt: DateTime.parse(json['effective_due_at'] as String),
        status: _status(json['status'] as String),
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        mySlot: json['my_slot'] as String,
        rescheduled: json['rescheduled'] as bool,
      );

  static OccurrenceStatus _status(String s) => switch (s) {
        'done' => OccurrenceStatus.done,
        'missed' => OccurrenceStatus.missed,
        'rescheduled' => OccurrenceStatus.rescheduled,
        _ => OccurrenceStatus.pending,
      };
}
