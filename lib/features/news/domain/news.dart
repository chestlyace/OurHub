/// Something your partner did, as one sentence.
class News {
  News.fromJson(Map<String, dynamic> json)
      : id = json['id'] as int,
        kind = json['kind'] as String,
        text = json['text'] as String,
        tag = json['tag'] as String,
        createdAt = DateTime.parse(json['created_at'] as String);

  final int id;
  final String kind;
  final String text;

  /// Names what it is about, as in `event-5`.
  final String tag;
  final DateTime createdAt;

  /// What a notification says. Worded like the server's web push
  /// (server/news/router.py).
  String wording({required bool showText}) =>
      showText || kind == 'thinking' ? text : 'Something new in Twofold';
}
