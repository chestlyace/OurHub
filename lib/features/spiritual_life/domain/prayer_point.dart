import 'partner_ticks.dart';

class PrayerPoint with PartnerTicks {
  const PrayerPoint({
    required this.id,
    required this.coupleId,
    required this.authorId,
    this.authorName,
    required this.title,
    this.note,
    required this.aDone,
    required this.bDone,
    required this.mySlot,
    this.answeredAt,
    this.daysPrayed = 0,
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String title;
  final String? note;

  /// The ticks are about today; tomorrow they are open again.
  @override
  final bool aDone;
  @override
  final bool bDone;
  @override
  final String mySlot;
  final DateTime? answeredAt;

  /// On how many days at least one of you prayed for it.
  final int daysPrayed;
  final DateTime createdAt;

  PrayerPoint _with(
          {bool? aDone,
          bool? bDone,
          int? daysPrayed,
          required DateTime? answeredAt}) =>
      PrayerPoint(
        id: id,
        coupleId: coupleId,
        authorId: authorId,
        authorName: authorName,
        title: title,
        note: note,
        aDone: aDone ?? this.aDone,
        bDone: bDone ?? this.bDone,
        mySlot: mySlot,
        answeredAt: answeredAt,
        daysPrayed: daysPrayed ?? this.daysPrayed,
        createdAt: createdAt,
      );

  PrayerPoint withMine(bool done) => _with(
        aDone: mySlot == 'a' ? done : aDone,
        bDone: mySlot == 'b' ? done : bDone,
        daysPrayed: done == mineDone || partnerDone
            ? daysPrayed
            : daysPrayed + (done ? 1 : -1),
        answeredAt: answeredAt,
      );

  PrayerPoint withAnswered(bool answered) =>
      _with(answeredAt: answered ? DateTime.now() : null);

  factory PrayerPoint.fromJson(Map<String, dynamic> json) => PrayerPoint(
        id: json['id'] as int,
        coupleId: json['couple_id'] as int,
        authorId: json['author_id'] as int,
        authorName: json['author_name'] as String?,
        title: json['title'] as String,
        note: json['note'] as String?,
        aDone: json['a_done'] as bool,
        bDone: json['b_done'] as bool,
        mySlot: json['my_slot'] as String,
        answeredAt: json['answered_at'] == null
            ? null
            : DateTime.parse(json['answered_at'] as String),
        daysPrayed: json['days_prayed'] as int? ?? 0,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class PrayerPointUpdate {
  const PrayerPointUpdate({this.title, this.note, this.done, this.answered});
  final String? title;
  final String? note;
  final bool? done;
  final bool? answered;

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (note != null) 'note': note,
        if (done != null) 'done': done,
        if (answered != null) 'answered': answered,
      };
}
