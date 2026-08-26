class PrayerPoint {
  const PrayerPoint({
    required this.id,
    required this.coupleId,
    required this.authorId,
    this.authorName,
    required this.title,
    this.note,
    required this.aDone,
    required this.bDone,
    this.doneAt,
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String title;
  final String? note;
  final bool aDone;
  final bool bDone;
  final DateTime? doneAt;
  final DateTime createdAt;

  bool get done => aDone && bDone;

  factory PrayerPoint.fromJson(Map<String, dynamic> json) => PrayerPoint(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        authorId: json['author_id'] as int,
        authorName: json['author_name'] as String?,
        title: json['title'] as String,
        note: json['note'] as String?,
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        doneAt: json['done_at'] == null
            ? null
            : DateTime.parse(json['done_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
      );

  PrayerPoint copyWith({
    int? id,
    int? coupleId,
    int? authorId,
    String? authorName,
    String? title,
    String? note,
    bool? aDone,
    bool? bDone,
    DateTime? doneAt,
    DateTime? createdAt,
  }) =>
      PrayerPoint(
        id: id ?? this.id,
        coupleId: coupleId ?? this.coupleId,
        authorId: authorId ?? this.authorId,
        authorName: authorName ?? this.authorName,
        title: title ?? this.title,
        note: note ?? this.note,
        aDone: aDone ?? this.aDone,
        bDone: bDone ?? this.bDone,
        doneAt: doneAt ?? this.doneAt,
        createdAt: createdAt ?? this.createdAt,
      );
}

class PrayerPointUpdate {
  const PrayerPointUpdate({this.title, this.note, this.done, this.aDone, this.bDone});
  final String? title;
  final String? note;
  final bool? done;
  final bool? aDone;
  final bool? bDone;

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (note != null) 'note': note,
        if (done != null) 'done': done,
        if (aDone != null) 'a_done': aDone,
        if (bDone != null) 'b_done': bDone,
      };
}
