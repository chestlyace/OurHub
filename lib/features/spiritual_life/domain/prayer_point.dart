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
    this.doneAt,
    required this.createdAt,
  });

  final int id;
  final int coupleId;
  final int authorId;
  final String? authorName;
  final String title;
  final String? note;
  @override
  final bool aDone;
  @override
  final bool bDone;
  @override
  final String mySlot;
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
        mySlot: json['my_slot'] as String,
        doneAt: json['done_at'] == null
            ? null
            : DateTime.parse(json['done_at'] as String),
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class PrayerPointUpdate {
  const PrayerPointUpdate({this.title, this.note, this.done});
  final String? title;
  final String? note;
  final bool? done;

  Map<String, dynamic> toJson() => {
        if (title != null) 'title': title,
        if (note != null) 'note': note,
        if (done != null) 'done': done,
      };
}
