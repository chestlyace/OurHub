import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../../journal/data/chat_providers.dart';
import '../domain/note_page.dart';
import '../domain/note_reminders.dart';
import 'notes_api.dart';
import 'notes_store.dart';
import 'notes_sync.dart';

final notesApiProvider =
    Provider<NotesApi>((ref) => NotesApi(ref.watch(apiClientProvider)));

/// The notes of the couple that is signed in, or null. They share the chat's
/// database, which [chatSyncProvider] empties when someone else signs in.
final notesSyncProvider = Provider<NotesSync?>((ref) {
  final chat = ref.watch(chatSyncProvider).valueOrNull;
  if (chat == null) return null;
  final sync = NotesSync(
    store: NotesStore(chat.store),
    api: ref.watch(notesApiProvider),
    files: ref.watch(chatApiProvider),
    myId: chat.myId,
  );
  ref.onDispose(sync.dispose);
  return sync;
});

Stream<T> _fromStore<T>(Ref ref, Stream<T> Function(NotesStore store) watch) {
  final sync = ref.watch(notesSyncProvider);
  return sync == null ? const Stream.empty() : watch(sync.store);
}

/// Every page, also deleted ones and templates.
final allNotesProvider = StreamProvider<List<NotePage>>(
    (ref) => _fromStore(ref, (store) => store.watchPages()));

final notesLoadedProvider = StreamProvider<bool>(
    (ref) => _fromStore(ref, (store) => store.watchLoaded()));

final noteProvider = Provider.autoDispose.family<NotePage?, String>((ref, id) =>
    ref
        .watch(allNotesProvider)
        .valueOrNull
        ?.where((page) => page.id == id)
        .firstOrNull);

final _commentsProvider = StreamProvider<List<NoteComment>>(
    (ref) => _fromStore(ref, (store) => store.watchComments()));

final noteCommentsProvider = Provider.autoDispose
    .family<List<NoteComment>, String>((ref, pageId) => [
          for (final comment
              in ref.watch(_commentsProvider).valueOrNull ?? const <NoteComment>[])
            if (comment.pageId == pageId) comment,
        ]);

/// Pages with changes that the server doesn't have yet.
final unsentNotesProvider = StreamProvider<Set<String>>(
    (ref) => _fromStore(ref, (store) => store.watchUnsent()));

/// Null until the pages are known.
final noteRemindersProvider = Provider<List<NoteReminder>?>((ref) {
  final sync = ref.watch(notesSyncProvider);
  final pages = ref.watch(allNotesProvider).valueOrNull;
  return sync == null || pages == null
      ? null
      : noteReminders(pages, sync.myId);
});

/// What went wrong without a place on a page to show it.
final noteProblemsProvider = StreamProvider<String>((ref) =>
    ref.watch(notesSyncProvider)?.problems.stream ?? const Stream.empty());

/// The last thing in the notes to tell the user about while they are here.
final noteAlertProvider = StateProvider<NoteAlert?>((ref) => null);

/// What the partner is doing in the notes.
class NotePresence {
  const NotePresence({
    this.page,
    this.base = -1,
    this.extent = -1,
    this.rev = 0,
    this.writingIn,
  });

  /// The page they have open, and where they are in it at change [rev].
  final String? page;
  final int base;
  final int extent;
  final int rev;
  final String? writingIn;
}

final notePresenceProvider =
    StateNotifierProvider<NotesConnection, NotePresence>((ref) {
  return NotesConnection(
    ref.watch(notesSyncProvider),
    ref.watch(chatConnectionProvider.notifier),
    (alert) => ref.read(noteAlertProvider.notifier).state = alert,
  );
});

/// Takes what the live connection brings about the notes.
class NotesConnection extends StateNotifier<NotePresence> {
  NotesConnection(this._sync, this._connection, this._onAlert)
      : super(const NotePresence()) {
    final sync = _sync;
    if (sync == null) return;
    _messages = _connection.notes.listen(_onMessage);
    unawaited(sync.catchUp());
  }

  static const _writingShown = Duration(seconds: 6);

  final NotesSync? _sync;
  final ChatConnection _connection;
  final void Function(NoteAlert alert) _onAlert;
  StreamSubscription<Json>? _messages;
  Timer? _writing;

  Json? _shown;

  /// Tells the partner where the user is, or that they left.
  void show(Json? note) => _connection.showNote(_shown = note);

  /// Tells them only if no other page was opened since.
  void left(String page) {
    if (_shown?['page'] == page) show(null);
  }

  void _onMessage(Json message) {
    final sync = _sync!;
    switch (message['type']) {
      case 'ready':
        // The server tells next if the partner has a page open.
        _setState(null);
        unawaited(sync.catchUp());
      case 'note_change':
        final change = message['change'] as Json;
        if (change['author_id'] != sync.myId) {
          _setWriting(change['page_id'] as String);
        }
        unawaited(sync.receiveChange(change));
      case 'note_comment':
        unawaited(sync.receiveComment(message['comment'] as Json));
      case 'note_here':
        _setState(message['note'] as Json?);
      case 'note_alert':
        final alert = NoteAlert.fromJson(message['alert'] as Json);
        // Whoever has the page open sees it there.
        if (_shown?['page'] != alert.pageId) _onAlert(alert);
    }
  }

  void _setState(Json? note) {
    final left = state.page != null && note?['page'] != state.page;
    if (left) _writing?.cancel();
    state = NotePresence(
      page: note?['page'] as String?,
      base: note?['base'] as int? ?? -1,
      extent: note?['extent'] as int? ?? -1,
      rev: note?['rev'] as int? ?? 0,
      writingIn: left ? null : state.writingIn,
    );
  }

  void _setWriting(String? page) {
    _writing?.cancel();
    if (page != null) _writing = Timer(_writingShown, () => _setWriting(null));
    state = NotePresence(
      page: state.page,
      base: state.base,
      extent: state.extent,
      rev: state.rev,
      writingIn: page,
    );
  }

  @override
  void dispose() {
    _messages?.cancel();
    _writing?.cancel();
    super.dispose();
  }
}
