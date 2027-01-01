import 'partner_ticks.dart';

enum ChapterStatus { pending, done, missed, rescheduled }

class ReadingPlan {
  const ReadingPlan({
    required this.id,
    required this.coupleId,
    required this.createdBy,
    required this.title,
    required this.sourceType,
    required this.totalChapters,
    required this.startDate,
    required this.endDate,
    required this.reminderEnabled,
    required this.doneChapters,
    required this.progressPct,
  });

  final int id;
  final int coupleId;
  final int createdBy;
  final String title;
  final String sourceType;
  final int totalChapters;
  final DateTime startDate;
  final DateTime endDate;
  final bool reminderEnabled;
  final int doneChapters;
  final int progressPct;

  factory ReadingPlan.fromJson(Map<String, dynamic> json) => ReadingPlan(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        createdBy: json['created_by'] as int,
        title: json['title'] as String,
        sourceType: json['source_type'] as String,
        totalChapters: json['total_chapters'] as int,
        startDate: DateTime.parse(json['start_date'] as String),
        endDate: DateTime.parse(json['end_date'] as String),
        reminderEnabled: json['reminder_enabled'] as bool,
        doneChapters: json['done_chapters'] as int? ?? 0,
        progressPct: json['progress_pct'] as int? ?? 0,
      );
}

class ReadingChapter with PartnerTicks {
  const ReadingChapter({
    required this.chapterNumber,
    required this.dueDate,
    required this.effectiveDueDate,
    required this.status,
    required this.aDone,
    required this.bDone,
    required this.mySlot,
    required this.rescheduled,
    this.notes,
  });

  final int chapterNumber;
  final DateTime dueDate;
  final DateTime effectiveDueDate;
  final ChapterStatus status;
  @override
  final bool aDone;
  @override
  final bool bDone;
  @override
  final String mySlot;
  final bool rescheduled;
  final String? notes;

  factory ReadingChapter.fromJson(Map<String, dynamic> json) => ReadingChapter(
        chapterNumber: json['chapter_number'] as int,
        dueDate: DateTime.parse(json['due_date'] as String),
        effectiveDueDate: DateTime.parse(json['effective_due_date'] as String),
        status: _status(json['status'] as String),
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        mySlot: json['my_slot'] as String,
        rescheduled: json['rescheduled'] as bool,
        notes: json['notes'] as String?,
      );

  static ChapterStatus _status(String s) => switch (s) {
        'done' => ChapterStatus.done,
        'missed' => ChapterStatus.missed,
        'rescheduled' => ChapterStatus.rescheduled,
        _ => ChapterStatus.pending,
      };
}
