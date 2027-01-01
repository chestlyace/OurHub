import 'dart:convert';

class VoiceInfo {
  const VoiceInfo({required this.duration, this.waveform = const []});

  final Duration duration;

  /// Loudness from 0 to 100, evenly spread over the recording.
  final List<int> waveform;

  factory VoiceInfo.fromJson(Map<String, dynamic> json) => VoiceInfo(
        duration: Duration(milliseconds: json['duration_ms'] as int),
        waveform: (json['waveform'] as List?)?.cast<int>() ?? const [],
      );

  Map<String, dynamic> toJson() =>
      {'duration_ms': duration.inMilliseconds, 'waveform': waveform};
}

/// One entry of the conversation, as the server sends it and the device keeps it.
class ChatMessage {
  const ChatMessage({
    required this.localId,
    this.id,
    this.rev = 0,
    required this.authorId,
    this.authorName,
    this.authorColor,
    this.text = '',
    this.mood,
    this.voiceRef,
    this.voice,
    this.imageRefs = const [],
    this.imageSizes = const [],
    this.replyToId,
    this.reactions = const {},
    required this.createdAt,
    this.editedAt,
    this.deleted = false,
    this.sendError,
  });

  /// The ID this device, or the one that wrote it, gave the message.
  final String localId;

  /// The server's ID, which is also its place in the conversation. Null until
  /// the server has stored it.
  final int? id;

  /// The number of its last change.
  final int rev;
  final int authorId;
  final String? authorName;
  final String? authorColor;
  final String text;
  final String? mood;
  final String? voiceRef;
  final VoiceInfo? voice;
  final List<String> imageRefs;
  final List<({int width, int height})> imageSizes;
  final int? replyToId;

  /// Emoji by the user who reacted.
  final Map<int, String> reactions;
  final DateTime createdAt;
  final DateTime? editedAt;
  final bool deleted;

  /// Why the server refused it. Null while it is sent or still on its way.
  final String? sendError;

  bool get isPending => id == null && sendError == null;

  factory ChatMessage.fromJson(Map<String, dynamic> json, {String? sendError}) {
    final media = json['media'] as Map<String, dynamic>?;
    final id = json['id'] as int?;
    return ChatMessage(
      localId: json['client_id'] as String? ?? 's$id',
      id: id,
      rev: json['rev'] as int? ?? 0,
      authorId: json['author_id'] as int,
      authorName: json['author_name'] as String?,
      authorColor: json['author_favorite_color'] as String?,
      text: json['text'] as String,
      mood: json['mood'] as String?,
      voiceRef: json['voice_url'] as String?,
      voice: switch (media?['voice']) {
        final Map<String, dynamic> voice => VoiceInfo.fromJson(voice),
        _ => null,
      },
      imageRefs: (json['image_urls'] as List?)?.cast<String>() ?? const [],
      imageSizes: [
        for (final size in media?['images'] as List? ?? const [])
          (width: size['width'] as int, height: size['height'] as int),
      ],
      replyToId: json['reply_to_id'] as int?,
      reactions: {
        for (final r in json['reactions'] as List? ?? const [])
          r['user_id'] as int: r['emoji'] as String,
      },
      createdAt: DateTime.parse(json['created_at'] as String),
      editedAt: switch (json['edited_at']) {
        final String time => DateTime.parse(time),
        _ => null,
      },
      deleted: json['deleted'] as bool? ?? false,
      sendError: sendError,
    );
  }
}

/// A file chosen or recorded on this device, not uploaded yet.
class Attachment {
  const Attachment.image(this.bytes,
      {required this.name, required int this.width, required int this.height})
      : voice = null;
  const Attachment.voice(this.bytes, {required this.name, required VoiceInfo this.voice})
      : width = null,
        height = null;

  final List<int> bytes;
  final String name;
  final int? width;
  final int? height;
  final VoiceInfo? voice;
}

/// What an unsent message contains.
class Draft {
  const Draft({
    this.text = '',
    this.mood,
    this.images = const [],
    this.voice,
    this.replyTo,
  });

  final String text;
  final String? mood;
  final List<Attachment> images;
  final Attachment? voice;
  final ChatMessage? replyTo;

  bool get isEmpty =>
      text.trim().isEmpty && mood == null && images.isEmpty && voice == null;
}

/// How far someone has received and read the conversation.
class Receipt {
  const Receipt({this.deliveredId = 0, this.readId = 0});

  final int deliveredId;
  final int readId;

  factory Receipt.fromJson(Map<String, dynamic> json) => Receipt(
        deliveredId: json['delivered_id'] as int,
        readId: json['read_id'] as int,
      );

  Map<String, dynamic> toJson() =>
      {'delivered_id': deliveredId, 'read_id': readId};

  /// Positions only move forward, whatever order the news arrives in.
  Receipt merge(Receipt other) => Receipt(
        deliveredId:
            deliveredId > other.deliveredId ? deliveredId : other.deliveredId,
        readId: readId > other.readId ? readId : other.readId,
      );

  @override
  bool operator ==(Object other) =>
      other is Receipt &&
      other.deliveredId == deliveredId &&
      other.readId == readId;

  @override
  int get hashCode => Object.hash(deliveredId, readId);
}

Map<int, Receipt> receiptsFromJson(String? json) => {
      for (final r in jsonDecode(json ?? '[]') as List)
        r['user_id'] as int: Receipt.fromJson(r as Map<String, dynamic>),
    };

String receiptsToJson(Map<int, Receipt> receipts) => jsonEncode([
      for (final MapEntry(:key, :value) in receipts.entries)
        {'user_id': key, ...value.toJson()},
    ]);
