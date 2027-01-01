import 'package:dio/dio.dart';

import '../domain/note_page.dart';

/// Changes one person made to a page without a long break.
class NoteVersion {
  NoteVersion.fromJson(Json json)
      : rev = json['rev'] as int,
        authorId = json['author_id'] as int?,
        endedAt = DateTime.parse(json['ended_at'] as String).toLocal();

  final int rev;
  final int? authorId;
  final DateTime endedAt;
}

class NotesApi {
  NotesApi(this._dio);

  final Dio _dio;

  /// Everything, for a device that has nothing yet.
  Future<Json> pages() async => (await _dio.get<Json>('/notes/pages')).data!;

  Future<Json> sync(int after) async => (await _dio
          .get<Json>('/notes/sync', queryParameters: {'after': after}))
      .data!;

  /// Sends a change. If the page changed meanwhile, nothing is stored, and the
  /// answer holds the changes this device doesn't have yet.
  Future<({Json? change, List<Json> missing})> send(
    String pageId, {
    required String clientId,
    required int base,
    required String delta,
    required Json props,
  }) async {
    final response = await _dio.post<Json>(
      '/notes/pages/$pageId/changes',
      data: {
        'client_id': clientId,
        'base': base,
        'delta': delta,
        'props': props,
      },
      options: Options(
          validateStatus: (status) =>
              status != null && (status < 300 || status == 409)),
    );
    final data = response.data!;
    return response.statusCode == 409
        ? (change: null, missing: (data['changes'] as List).cast<Json>())
        : (change: data, missing: const <Json>[]);
  }

  /// What the user was told about after change [after]. Without it, only the
  /// number of the last change.
  Future<Json> alerts(int? after) async => (await _dio.get<Json>(
          '/notes/alerts', queryParameters: {'after': ?after}))
      .data!;

  Future<Json> comment(Json comment) async =>
      (await _dio.post<Json>('/notes/comments', data: comment)).data!;

  Future<Json> updateComment(String id, Json values) async =>
      (await _dio.patch<Json>('/notes/comments/$id', data: values)).data!;

  Future<List<NoteVersion>> history(String pageId) async => [
        for (final version
            in (await _dio.get<Json>('/notes/pages/$pageId/history'))
                .data!['versions'] as List)
          NoteVersion.fromJson(version as Json),
      ];

  /// The page as it was after change [rev], and as it was after [before].
  Future<({String content, String previous})> version(
      String pageId, int rev, int? before) async {
    final data = (await _dio.get<Json>('/notes/pages/$pageId/versions/$rev',
            queryParameters: {'before': ?before}))
        .data!;
    return (
      content: data['content'] as String,
      previous: data['previous'] as String,
    );
  }
}
