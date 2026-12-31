import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/journal_entry.dart';
import 'journal_repository.dart';
import 'journal_realtime_service.dart';

final journalFilterProvider = StateProvider<JournalFilter>((ref) {
  return const JournalFilter();
});

final journalStreakProvider = FutureProvider<JournalStreak>((ref) async {
  final repo = ref.watch(journalRepositoryProvider);
  return repo.getStreak();
});

final journalFeedProvider =
    StateNotifierProvider<JournalFeedNotifier, AsyncValue<List<JournalEntry>>>(
  (ref) {
    final notifier = JournalFeedNotifier(ref);
    ref.listen<JournalFilter>(journalFilterProvider, (prev, next) {
      if (prev != next) {
        notifier.applyFilter(next);
      }
    });
    ref.listen<AsyncValue<JournalRealtimeEvent>>(journalRealtimeProvider,
        (prev, next) {
      next.whenData((event) async {
        if (event.type == 'new_entry') {
          try {
            final repo = ref.read(journalRepositoryProvider);
            final entry = await repo.getEntry(event.entryId);
            notifier.prependEntry(entry);
          } catch (_) {
            // Entry fetch failed; will be included in next refresh
          }
        }
      });
    });
    return notifier;
  },
);

class JournalFeedNotifier extends StateNotifier<AsyncValue<List<JournalEntry>>> {
  JournalFeedNotifier(this._ref)
      : super(const AsyncValue.loading()) {
    loadFirstPage();
  }

  final Ref _ref;
  int _currentPage = 1;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  JournalRepository get _repo => _ref.read(journalRepositoryProvider);
  JournalFilter get _filter => _ref.read(journalFilterProvider);

  Future<void> loadFirstPage() async {
    _currentPage = 1;
    _hasMore = true;
    state = const AsyncValue.loading();
    try {
      final result = await _repo.listEntries(
        page: 1,
        from: _filter.from,
        to: _filter.to,
      );
      _hasMore = result.hasMore;
      state = AsyncValue.data(result.entries);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> loadMore() async {
    if (_isLoadingMore || !_hasMore) return;
    _isLoadingMore = true;
    try {
      final nextPage = _currentPage + 1;
      final result = await _repo.listEntries(
        page: nextPage,
        from: _filter.from,
        to: _filter.to,
      );
      _currentPage = nextPage;
      _hasMore = result.hasMore;
      state = state.whenData((entries) => [...entries, ...result.entries]);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    } finally {
      _isLoadingMore = false;
    }
  }

  void prependEntry(JournalEntry entry) {
    // Your own new entry arrives twice: from posting it and from the live update.
    state = state.whenData((entries) => entries.any((e) => e.id == entry.id)
        ? entries
        : [entry, ...entries]);
  }

  Future<void> refresh() async {
    await loadFirstPage();
  }

  Future<void> applyFilter(JournalFilter filter) async {
    _currentPage = 1;
    _hasMore = true;
    state = const AsyncValue.loading();
    try {
      final result = await _repo.listEntries(
        page: 1,
        from: filter.from,
        to: filter.to,
      );
      _hasMore = result.hasMore;
      state = AsyncValue.data(result.entries);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }
}
