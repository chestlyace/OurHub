import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/features/journal/data/journal_providers.dart';
import 'package:ourhub/features/journal/data/journal_realtime_service.dart';
import 'package:ourhub/features/journal/data/journal_repository.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';

import '../../support/fake_server.dart';

Map<String, dynamic> _json(int id) => {
      'id': id,
      'couple_id': 1,
      'author_id': 1,
      'author_name': 'Alice',
      'text': 'Entry $id',
      'image_urls': [],
      'created_at': '2026-12-31T12:00:00Z',
    };

void main() {
  /// IDs on the server, newest first.
  late List<int> stored;
  late FakeServer server;
  late StreamController<JournalRealtimeEvent> live;
  late ProviderContainer container;
  late JournalFeedNotifier feed;

  setUp(() async {
    stored = [];
    server = FakeServer({
      'GET /journal/entries': (RequestOptions r) {
        final page = r.queryParameters['page'] as int;
        final perPage = r.queryParameters['per_page'] as int;
        final rows = stored.skip((page - 1) * perPage).take(perPage);
        return {
          'entries': [for (final id in rows) _json(id)],
          'has_more': stored.length > page * perPage,
          'page': page,
          'total': stored.length,
        };
      },
    });
    live = StreamController.broadcast();
    container = ProviderContainer(overrides: [
      apiClientProvider.overrideWithValue(server.dio),
      journalRealtimeProvider.overrideWith((ref) => live.stream),
    ]);
    container.listen(journalFeedProvider, (_, _) {});
    feed = container.read(journalFeedProvider.notifier);
  });
  tearDown(() {
    container.dispose();
    live.close();
  });

  List<int> shown() =>
      container.read(journalFeedProvider).value!.map((e) => e.id).toList();

  List<int> newestFirst(int count) =>
      List.generate(count, (i) => count - i);

  test('an entry added after posting and by the live update shows once',
      () async {
    await feed.refresh();
    feed.prependEntry(JournalEntry.fromJson(_json(1)));
    feed.prependEntry(JournalEntry.fromJson(_json(1)));
    feed.prependEntry(JournalEntry.fromJson(_json(2)));
    expect(shown(), [2, 1]);
  });

  test('older entries load page by page until none are left', () async {
    stored = newestFirst(45);
    await feed.refresh();
    expect(shown(), hasLength(20));
    await feed.loadMore();
    await feed.loadMore();
    await feed.loadMore();
    expect(shown(), stored);
  });

  test('entries added or deleted meanwhile are neither repeated nor skipped',
      () async {
    stored = newestFirst(60);
    await feed.refresh();

    stored = [62, 61, ...stored];
    feed.prependEntry(JournalEntry.fromJson(_json(61)));
    feed.prependEntry(JournalEntry.fromJson(_json(62)));
    await feed.loadMore();
    expect(shown(), stored.take(shown().length));

    stored = [...stored]..remove(55);
    feed.removeEntry(55);
    await feed.loadMore();
    await feed.loadMore();
    await feed.loadMore();
    expect(shown(), stored);
  });

  test('failing to load more keeps what is shown', () async {
    stored = newestFirst(30);
    await feed.refresh();
    server.failing.add('GET /journal/entries');
    await feed.loadMore();
    expect(shown(), hasLength(20));
    server.failing.clear();
    await feed.loadMore();
    expect(shown(), stored);
  });

  test('entries missed while disconnected appear after reconnecting', () async {
    stored = [2, 1];
    await feed.refresh();
    stored = [4, 3, 2, 1];
    live.add(const JournalRealtimeEvent(type: 'reconnected'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(shown(), [4, 3, 2, 1]);

    stored = [5, ...stored];
    live.add(const JournalRealtimeEvent(type: 'reconnected'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(shown(), [5, 4, 3, 2, 1]);
  });

  test('a long absence leaves no gap in the feed', () async {
    stored = newestFirst(5);
    await feed.refresh();
    stored = newestFirst(50);
    live.add(const JournalRealtimeEvent(type: 'reconnected'));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(shown(), stored.take(20));
    await feed.loadMore();
    expect(shown(), stored.take(40));
  });

  test('a live entry outside the chosen filter stays hidden', () async {
    await feed.refresh();
    container.read(journalFilterProvider.notifier).state = JournalFilter(
        from: DateTime.utc(2026, 1, 1), to: DateTime.utc(2026, 1, 2));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    feed.prependEntry(JournalEntry.fromJson(_json(9)));
    expect(shown(), isEmpty);
  });

  test('filter times are sent as exact moments', () async {
    final from = DateTime(2026, 12, 31);
    await JournalRepository(server.dio)
        .listEntries(from: from, to: DateTime(2027));
    final sent = server.requests.last.queryParameters['from'] as String;
    expect(sent, endsWith('Z'));
    expect(DateTime.parse(sent).isAtSameMomentAs(from), isTrue);
  });

  group('filters', () {
    final now = DateTime(2027, 1, 1, 9);

    test('evening ends at midnight', () {
      final evening = JournalFilter.timeOfDay(2, now);
      expect(evening.from, DateTime(2027, 1, 1, 18));
      expect(evening.to, DateTime(2027, 1, 2));
    });

    test('a month still to come this year means last year', () {
      expect(JournalFilter.month(12, now).from, DateTime(2026, 12));
      expect(JournalFilter.month(12, now).to, DateTime(2027));
      expect(JournalFilter.month(1, now).from, DateTime(2027));
    });
  });
}
