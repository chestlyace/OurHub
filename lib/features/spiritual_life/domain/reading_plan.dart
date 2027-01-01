import 'partner_ticks.dart';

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
    this.firstChapter,
    this.today = const [],
    this.behind = 0,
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

  /// The place of its first chapter in the whole Bible, 1 to 1189, or null for
  /// another book.
  final int? firstChapter;

  /// The chapters that are due today.
  final List<ReadingChapter> today;

  /// How many of your own are overdue.
  final int behind;

  ReadingPlan _with(
          {bool? reminderEnabled,
          int? doneChapters,
          List<ReadingChapter>? today,
          int? behind}) =>
      ReadingPlan(
        id: id,
        coupleId: coupleId,
        createdBy: createdBy,
        title: title,
        sourceType: sourceType,
        totalChapters: totalChapters,
        startDate: startDate,
        endDate: endDate,
        reminderEnabled: reminderEnabled ?? this.reminderEnabled,
        doneChapters: doneChapters ?? this.doneChapters,
        progressPct: doneChapters == null
            ? progressPct
            : (doneChapters * 100 / totalChapters).round(),
        firstChapter: firstChapter,
        today: today ?? this.today,
        behind: behind ?? this.behind,
      );

  ReadingPlan withReminder(bool enabled) => _with(reminderEnabled: enabled);

  /// With your own tick at [chapter] set or undone.
  ReadingPlan withMine(ReadingChapter chapter, bool done) {
    final overdue = chapter.effectiveDueDate.isBefore(
        DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day));
    return _with(
      doneChapters: chapter.partnerDone && chapter.mineDone != done
          ? doneChapters + (done ? 1 : -1)
          : null,
      today: [
        for (final c in today)
          c.chapterNumber == chapter.chapterNumber ? c.withMine(done) : c
      ],
      behind: overdue && chapter.mineDone != done
          ? behind + (done ? -1 : 1)
          : null,
    );
  }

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
        firstChapter: json['first_chapter'] as int?,
        today: [
          for (final chapter in json['today'] as List? ?? const [])
            ReadingChapter.fromJson(chapter as Map<String, dynamic>)
        ],
        behind: json['behind'] as int? ?? 0,
      );
}

class ReadingChapter with PartnerTicks {
  const ReadingChapter({
    required this.chapterNumber,
    required this.dueDate,
    required this.effectiveDueDate,
    required this.aDone,
    required this.bDone,
    required this.mySlot,
    required this.rescheduled,
    this.notes,
  });

  final int chapterNumber;
  final DateTime dueDate;
  final DateTime effectiveDueDate;
  @override
  final bool aDone;
  @override
  final bool bDone;
  @override
  final String mySlot;
  final bool rescheduled;
  final String? notes;

  ReadingChapter withMine(bool done) {
    final a = mySlot == 'a' ? done : aDone, b = mySlot == 'b' ? done : bDone;
    return ReadingChapter(
      chapterNumber: chapterNumber,
      dueDate: dueDate,
      effectiveDueDate: effectiveDueDate,
      aDone: a,
      bDone: b,
      mySlot: mySlot,
      rescheduled: rescheduled,
      notes: notes,
    );
  }

  factory ReadingChapter.fromJson(Map<String, dynamic> json) => ReadingChapter(
        chapterNumber: json['chapter_number'] as int,
        dueDate: DateTime.parse(json['due_date'] as String),
        effectiveDueDate: DateTime.parse(json['effective_due_date'] as String),
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        mySlot: json['my_slot'] as String,
        rescheduled: json['rescheduled'] as bool,
        notes: json['notes'] as String?,
      );
}
