import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client_provider.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/couple_provider.dart';
import '../../../core/providers/live_changes.dart';
import '../../../routing/app_lock.dart';
import '../../../shared/models/streak.dart';
import '../../news/data/news_providers.dart';
import '../domain/chat_message.dart';
import 'chat_api.dart';
import 'chat_background.dart';
import 'chat_database.dart';
import 'chat_store.dart';
import 'chat_sync.dart';
import 'journal_realtime_service.dart';

final chatStoreProvider = Provider<ChatStore>((ref) {
  final db = ChatDatabase.onDevice();
  ref.onDispose(db.close);
  return ChatStore(db);
});

final chatApiProvider =
    Provider<ChatApi>((ref) => ChatApi(ref.watch(apiClientProvider)));

/// The conversation of the couple that is signed in, or null.
///
/// Everything else about the chat hangs on this, so signing out or changing
/// couples can't leave anything of the last one behind.
final chatSyncProvider = FutureProvider<ChatSync?>((ref) async {
  final userId = ref.watch(authStateProvider.select((auth) => auth.userId));
  // Asking for a couple without a session would count as an expired one.
  if (userId == null) return null;
  final ids = ref.watch(coupleWithUserProvider.select((couple) {
    final value = couple.valueOrNull;
    return value == null ? null : (user: value.user.id, couple: value.couple.id);
  }));
  // While the next person signs in, the last one's couple is still there.
  if (ids?.user != userId) return null;

  final store = ref.watch(chatStoreProvider);
  final streakDays = <String>{};
  final sync = ChatSync(
    store: store,
    api: ref.watch(chatApiProvider),
    myId: userId,
    onReceived: (entries) {
      // Only someone's first message of a day can change the streak.
      final days = {
        for (final entry in entries)
          '${entry['author_id']} '
              '${DateTime.parse(entry['created_at'] as String).toLocal().toIso8601String().substring(0, 10)}',
      };
      if (!streakDays.containsAll(days)) {
        streakDays.addAll(days);
        ref.invalidate(journalStreakProvider);
      }
    },
  );
  ref.onDispose(sync.dispose);
  await store.claim('$userId:${ids!.couple}');
  return sync;
});

final journalStreakProvider = FutureProvider<Streak>(
    (ref) => ref.watch(chatApiProvider).streak());

Stream<T> _fromStore<T>(Ref ref, Stream<T> Function(ChatSync sync) watch) {
  final sync = ref.watch(chatSyncProvider).valueOrNull;
  return sync == null ? const Stream.empty() : watch(sync);
}

final chatUnreadProvider = StreamProvider<int>((ref) =>
    _fromStore(ref, (sync) => sync.store.watchUnread(sync.myId)));

/// How far the partner has received and read the conversation.
final partnerReceiptProvider = StreamProvider<Receipt>((ref) => _fromStore(
    ref,
    (sync) => sync.store.watchReceipts().map((all) => {
          for (final MapEntry(:key, :value) in all.entries)
            if (key != sync.myId) value,
        }.fold(const Receipt(), (a, b) => a.merge(b)))));

final chatMessageProvider = StreamProvider.autoDispose
    .family<ChatMessage?, int>((ref, id) =>
        _fromStore(ref, (sync) => sync.store.watchByServerId(id)));

final chatPhotosProvider = StreamProvider<List<ChatMessage>>(
    (ref) => _fromStore(ref, (sync) => sync.store.watchPhotos(60)));

class ChatPresence {
  const ChatPresence({
    this.connected = false,
    this.waiting = false,
    this.online = false,
    this.lastSeen,
    this.typing = false,
  });

  final bool connected;

  /// Without a connection for long enough to say so.
  final bool waiting;

  /// About the partner, as are the next two.
  final bool online;
  final DateTime? lastSeen;
  final bool typing;

  ChatPresence copyWith(
          {bool? connected, bool? online, DateTime? lastSeen, bool? typing}) =>
      ChatPresence(
        connected: connected ?? this.connected,
        waiting: waiting,
        online: online ?? this.online,
        lastSeen: lastSeen ?? this.lastSeen,
        typing: typing ?? this.typing,
      );
}

typedef RealtimeFactory = JournalRealtimeService Function(
    void Function(Json message) onMessage);

final realtimeFactoryProvider = Provider<RealtimeFactory>((ref) {
  return (onMessage) => JournalRealtimeService(
        baseUrl: AppConfig.apiBaseUrl,
        readToken: () async {
          final prefs = await SharedPreferences.getInstance();
          await prefs.reload();
          return prefs.getString('access_token');
        },
        // Any request renews an expired token.
        renewToken: () => ref.read(apiClientProvider).get('/couples/me'),
        onMessage: onMessage,
      );
});

/// Keeps the chat up to date while the app runs, and knows what the partner
/// is doing.
final chatConnectionProvider =
    StateNotifierProvider<ChatConnection, ChatPresence>((ref) {
  return ChatConnection(
    sync: ref.watch(chatSyncProvider).valueOrNull,
    createService: ref.watch(realtimeFactoryProvider),
    inUse: ref.watch(appLockProvider).inUse,
    onChanged: (area) {
      if (area == LiveArea.couple || area == LiveArea.everything) {
        ref.invalidate(coupleWithUserProvider);
      }
      ref.read(liveChangesProvider).add(area);
    },
    onNews: ref.read(newsProvider.notifier).receive,
    restsWhenHidden: () => ref.read(chatNotificationsProvider).stayConnected,
  );
});

class ChatConnection extends StateNotifier<ChatPresence> {
  ChatConnection({
    required ChatSync? sync,
    required RealtimeFactory createService,
    required ValueListenable<bool> inUse,
    required void Function(LiveArea area) onChanged,
    required void Function(Json news) onNews,
    required ValueGetter<bool> restsWhenHidden,
  })  : _sync = sync,
        _inUse = inUse,
        _onChanged = onChanged,
        _onNews = onNews,
        _restsWhenHidden = restsWhenHidden,
        super(const ChatPresence()) {
    if (sync == null) return;
    final service = _service = createService(_onMessage);
    service.connected.addListener(_onConnected);
    _inUse.addListener(_onUseChanged);
    service
      ..setActive(_inUse.value)
      ..connect();
    _startWaiting();
    _catchUp();
  }

  static const _typingShown = Duration(seconds: 5);

  final ChatSync? _sync;
  final ValueListenable<bool> _inUse;
  final void Function(LiveArea area) _onChanged;
  final void Function(Json news) _onNews;

  /// The background connection takes over then.
  final ValueGetter<bool> _restsWhenHidden;
  JournalRealtimeService? _service;
  final _notes = StreamController<Json>.broadcast();
  Timer? _typingTimer;
  Timer? _waitingTimer;

  /// Every `ready` after the first follows a time without news.
  bool _mayHaveMissed = false;

  /// What arrives about the notes, and `ready` after each (re)connection.
  Stream<Json> get notes => _notes.stream;

  /// Tells the partner that the user is writing.
  void typing() => _service?.typing();

  /// Tells the partner which note the user has open, and where in it.
  void showNote(Json? note) => _service?.showNote(note);

  void _onConnected() {
    final connected = _service!.connected.value;
    _waitingTimer?.cancel();
    if (connected) {
      state = ChatPresence(
          connected: true, online: state.online, lastSeen: state.lastSeen);
    } else {
      state = state.copyWith(connected: false);
      _startWaiting();
    }
  }

  /// Most interruptions are over before anyone needs to know.
  void _startWaiting() {
    _waitingTimer?.cancel();
    _waitingTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        state = ChatPresence(waiting: true, lastSeen: state.lastSeen);
      }
    });
  }

  void _onUseChanged() {
    final inUse = _inUse.value;
    _service!.setActive(inUse);
    if (!inUse) {
      if (_restsWhenHidden()) _service!.disconnect();
      return;
    }
    // The system may have cut the connection without telling.
    _service!.reconnect();
    _catchUp();
  }

  void _onMessage(Json message) {
    if (!mounted) return;
    final sync = _sync!;
    switch (message['type']) {
      case 'ready':
        _notes.add(message);
        _catchUp();
        // The partner may have joined while this one was setting up.
        _onChanged(_mayHaveMissed ? LiveArea.everything : LiveArea.couple);
        _mayHaveMissed = true;
      case 'entry':
        final entry = message['entry'] as Json;
        if (entry['author_id'] != sync.myId) _setTyping(false);
        _run(sync.receive(entry));
      case 'receipt':
        _run(sync.receiveReceipt(
            message['user_id'] as int, Receipt.fromJson(message)));
      case 'typing':
        _setTyping(true);
      case 'presence':
        final lastSeen = message['last_seen'] as String?;
        state = state.copyWith(
          online: message['online'] as bool,
          lastSeen: lastSeen == null ? null : DateTime.parse(lastSeen),
        );
        if (!state.online) _setTyping(false);
      case 'changed':
        final area = LiveArea.values.asNameMap()[message['area']];
        if (area != null) _onChanged(area);
      case 'news':
        _onNews(message['item'] as Json);
      case final String type when type.startsWith('note_'):
        _notes.add(message);
    }
  }

  void _setTyping(bool typing) {
    _typingTimer?.cancel();
    if (typing) _typingTimer = Timer(_typingShown, () => _setTyping(false));
    if (state.typing != typing) state = state.copyWith(typing: typing);
  }

  void _catchUp() => _run(_sync!.catchUp());

  /// A failed request needs no message: the next connection repeats it.
  Future<void> _run(Future<void> work) async {
    try {
      await work;
    } on DioException {
      _mayHaveMissed = true;
    }
  }

  @override
  void dispose() {
    _notes.close();
    _typingTimer?.cancel();
    _waitingTimer?.cancel();
    _inUse.removeListener(_onUseChanged);
    _service?.connected.removeListener(_onConnected);
    _service?.dispose();
    super.dispose();
  }
}
