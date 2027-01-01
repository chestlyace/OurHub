import 'package:flutter/foundation.dart';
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
    ref.listen(journalFilterProvider, (_, _) => notifier.loadFirstPage());
    ref.listen<AsyncValue<JournalRealtimeEvent>>(journalRealtimeProvider,
        (prev, next) {
      next.whenData((event) => switch (event.type) {
            'new_entry' => notifier.addLive(event.entryId!),
            'reconnected' => notifier.catchUp(),
            _ => null,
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

  static const _perPage = 20;

  final Ref _ref;
  bool _hasMore = true;
  bool _isLoadingMore = false;

  /// Counts the times the feed was replaced, so that an answer to an earlier
  /// request is not mixed into a newer feed.
  int _generation = 0;

  JournalRepository get _repo => _ref.read(journalRepositoryProvider);
  JournalFilter get _filter => _ref.read(journalFilterProvider);

  Future<JournalListResponse> _fetch(int page) => _repo.listEntries(
      page: page, perPage: _perPage, from: _filter.from, to: _filter.to);

  Future<void> loadFirstPage() async {
    state = const AsyncValue.loading();
    try {
      await refresh();
    } catch (e, st) {
      if (mounted) state = AsyncValue.error(e, st);
    }
  }

  /// Loads the newest entries again, keeping the current ones on screen until
  /// then. Throws when that fails.
  Future<void> refresh() async {
    final generation = ++_generation;
    final JournalListResponse result;
    try {
      result = await _fetch(1);
    } catch (_) {
      if (generation != _generation) return;
      rethrow;
    }
    if (generation == _generation) _replaceWith(result);
  }

  /// Adds the next page of older entries. A failure is not reported: the
  /// screen asks again on the next scroll.
  Future<void> loadMore() async {
    final loaded = state.valueOrNull;
    if (_isLoadingMore || !_hasMore || loaded == null) return;
    final generation = _generation;
    _isLoadingMore = true;
    try {
      // Counted from what is shown, because entries added or deleted since the
      // last page have moved the later ones.
      final result = await _fetch(loaded.length ~/ _perPage + 1);
      if (generation != _generation || !mounted) return;
      _hasMore = result.hasMore;
      state = state.whenData(
          (entries) => [...entries, ..._missingFrom(entries, result.entries)]);
    } catch (e) {
      debugPrint('Could not load older entries: $e');
    } finally {
      _isLoadingMore = false;
    }
  }

  /// Adds what was posted while the live connection was down.
  Future<void> catchUp() async {
    final generation = _generation;
    try {
      final result = await _fetch(1);
      if (generation != _generation || !mounted) return;
      final entries = state.valueOrNull ?? const [];
      final missing = _missingFrom(entries, result.entries);
      if (missing.length < result.entries.length) {
        state = AsyncValue.data([...missing, ...entries]);
      } else {
        // Nothing in common, so there may be more in between.
        _generation++;
        _replaceWith(result);
      }
      _ref.invalidate(journalStreakProvider);
    } catch (e) {
      debugPrint('Could not catch up with the journal: $e');
    }
  }

  Future<void> addLive(int entryId) async {
    try {
      final entry = await _repo.getEntry(entryId);
      if (mounted) prependEntry(entry);
    } catch (e) {
      debugPrint('Could not load a new entry: $e');
    }
  }

  void prependEntry(JournalEntry entry) {
    _ref.invalidate(journalStreakProvider);
    if (!_filter.includes(entry.createdAt)) return;
    // Your own new entry arrives twice: from posting it and from the live update.
    state = state
        .whenData((entries) => [..._missingFrom(entries, [entry]), ...entries]);
  }

  void removeEntry(int entryId) {
    _ref.invalidate(journalStreakProvider);
    state = state.whenData(
        (entries) => entries.where((e) => e.id != entryId).toList());
  }

  void _replaceWith(JournalListResponse result) {
    if (!mounted) return;
    _hasMore = result.hasMore;
    state = AsyncValue.data(result.entries);
  }

  static List<JournalEntry> _missingFrom(
      List<JournalEntry> entries, List<JournalEntry> candidates) {
    final known = {for (final e in entries) e.id};
    return candidates.where((e) => !known.contains(e.id)).toList();
  }
}
