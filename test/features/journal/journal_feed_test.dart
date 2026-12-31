import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/features/journal/data/journal_providers.dart';
import 'package:ourhub/features/journal/data/journal_realtime_service.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';

class _EmptyFeedAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(
          jsonEncode({'entries': [], 'has_more': false, 'page': 1, 'total': 0}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          });

  @override
  void close({bool force = false}) {}
}

JournalEntry _entry(int id) => JournalEntry.fromJson({
      'id': id,
      'couple_id': 1,
      'author_id': 1,
      'author_name': 'Alice',
      'text': 'Hello',
      'image_urls': [],
      'created_at': '2026-12-31T12:00:00Z',
    });

void main() {
  test('an entry added after posting and by the live update shows once',
      () async {
    final container = ProviderContainer(overrides: [
      apiClientProvider
          .overrideWithValue(Dio()..httpClientAdapter = _EmptyFeedAdapter()),
      journalRealtimeProvider.overrideWith((ref) => const Stream.empty()),
    ]);
    addTearDown(container.dispose);
    final feed = container.read(journalFeedProvider.notifier);
    await feed.refresh();

    feed.prependEntry(_entry(1));
    feed.prependEntry(_entry(1));
    feed.prependEntry(_entry(2));

    expect(container.read(journalFeedProvider).value!.map((e) => e.id), [2, 1]);
  });
}
