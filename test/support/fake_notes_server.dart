import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:dio/dio.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';

/// Stores notes the way the real server does: every change gets the next
/// number, and one made on an older page is sent back. Requests and answers
/// can be lost with [lossRate].
class FakeNotesServer implements HttpClientAdapter {
  FakeNotesServer({this.lossRate = 0, int seed = 1}) : _random = Random(seed);

  final Random _random;
  double lossRate;
  bool offline = false;

  /// Answers this status to "METHOD /path" instead, when it returns one.
  int? Function(RequestOptions request, Json? body)? refuse;

  /// Called for every change or comment, like the live connection.
  final onNews = <void Function(Json message)>[];

  final changes = <Json>[];
  final comments = <String, Json>{};
  final calls = <String>[];
  final uploads = <String>[];
  int rev = 0;
  int userId = 1;

  Dio dioFor(int user) =>
      Dio(BaseOptions(headers: {'user': user}))..httpClientAdapter = this;

  List<Json> changesOf(String page) =>
      changes.where((c) => c['page_id'] == page).toList();

  Delta contentOf(String page) => changesOf(page).fold(Delta(),
      (all, c) => all.compose(deltaFromJson(c['delta'] as String)));

  Json propsOf(String page) =>
      {for (final c in changesOf(page)) ...c['props'] as Json};

  int revOf(String page) =>
      (changesOf(page).lastOrNull?['rev'] as int?) ?? 0;

  /// Changes a page as if [author] had done it from another device.
  Json change(String page,
      {Delta? delta, Json props = const {}, int author = 2, String? clientId}) {
    final change = {
      'page_id': page,
      'rev': ++rev,
      'client_id': clientId ?? 'server-$rev',
      'author_id': author,
      'delta': deltaToJson(delta ?? Delta()),
      'props': props,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    changes.add(change);
    _announce({'type': 'note_change', 'change': change});
    return change;
  }

  void _announce(Json message) {
    final text = jsonEncode(message);
    for (final listener in onNews) {
      listener(jsonDecode(text) as Json);
    }
  }

  Json _comment(Json comment) {
    comment['rev'] = ++rev;
    comments[comment['id'] as String] = comment;
    _announce({'type': 'note_comment', 'comment': comment});
    return comment;
  }

  Json comment(String page, String text,
          {required String id, String? parent, int author = 2, String quote = ''}) =>
      _comment({
        'id': id,
        'page_id': page,
        'parent_id': parent,
        'author_id': author,
        'text': text,
        'quote': quote,
        'resolved': false,
        'deleted': false,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      });

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (options.data is FormData) await requestStream?.drain<void>();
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
    final (code, answer) = status == null
        ? _answer(options, body)
        : (status, {'detail': 'Refused with $status'});
    final text = jsonEncode(answer);
    mayGetLost();
    return ResponseBody.fromString(text, code, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  (int, Object?) _answer(RequestOptions options, Json? body) {
    final user = options.headers['user'] as int? ?? userId;
    final path = options.path;
    final id = path.split('/').elementAtOrNull(3) ?? '';
    switch ((options.method, path)) {
      case ('GET', '/notes/pages'):
        final pages = {for (final c in changes) c['page_id'] as String};
        return (
          200,
          {
            'pages': [
              for (final page in pages)
                {
                  'id': page,
                  'rev': revOf(page),
                  'content': deltaToJson(contentOf(page)),
                  'props': propsOf(page),
                  'created_by': changesOf(page).first['author_id'],
                  'created_at': changesOf(page).first['created_at'],
                  'updated_by': changesOf(page).last['author_id'],
                  'updated_at': changesOf(page).last['created_at'],
                },
            ],
            'comments': comments.values.toList(),
            'rev': rev,
          },
        );
      case ('GET', '/notes/sync'):
        final after = options.queryParameters['after'] as int;
        const limit = 7;
        final found = [
          for (final c in changes) (c['rev'] as int, 'changes', c),
          for (final c in comments.values) (c['rev'] as int, 'comments', c),
        ].where((f) => f.$1 > after).toList()
          ..sort((a, b) => a.$1.compareTo(b.$1));
        final more = found.length > limit;
        final page = found.take(limit);
        return (
          200,
          {
            for (final kind in ['changes', 'comments'])
              kind: [
                for (final f in page)
                  if (f.$2 == kind) f.$3
              ],
            'rev': more ? page.last.$1 : rev,
            'has_more': more,
          },
        );
      case ('POST', '/notes/comments'):
        final known = comments[body!['id']];
        return (
          200,
          known ??
              comment(body['page_id'] as String, body['text'] as String,
                  id: body['id'] as String,
                  parent: body['parent_id'] as String?,
                  author: user,
                  quote: body['quote'] as String),
        );
      case ('GET', _) when path.endsWith('/history'):
        return (
          200,
          {
            'versions': [
              for (final change in changesOf(id).reversed)
                {
                  'rev': change['rev'],
                  'author_id': change['author_id'],
                  'ended_at': change['created_at'],
                },
            ],
          },
        );
      case ('GET', _) when path.contains('/versions/'):
        String at(int rev) => deltaToJson(changesOf(id)
            .where((c) => (c['rev'] as int) <= rev)
            .fold(Delta(),
                (all, c) => all.compose(deltaFromJson(c['delta'] as String))));
        return (
          200,
          {
            'content': at(int.parse(path.split('/').last)),
            'previous': at(options.queryParameters['before'] as int? ?? 0),
          },
        );
      case ('PATCH', _):
        return (200, _comment({...comments[id]!, ...body!}));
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
      case ('POST', _) when path.endsWith('/changes'):
        final known = changesOf(id)
            .where((c) => c['client_id'] == body!['client_id'])
            .firstOrNull;
        if (known != null) return (200, known);
        final base = body!['base'] as int;
        if (base < revOf(id)) {
          return (
            409,
            {
              'changes': [
                for (final c in changesOf(id))
                  if ((c['rev'] as int) > base) c
              ]
            },
          );
        }
        final delta = deltaFromJson(body['delta'] as String);
        final after = contentOf(id).compose(delta).toList();
        if (base != revOf(id) ||
            body['delta'].toString().contains('local:') ||
            after.any((op) => !op.isInsert) ||
            !'${after.lastOrNull?.data}'.endsWith('\n')) {
          return (422, {'detail': 'The change could not be applied'});
        }
        return (
          200,
          change(id,
              delta: delta,
              props: body['props'] as Json,
              author: user,
              clientId: body['client_id'] as String),
        );
    }
    return (404, {'detail': 'No ${options.method} $path'});
  }

  @override
  void close({bool force = false}) {}
}
