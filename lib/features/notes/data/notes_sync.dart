import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/network/error_message.dart';
import '../../journal/data/chat_api.dart';
import '../../journal/data/chat_background.dart' show notesSeenKey;
import '../../journal/data/chat_database.dart';
import '../../journal/data/chat_store.dart' show ChatStore;
import '../../journal/domain/chat_message.dart' show Attachment;
import '../domain/note_edits.dart';
import '../domain/note_page.dart';
import 'notes_api.dart';
import 'notes_store.dart';

/// Keeps this device's notes and the server's the same.
///
/// The server numbers every change. A change is sent with the number of the
/// page it was made on. If the page has changed since, the server sends what is
/// missing, the change is fitted around it, and sent again.
class NotesSync {
  NotesSync({
    required this.store,
    required this.api,
    required this.files,
    required this.myId,
    this.firstRetryDelay = const Duration(seconds: 1),
  });

  final NotesStore store;
  final NotesApi api;

  /// Uploads photos, as in the chat.
  final ChatApi files;
  final int myId;
  final Duration firstRetryDelay;

  /// Things that went wrong without a place on the page to show them.
  final problems = StreamController<String>.broadcast();

  Future<void> _last = Future.value();
  bool _sending = false;
  bool _sendAgain = false;
  Timer? _retry;
  int _failures = 0;
  bool _disposed = false;

  /// Changes of the server are missing here. Tried again until they aren't.
  bool _behind = true;

  Future<T> _inTurn<T>(Future<T> Function() action) {
    final result = _last.then((_) => action());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Once disposed, the store may belong to someone else.
  Future<void> _write(Future<void> Function() change) =>
      store.db.transaction(() async {
        if (!_disposed && await store.chat.isMine) await change();
      });

  void dispose() {
    _disposed = true;
    _retry?.cancel();
    problems.close();
  }

  /// For the background connection, which then only tells what came after.
  Future<void> rememberSeen() async {
    final cursor = await store.cursor();
    if (cursor == null) return;
    await (await SharedPreferences.getInstance())
        .setInt(notesSeenKey(myId), cursor);
  }

  // ---- Receiving ----

  /// Gets everything this device missed, then sends what is waiting. Without a
  /// connection it is tried again later.
  Future<void> catchUp() async {
    try {
      await _inTurn(_catchUp);
    } on DioException {
      return _scheduleRetry();
    }
    sendNow();
  }

  Future<void> _catchUp() async {
    _behind = true;
    while (!_disposed && _behind) {
      final after = await store.cursor();
      if (after == null) {
        final all = await api.pages();
        await _write(() => store.addAll(all));
        _behind = false;
        return;
      }
      final answer = await api.sync(after);
      await _write(() async {
        for (final change in (answer['changes'] as List).cast<Json>()) {
          await store.applyChange(change);
        }
        for (final comment in (answer['comments'] as List).cast<Json>()) {
          await store.applyComment(comment);
        }
        await store.setCursor(answer['rev'] as int);
      });
      _behind = answer['has_more'] as bool;
    }
  }

  /// Takes over a change that the live connection brought.
  Future<void> receiveChange(Json change) =>
      _receive(change, store.applyChange);

  Future<void> receiveComment(Json comment) =>
      _receive(comment, store.applyComment);

  Future<void> _receive(
      Json item, Future<void> Function(Json) apply) async {
    try {
      await _inTurn(() async {
        if (_disposed) return;
        final rev = item['rev'] as int;
        final cursor = await store.cursor();
        if (cursor == null || rev > cursor + 1) return _catchUp();
        await _write(() async {
          await apply(item);
          await store.setCursor(rev);
        });
      });
    } on DioException {
      _scheduleRetry();
    }
  }

  // ---- Changing ----

  Future<void> tick(NotePage page, NoteTask task, {required bool done}) =>
      edit(page.id, rebase: (now) {
        // The page may have changed since the task was drawn.
        final same = tasksOf(now.content)
            .where((t) => t.text == task.text && t.done != done)
            .toList()
          ..sort((a, b) => (a.offset - task.offset)
              .abs()
              .compareTo((b.offset - task.offset).abs()));
        return same.isEmpty ? Delta() : setTicked(same.first, done: done);
      });

  /// Returns as soon as the page is on this device.
  Future<String> create(Delta content, Json props) async {
    final id = await store.create(content, props, myId: myId);
    sendNow();
    return id;
  }

  Future<void> setProps(String pageId, Json props) =>
      edit(pageId, props: props);

  Future<NoteView?> edit(String pageId,
      {Delta Function(NoteView now)? rebase, Json props = const {}}) async {
    final view = await store.edit(pageId,
        rebase: rebase,
        props: {
          ...props,
          if (props['title'] case final String title) 'title': cleanText(title),
        },
        myId: myId);
    sendNow();
    return view;
  }

  Future<String> comment(String pageId, String text,
      {String? id, String? parentId, String quote = ''}) async {
    final comment = {
      'id': id ?? const Uuid().v4(),
      'page_id': pageId,
      'parent_id': parentId,
      'author_id': myId,
      'text': cleanText(text.trim()),
      'quote': cleanText(quote),
      'created_at': DateTime.now().toUtc().toIso8601String(),
    };
    await store.addComment(comment);
    sendNow();
    return comment['id']! as String;
  }

  Future<void> updateComment(String id, Json values) async {
    await store.updateComment(id, {
      ...values,
      if (values['text'] case final String text) 'text': cleanText(text.trim()),
    });
    sendNow();
  }

  /// Keeps a photo on this device until it is uploaded, and returns what to
  /// put in the page for it.
  Future<String> addPhoto(Attachment photo) async {
    final local = '${NotesStore.localPhoto}${const Uuid().v4()}';
    await store.chat.saveFile(ChatStore.fileKey(local, 'original'), photo.bytes,
        pinned: true);
    return local;
  }

  Future<void> retry(String pageId) async {
    await store.retry(pageId);
    sendNow();
  }

  // ---- Sending ----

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
          NoteOutboxItem? op;
          try {
            if (_behind) await _inTurn(_catchUp);
            op = await store.nextOp();
            if (op == null || !await store.chat.isMine) break;
            await _process(op);
            _failures = 0;
          } on DioException catch (e) {
            if (op == null || _mayWorkLater(e)) return _scheduleRetry();
            await _refused(op, e);
          }
        }
      } while (_sendAgain && !_disposed);
    } catch (e, stack) {
      if (_disposed) return;
      FlutterError.reportError(FlutterErrorDetails(
          exception: e, stack: stack, library: 'notes outbox'));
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
        null || 401 || 408 || 425 || 429 => true,
        final status => status >= 500,
      };

  Future<void> _process(NoteOutboxItem op) async {
    switch (op.kind) {
      case NoteOp.comment:
        final sent = await api.comment(_pick(op.payload,
            const ['id', 'page_id', 'parent_id', 'text', 'quote']));
        await _commentSent(op, sent);
      case NoteOp.updateComment:
        final sent = await api.updateComment(
            op.clientId, jsonDecode(op.payload) as Json);
        await _commentSent(op, sent);
      default:
        await _sendChange(op);
    }
  }

  static Json _pick(String json, List<String> keys) {
    final all = jsonDecode(json) as Json;
    return {for (final key in keys) key: all[key]};
  }

  Future<void> _commentSent(NoteOutboxItem op, Json sent) => _write(() async {
        await store.removeOp(op.id);
        await store.applyComment(sent);
      });

  Future<void> _sendChange(NoteOutboxItem op) async {
    for (final part in deltaFromJson(op.delta).toList()) {
      final data = part.data;
      final image = data is Map ? data[NoteEmbed.image] : null;
      if (image is String && image.startsWith(NotesStore.localPhoto)) {
        return _uploadPhoto(op.pageId, image);
      }
    }
    final started = await store.start(op.id);
    if (started == null) return;
    final answer = await api.send(
      op.pageId,
      clientId: started.op.clientId,
      base: started.base,
      delta: started.op.delta,
      props: jsonDecode(started.op.payload) as Json,
    );
    await _write(() async {
      for (final change in [...answer.missing, ?answer.change]) {
        await store.applyChange(change);
      }
    });
  }

  /// The change is sent in the next round, once none of its photos is missing.
  Future<void> _uploadPhoto(String pageId, String local) async {
    var ref = await store.uploadedPhoto(local);
    if (ref == null) {
      final bytes =
          await store.chat.file(ChatStore.fileKey(local, 'original'));
      if (bytes != null) {
        try {
          ref = await files.upload(bytes, name: 'photo.jpg', isImage: true);
        } on DioException catch (e) {
          final atHost = e.requestOptions.path.startsWith('http');
          final status = e.response?.statusCode;
          if (_mayWorkLater(e) && status != 501 && !(atHost && status == 401)) {
            rethrow;
          }
          _report('The photo could not be uploaded. ${errorMessage(e)}');
        }
      }
    }
    final uploaded = ref;
    await _write(() async {
      if (uploaded != null) await store.photoUploaded(local, uploaded);
      await store.replacePhoto(pageId, local, uploaded);
    });
  }

  void _report(String problem) {
    if (!_disposed) problems.add(problem);
  }

  Future<void> _refused(NoteOutboxItem op, DioException e) async {
    if (op.kind == NoteOp.change) {
      if (e.response?.statusCode == 404) {
        final page = await store.watchPage(op.pageId).first;
        // Deleted so long ago that the server has emptied it.
        if (page?.props.deleted ?? false) {
          return _write(() => store.removeOp(op.id));
        }
      }
      return _write(() => store.markRefused(op, errorMessage(e)));
    }
    _report('The comment could not be saved. ${errorMessage(e)}');
    await _write(() => store.dropComment(op));
  }
}
