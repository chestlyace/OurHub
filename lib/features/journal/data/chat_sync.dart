import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/error_message.dart';
import '../domain/chat_message.dart';
import 'chat_api.dart';
import 'chat_database.dart';
import 'chat_store.dart';

/// Keeps this device's copy of the conversation and the server's the same.
///
/// The server numbers every change. This device remembers the last number it
/// has, so after any interruption it asks for what came after it.
class ChatSync {
  ChatSync({
    required this.store,
    required this.api,
    required this.myId,
    this.firstRetryDelay = const Duration(seconds: 1),
    this.onReceived,
  });

  static const _pageSize = 50;
  static const _jumpPageSize = 500;

  final ChatStore store;
  final ChatApi api;
  final int myId;
  final Duration firstRetryDelay;

  /// Called with the messages the server added or changed.
  final void Function(List<Json> entries)? onReceived;

  /// Upload progress from 0 to 1 by message, while its files are on their way.
  final uploads = ValueNotifier<Map<String, double>>(const {});

  Future<void> _last = Future.value();
  bool _sending = false;
  bool _sendAgain = false;
  Timer? _retry;
  int _failures = 0;
  Receipt _reported = const Receipt();
  bool _disposed = false;

  /// Loads, live changes and older pages run one at a time. Otherwise a page
  /// read before a change could be saved after it.
  Future<T> _inTurn<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Once disposed, the store may belong to someone else, as it may after
  /// signing out in another tab. Checked inside the transaction, because
  /// [ChatStore.claim] runs in one as well.
  Future<void> _write(Future<void> Function() change) =>
      store.db.transaction(() async {
        if (!_disposed && await store.isMine) await change();
      });

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    uploads.dispose();
  }

  // ---- Receiving ----

  /// Gets everything this device missed, then sends what is waiting.
  Future<void> catchUp() async {
    await _inTurn(_catchUp);
    sendNow();
  }

  Future<void> _catchUp() async {
    if (_disposed) return;
    var after = await store.cursor();
    if (after == null) {
      final page = await api.history(limit: _pageSize);
      await _write(() async {
        await store.addHistory(page.entries, hasMore: page.hasMore);
        await store.setCursor(page.rev);
        await store.mergeReceipts(page.receipts, myId: myId);
      });
      if (_disposed) return;
      onReceived?.call(page.entries);
    } else {
      while (true) {
        final page = await api.changes(after!);
        await _write(() async {
          await store.applyChanges(page.entries, rev: page.rev);
          await store.mergeReceipts(page.receipts, myId: myId);
        });
        if (_disposed) return;
        onReceived?.call(page.entries);
        after = page.rev;
        if (!page.hasMore) break;
      }
    }
    await _report();
  }

  /// Applies a changed message that the live connection or a request brought.
  Future<void> receive(Json entry) => _inTurn(() async {
        if (_disposed) return;
        final rev = entry['rev'] as int;
        final cursor = await store.cursor();
        if (cursor == null || rev > cursor + 1) return _catchUp();
        await _write(() => store.applyChanges([entry], rev: max(rev, cursor)));
        if (_disposed) return;
        onReceived?.call([entry]);
        await _report();
      });

  Future<void> receiveReceipt(int userId, Receipt receipt) =>
      _write(() => store.mergeReceipts({userId: receipt}, myId: myId));

  /// Loads the page before the oldest stored message. False if there is none.
  Future<bool> loadOlder({int limit = _pageSize}) => _inTurn(() async {
        if (_disposed) return false;
        if (await store.cursor() == null) {
          await _catchUp();
          return true;
        }
        if (await store.historyComplete()) return false;
        final page =
            await api.history(before: (await store.oldest()).id, limit: limit);
        await _write(
            () => store.addHistory(page.entries, hasMore: page.hasMore));
        return !_disposed && page.entries.isNotEmpty;
      });

  /// Loads history until the first message of [day] or later is on this
  /// device. Returns its ID, or null when there is nothing since then.
  Future<int?> findDay(DateTime day) async {
    while (!await store.historyComplete()) {
      final oldest = (await store.oldest()).time;
      if (oldest != null && oldest.isBefore(day)) break;
      if (!await loadOlder(limit: _jumpPageSize)) break;
    }
    return store.firstSince(day);
  }

  /// Loads history until message [id] is on this device.
  Future<void> findMessage(int id) async {
    while (!await store.historyComplete()) {
      final oldest = (await store.oldest()).id;
      if (oldest != null && oldest <= id) return;
      if (!await loadOlder(limit: _jumpPageSize)) return;
    }
  }

  // ---- Read positions ----

  /// Marks everything up to [id] as read by the user.
  Future<void> markRead(int id) async {
    await store.markRead(id);
    await _report();
  }

  Future<void> _report() async {
    final receipt = Receipt(
        deliveredId: await store.newestId(), readId: await store.myRead());
    if (_disposed || receipt.merge(_reported) == _reported) return;
    try {
      await api.report(receipt);
      _reported = receipt.merge(_reported);
    } on DioException {
      // Reported again with the next message, or after reconnecting.
    }
  }

  // ---- Sending ----

  /// Returns as soon as the message is on this device. Sending continues in
  /// the background, for as long as it takes.
  Future<String> send(Draft draft) async {
    final localId = const Uuid().v4();
    final files = <String, Attachment>{};
    String refFor(Attachment file) {
      final ref = ChatStore.localRef(localId, files.length);
      files[ref] = file;
      return ref;
    }

    final images = draft.images.map(refFor).toList();
    final voice = draft.voice == null ? null : refFor(draft.voice!);
    await store.addDraft(
      {
        'client_id': localId,
        'author_id': myId,
        'text': draft.text.trim(),
        'mood': draft.mood,
        'image_urls': images,
        'voice_url': voice,
        if (files.isNotEmpty)
          'media': {
            'images': [
              for (final image in draft.images)
                {'width': image.width, 'height': image.height},
            ],
            'voice': draft.voice?.voice?.toJson(),
          },
        'reply_to_id': draft.replyTo?.id,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
      files,
      replyTo: draft.replyTo?.localId,
    );
    sendNow();
    return localId;
  }

  Future<void> edit(ChatMessage message, String text) =>
      _change(message, Op.edit, {
        'text': text.trim(),
        'at': DateTime.now().toUtc().toIso8601String(),
      });

  /// A null [emoji] takes the reaction back.
  Future<void> react(ChatMessage message, String? emoji) =>
      _change(message, Op.react, {'user_id': myId, 'emoji': emoji});

  Future<void> _change(ChatMessage message, String kind, Json payload) async {
    await store.addOp(message.localId, kind, payload);
    sendNow();
  }

  Future<void> delete(ChatMessage message) async {
    final forgotten = await store.db.transaction(() async {
      final neverSent = (await store.opsFor(message.localId))
          .any((op) => op.kind == Op.send && (!op.started || op.failed));
      if (neverSent) await store.remove(message.localId);
      return neverSent;
    });
    if (!forgotten) await _change(message, Op.delete, const {});
  }

  Future<void> retry(ChatMessage message) async {
    await store.retry(message.localId, DateTime.now());
    sendNow();
  }

  /// Sends everything that is waiting, in order. Safe to call at any time.
  void sendNow() {
    _failures = 0;
    _retry?.cancel();
    unawaited(_sendAll());
  }

  Future<void> _sendAll() async {
    if (_sending) {
      _sendAgain = true;
      return;
    }
    _sending = true;
    try {
      do {
        _sendAgain = false;
        while (!_disposed) {
          final op = await store.nextOp();
          if (op == null || !await store.isMine) break;
          try {
            await _process(op);
            _failures = 0;
          } on DioException catch (e) {
            if (_mayWorkLater(e)) return _scheduleRetry();
            await _refused(op, e);
          }
        }
      } while (_sendAgain && !_disposed);
    } catch (e, stack) {
      if (_disposed) return;
      FlutterError.reportError(FlutterErrorDetails(
          exception: e, stack: stack, library: 'journal outbox'));
      _scheduleRetry();
    } finally {
      _sending = false;
    }
  }

  void _scheduleRetry() {
    if (_disposed) return;
    _retry?.cancel();
    _retry = Timer(firstRetryDelay * pow(2, min(_failures++, 5)), _sendAll);
  }

  static bool _mayWorkLater(DioException e) => switch (e.response?.statusCode) {
        null || 408 || 425 || 429 => true,
        // From our server the session ended. The file host refuses the upload.
        401 => !e.requestOptions.path.startsWith('http'),
        501 => false, // The server has no file storage set up.
        final status => status >= 500,
      };

  Future<void> _process(OutboxItem op) async {
    if (op.kind == Op.send) return _send(op);
    final id = (await store.row(op.localId))?.serverId;
    if (id == null) return store.removeOp(op.id);
    final payload = jsonDecode(op.payload) as Json;
    Json? changed;
    switch (op.kind) {
      case Op.edit:
        changed = await api.edit(id, payload['text'] as String);
      case Op.react:
        changed = await api.react(id, payload['emoji'] as String?);
      case Op.delete:
        await api.delete(id);
    }
    // Kept until now, so a change from the server in between didn't undo it.
    await _write(() => store.removeOp(op.id));
    await _settle(changed);
  }

  Future<void> _send(OutboxItem op) async {
    final payload = jsonDecode(op.payload) as Json;
    final files = (payload['files'] as Json).entries.toList();
    try {
      for (final (index, MapEntry(key: ref, value: name)) in files.indexed) {
        final bytes = await store.file(ChatStore.fileKey(ref, 'original'));
        final row = await store.row(op.localId);
        final waiting = await store.waitingFiles(op);
        // Another tab, which sends the same messages, may have been faster.
        if (waiting == null) return;
        if (!waiting.contains(ref)) continue;
        if (row == null || bytes == null) return store.remove(op.localId);
        final uploaded = await api.upload(
          bytes,
          name: name as String,
          isImage: (jsonDecode(row.body) as Json)['voice_url'] != ref,
          onProgress: (p) =>
              _setProgress(op.localId, (index + p) / files.length),
        );
        await _write(() => store.fileUploaded(op, ref, uploaded));
        if (_disposed) return;
      }
    } finally {
      _setProgress(op.localId, null);
    }

    final body = await _start(op);
    if (body == null) return; // Deleted here while its files were uploading.
    final replyTo = payload['reply_to'] as String?;
    final sent = await api.send({
      for (final key in const [
        'client_id',
        'text',
        'mood',
        'image_urls',
        'voice_url',
        'media',
      ])
        key: body[key],
      // The message replied to may itself have been sent just now.
      'reply_to_id': body['reply_to_id'] ??
          (replyTo == null ? null : (await store.row(replyTo))?.serverId),
    });
    await _write(() async {
      await store.removeOp(op.id);
      await store.applyChanges([sent]);
    });
    await _settle(sent);
  }

  /// Notes that the server may have the message from now on.
  Future<Json?> _start(OutboxItem op) => store.db.transaction(() async {
        final row = await store.row(op.localId);
        if (row == null) return null;
        await store.markStarted(op.id);
        return jsonDecode(row.body) as Json;
      });

  /// Takes over the server's version after it accepted a change. Should the
  /// connection drop here, the next [catchUp] does the same.
  Future<void> _settle(Json? changed) async {
    try {
      changed == null ? await _inTurn(_catchUp) : await receive(changed);
    } on DioException {
      // See above.
    }
  }

  void _setProgress(String localId, double? progress) {
    if (_disposed) return;
    uploads.value = {
      for (final MapEntry(:key, :value) in uploads.value.entries)
        if (key != localId) key: value,
      localId: ?progress,
    };
  }

  Future<void> _refused(OutboxItem op, DioException e) async {
    if (op.kind == Op.send) {
      return _write(() => store.markRefused(op, errorMessage(e)));
    }
    // Show what the server has again.
    await _write(() => store.removeOp(op.id));
    final id = (await store.row(op.localId))?.serverId;
    if (id == null) return;
    try {
      final entry = await api.entry(id);
      await _write(() => store.applyChanges([entry]));
    } on DioException {
      await _settle(null);
    }
  }
}
