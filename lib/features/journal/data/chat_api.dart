import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../../../shared/models/streak.dart';
import '../domain/chat_message.dart';
import 'chat_store.dart';

/// A page of messages, or of changes, from the server.
class ChatPage {
  const ChatPage(this.entries, this.hasMore, this.rev, this.receipts);

  final List<Json> entries;
  final bool hasMore;
  final int rev;
  final Map<int, Receipt> receipts;

  factory ChatPage.fromJson(Json json) => ChatPage(
        (json['entries'] as List).cast<Json>(),
        json['has_more'] as bool,
        json['rev'] as int,
        {
          for (final r in json['receipts'] as List)
            r['user_id'] as int: Receipt.fromJson(r as Json),
        },
      );
}

class ChatApi {
  ChatApi(this._dio, {Dio? uploads}) : _uploads = uploads ?? createFileDio();

  final Dio _dio;

  /// Uploads go straight to the file host, without our access token.
  final Dio _uploads;

  /// Messages older than [before], newest first.
  Future<ChatPage> history({int? before, int limit = 50}) =>
      _page('/journal/entries', {'limit': limit, 'before': ?before});

  /// Changes that came after number [after], in order.
  Future<ChatPage> changes(int after) =>
      _page('/journal/sync', {'after': after});

  Future<ChatPage> _page(String path, Json query) async => ChatPage.fromJson(
      (await _dio.get<Json>(path, queryParameters: query)).data!);

  Future<Json> send(Json message) async =>
      (await _dio.post<Json>('/journal/entries', data: message)).data!;

  Future<Json> entry(int id) async =>
      (await _dio.get<Json>('/journal/entries/$id')).data!;

  Future<Json> edit(int id, String text) async =>
      (await _dio.patch<Json>('/journal/entries/$id', data: {'text': text}))
          .data!;

  Future<void> delete(int id) => _dio.delete('/journal/entries/$id');

  Future<Json> react(int id, String? emoji) async {
    final path = '/journal/entries/$id/reaction';
    final response = emoji == null
        ? await _dio.delete<Json>(path)
        : await _dio.put<Json>(path, data: {'emoji': emoji});
    return response.data!;
  }

  Future<void> report(Receipt receipt) =>
      _dio.put('/journal/receipts', data: receipt.toJson());

  Future<List<Json>> search(String text) async =>
      (await _dio.get<List>('/journal/search', queryParameters: {'q': text}))
          .data!
          .cast<Json>();

  /// Uploads one file and returns the reference to put in the message.
  Future<String> upload(
    List<int> bytes, {
    required String name,
    required bool isImage,
    void Function(double progress)? onProgress,
  }) async {
    final signed = (await _dio.post<Json>('/journal/media/sign',
            data: {'kind': isImage ? 'image' : 'audio'}))
        .data!;
    await _uploads.post(
      signed['url'] as String,
      data: FormData.fromMap({
        ...signed['fields'] as Json,
        'file': MultipartFile.fromBytes(bytes, filename: name),
      }),
      onSendProgress: (sent, total) {
        if (total > 0) onProgress?.call(sent / total);
      },
    );
    return signed['ref'] as String;
  }

  Future<Streak> streak() async =>
      Streak.fromJson((await _dio.get<Json>('/journal/streak')).data!);

  Future<StreakCalendar> streakCalendar({int? month, int? year}) async =>
      StreakCalendar.fromJson((await _dio.get<Json>('/journal/streak/calendar',
              queryParameters: {'month': ?month, 'year': ?year}))
          .data!);
}
