import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/live_changes.dart';
import '../../../core/providers/live_notifier.dart';
import '../domain/news.dart';

/// Where the app keeps the last news it had while it was in front, so that the
/// background connection doesn't announce it again.
String newsSeenKey(int userId) => 'news_seen_$userId';

/// What the partner did in the last week, the newest first.
final newsProvider =
    StateNotifierProvider<NewsNotifier, AsyncValue<List<News>>>(
        NewsNotifier.new);

/// The news that arrived just now.
final latestNewsProvider = StateProvider<News?>((ref) => null);

class NewsNotifier extends LiveNotifier<List<News>> {
  NewsNotifier(super.ref) : super(path: '/news', area: LiveArea.everything);

  @override
  List<News> parse(Json json) => [
        for (final item in (json['news'] as List).reversed)
          News.fromJson(item as Json)
      ];

  @override
  void onConfirmed(List<News> value) => unawaited(_remember(value));

  Future<void> _remember(List<News> news) async {
    final userId = ref.read(authStateProvider).userId;
    if (userId == null || news.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
        newsSeenKey(userId), news.map((item) => item.id).reduce(max));
  }

  void receive(Json json) {
    final item = News.fromJson(json);
    ref.read(latestNewsProvider.notifier).state = item;
    unawaited(change(
      now: (news) => [item, ...news.where((n) => n.id != item.id)],
      send: () async {},
    ));
  }

  Future<void> thinkOfYou() =>
      ref.read(apiClientProvider).post<void>('/news/thinking');
}
