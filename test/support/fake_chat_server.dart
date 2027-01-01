import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';

/// Stores a conversation the way the real server does: every change gets the
/// next number. Requests and answers can be lost with [lossRate].
class FakeChatServer implements HttpClientAdapter {
  FakeChatServer({this.lossRate = 0, int seed = 1}) : _random = Random(seed);

  final Random _random;
  double lossRate;
  bool offline = false;

  /// Answers this status to "METHOD /path" instead, when it returns one.
  int? Function(RequestOptions request, Json? body)? refuse;

  /// Called for every changed entry, like the live connection.
  void Function(Json entry)? onEntry;

  final entries = <Json>[];
  final receipts = <int, Json>{};
  final calls = <String>[];
  final uploads = <String>[];
  int rev = 0;
  int userId = 1;

  Dio dioFor(int user) => Dio(BaseOptions(headers: {'user': user}))
    ..httpClientAdapter = this;

  /// Adds an entry as if [author] had sent it from another device.
  Json add(String text,
      {int author = 2, DateTime? at, Map<String, Object?> extra = const {}}) {
    final entry = <String, dynamic>{
      'id': entries.length + 1,
      'client_id': null,
      'author_id': author,
      'author_name': author == 1 ? 'Ana' : 'Ben',
      'author_favorite_color': author == 1 ? '#FF6B6B' : '#4D96FF',
      'text': text,
      'mood': null,
      'voice_url': null,
      'image_urls': <String>[],
      'media': null,
      'reply_to_id': null,
      'reactions': <Json>[],
      'created_at': (at ?? DateTime.now()).toUtc().toIso8601String(),
      'edited_at': null,
      'deleted': false,
      ...extra,
    };
    entries.add(entry);
    _changed(entry);
    return entry;
  }

  void change(int id, Json values) => _changed(_entry(id)!..addAll(values));

  void _changed(Json entry) {
    entry['rev'] = ++rev;
    onEntry?.call(jsonDecode(jsonEncode(entry)) as Json);
  }

  Json? _entry(int id) => entries.where((e) => e['id'] == id).firstOrNull;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.data is FormData) {
      await requestStream?.drain<void>();
    }
    void mayGetLost() {
      if (offline || _random.nextDouble() < lossRate) {
        throw DioException.connectionError(
            requestOptions: options, reason: 'lost');
      }
    }

    mayGetLost();
    calls.add('${options.method} ${options.path}');
    final body = options.data is Map ? options.data as Json : null;
    final status = refuse?.call(options, body);
    final answer = status == null
        ? _answer(options, body)
        : (status, {'detail': 'Refused with $status'});
    final text = jsonEncode(answer.$2);
    mayGetLost();
    return ResponseBody.fromString(text, answer.$1, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  (int, Object?) _answer(RequestOptions options, Json? body) {
    final user = options.headers['user'] as int? ?? userId;
    final query = options.queryParameters;
    final path = options.path;
    final id = int.tryParse(path.split('/').elementAtOrNull(3) ?? '');
    Json page(List<Json> found, bool more, int rev) => {
          'entries': found,
          'has_more': more,
          'rev': rev,
          'receipts': receipts.values.toList(),
        };

    switch ((options.method, path)) {
      case ('POST', '/journal/entries'):
        final sent = entries
            .where((e) => e['client_id'] == body!['client_id'])
            .firstOrNull;
        return (
          201,
          sent ?? add(body!['text'] as String, author: user, extra: body),
        );
      case ('GET', '/journal/entries'):
        final limit = query['limit'] as int;
        final older = [
          for (final e in entries.reversed)
            if (!(e['deleted'] as bool) &&
                (e['id'] as int) < (query['before'] as int? ?? 1 << 40))
              e,
        ];
        return (200, page(older.take(limit).toList(), older.length > limit, rev));
      case ('GET', '/journal/sync'):
        final changed = [
          for (final e in entries)
            if ((e['rev'] as int) > (query['after'] as int)) e,
        ]..sort((a, b) => (a['rev'] as int).compareTo(b['rev'] as int));
        final found = changed.take(200).toList();
        final more = changed.length > 200;
        return (200, page(found, more, more ? found.last['rev'] as int : rev));
      case ('PUT', '/journal/receipts'):
        int furthest(String key) => max(
            body![key] as int, receipts[user]?[key] as int? ?? 0);
        receipts[user] = {
          'user_id': user,
          'delivered_id': furthest('delivered_id'),
          'read_id': furthest('read_id'),
        };
        return (200, receipts[user]);
      case ('GET', '/journal/streak'):
        return (200, {'current_streak': 4, 'longest_streak': 9});
      case ('POST', '/journal/media/sign'):
        return (
          200,
          {
            'url': 'https://files.test/upload',
            'fields': {'signature': 'x'},
            'ref': 'twofold/1/${uploads.length}',
          },
        );
      case ('POST', 'https://files.test/upload'):
        uploads.add('twofold/1/${uploads.length}');
        return (200, {});
      case ('GET', '/journal/search'):
        final q = (query['q'] as String).toLowerCase();
        return (
          200,
          [
            for (final e in entries.reversed)
              if ((e['text'] as String).toLowerCase().contains(q)) e,
          ],
        );
    }
    final entry = id == null ? null : _entry(id);
    if (entry == null || entry['deleted'] as bool) {
      return options.method == 'DELETE' && entry != null
          ? (204, null)
          : (404, {'detail': 'Not found'});
    }
    switch (options.method) {
      case 'PATCH':
        _changed(entry
          ..['text'] = body!['text']
          ..['edited_at'] = DateTime.now().toUtc().toIso8601String());
      case 'DELETE' when !path.endsWith('/reaction'):
        _changed(entry
          ..['text'] = ''
          ..['deleted'] = true);
        return (204, null);
      case 'PUT' || 'DELETE':
        entry['reactions'] = [
          for (final r in entry['reactions'] as List)
            if (r['user_id'] != user) r,
          if (body != null) {'user_id': user, 'emoji': body['emoji']},
        ];
        _changed(entry);
    }
    return (200, entry);
  }

  @override
  void close({bool force = false}) {}
}
