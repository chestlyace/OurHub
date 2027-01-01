import 'package:dio/dio.dart';

import '../domain/news.dart';

/// Announces what the partner did while the app is not in front. Like
/// `BackgroundChat`, it only asks the server.
class BackgroundNews {
  BackgroundNews({
    required this.dio,
    required this.enabled,
    required this.showsText,
    required this.lastSeen,
    required this.show,
  });

  final Dio dio;
  final Future<bool> Function() enabled;
  final Future<bool> Function() showsText;

  /// The last news that the app itself had when it was in front.
  final Future<int?> Function() lastSeen;
  final Future<void> Function(News news, String text) show;

  int? _newest;

  Future<void> catchUp() async {
    final seen = await lastSeen();
    final newest = _newest;
    final known = newest == null || (seen ?? 0) > newest ? seen : newest;
    final response = await dio.get<Map<String, dynamic>>('/news',
        queryParameters: {'after': ?known});
    final answer = response.data!;
    _newest = answer['last_id'] as int?;
    // The first time, everything of the last week would be announced.
    if (known == null) return;
    for (final item in answer['news'] as List) {
      await _announce(News.fromJson(item as Map<String, dynamic>));
    }
  }

  /// [quiet] when the user is looking at the app on another device.
  Future<void> receive(Map<String, dynamic> json, {required bool quiet}) async {
    final news = News.fromJson(json);
    _newest = news.id;
    if (!quiet) await _announce(news);
  }

  Future<void> _announce(News news) async {
    if (!await enabled()) return;
    await show(news, news.wording(showText: await showsText()));
  }
}
