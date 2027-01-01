import 'dart:async';
import 'dart:math';

import 'package:dio/dio.dart';

import '../../news/data/background_news.dart';
import '../../notes/data/background_notes.dart';
import '../domain/chat_message.dart';
import '../domain/describe.dart';
import 'chat_api.dart';
import 'chat_providers.dart' show RealtimeFactory;
import 'chat_store.dart' show Json;
import 'journal_realtime_service.dart';

/// Announces new messages while the app is not in front. It runs apart from
/// the app, so it asks the server and never touches the app's own store.
class BackgroundChat {
  BackgroundChat({
    required this.api,
    required this.myId,
    required RealtimeFactory createService,
    required this.showsText,
    required this.show,
    required this.clear,
    this.notes,
    this.news,
    this.newest,
    this.onNewest,
    this.quietDelay = const Duration(seconds: 45),
  }) {
    _service = createService(_onMessage);
  }

  static const _longest = 200;

  final ChatApi api;
  final int myId;

  /// Whether the user wants to see what was written, and not only that.
  final Future<bool> Function() showsText;
  final Future<void> Function(String title, String body) show;
  final Future<void> Function() clear;
  final BackgroundNotes? notes;
  final BackgroundNews? news;

  /// The last message this phone knew of, also before it was restarted.
  int? newest;
  final void Function(int id)? onNewest;

  /// How long to wait with a message for someone who seems to be looking at
  /// another device. The server takes up to 40 seconds to notice a lost one.
  final Duration quietDelay;

  late final JournalRealtimeService _service;
  bool? _appInFront;
  Timer? _later;
  Set<int> _unread = {};
  Future<void> _last = Future.value();

  /// The app has its own connection while it is in front.
  Future<void> setAppInFront(bool inFront) async {
    if (inFront == _appInFront) return;
    _appInFront = inFront;
    if (!inFront) return _service.connect();
    _service.disconnect();
    _unread = {};
    await clear();
  }

  void dispose() {
    _later?.cancel();
    _service.dispose();
  }

  /// One at a time, so that catching up can't overlook what arrives meanwhile.
  void _onMessage(Json message) => _inTurn(() => _handle(message));

  void _inTurn(Future<void> Function() action) =>
      _last = _last.then((_) => action());

  Future<void> _handle(Json message) async {
    try {
      switch (message['type']) {
        case 'ready':
          await _catchUp();
          await notes?.catchUp();
          await news?.catchUp();
        case 'entry':
          await _onEntry(message['entry'] as Json,
              quiet: message['quiet'] as bool? ?? false);
        case 'receipt' when message['user_id'] == myId:
          await _onRead(Receipt.fromJson(message).readId);
        case 'note_alert':
          await notes?.receive(message['alert'] as Json,
              quiet: message['quiet'] as bool? ?? false);
        case 'news':
          await news?.receive(message['item'] as Json,
              quiet: message['quiet'] as bool? ?? false);
      }
    } on DioException {
      // The next connection asks again.
    }
  }

  Future<void> _catchUp() async {
    final page = await api.history();
    final mine = page.receipts[myId] ?? const Receipt();
    final received = [
      for (final entry in page.entries)
        if (entry['author_id'] != myId) ChatMessage.fromJson(entry),
    ];
    _unread = {
      for (final message in received)
        if (message.id! > mine.readId) message.id!,
    };
    final known = newest ?? mine.deliveredId;
    final news = received.where(
        (message) => message.id! > mine.readId && message.id! > known);
    if (news.isNotEmpty) await _announce(news.first);
    if (_unread.isEmpty) await clear();
    await _delivered(
        page.entries.fold(0, (newest, e) => max(newest, e['id'] as int)));
  }

  Future<void> _onEntry(Json entry, {required bool quiet}) async {
    final message = ChatMessage.fromJson(entry);
    final id = message.id!;
    if (message.authorId == myId) return;
    if (message.deleted) {
      if (_unread.remove(id) && _unread.isEmpty) await clear();
      return;
    }
    if (id <= (newest ?? 0)) return; // Edited, or got a reaction.
    _unread.add(id);
    _later?.cancel();
    if (quiet) {
      _later = Timer(quietDelay, () => _inTurn(() => _announce(message)));
    } else {
      await _announce(message);
    }
    await _delivered(id);
  }

  /// On another device of the user.
  Future<void> _onRead(int id) async {
    _unread.removeWhere((unread) => unread <= id);
    if (_unread.isEmpty) await clear();
  }

  /// Worded like the server's web push (server/push/messages.py).
  Future<void> _announce(ChatMessage message) async {
    if (_appInFront != false || !_unread.contains(message.id)) return;
    if (await showsText()) {
      final text = describe(message);
      await show(message.authorName ?? 'Twofold',
          text.length > _longest ? text.substring(0, _longest) : text);
    } else {
      await show(
          'Twofold',
          _unread.length <= 1
              ? 'New message'
              : '${_unread.length} new messages');
    }
  }

  Future<void> _delivered(int id) async {
    if (id <= (newest ?? 0)) return;
    newest = id;
    onNewest?.call(id);
    await api.report(Receipt(deliveredId: id));
  }
}
