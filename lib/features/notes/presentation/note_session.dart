import 'dart:async';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show TextSelection, VoidCallback;
import 'package:flutter_quill/flutter_quill.dart';

import '../data/notes_store.dart';
import '../data/notes_sync.dart';
import '../domain/note_edits.dart';
import '../domain/note_page.dart';

/// A page's text in the editor. Tells at once about changes made here, and
/// keeps those of others out of the undo history.
class NoteDocument extends Document {
  NoteDocument(super.content, this.onEdited) : super.fromDelta();

  final void Function(Delta change) onEdited;

  @override
  void compose(Delta delta, ChangeSource changeSource) {
    // The editor shortens the delta it is given.
    delta = Delta.from(delta)..trim();
    if (delta.isEmpty) return;
    if (changeSource == ChangeSource.local) {
      super.compose(delta, changeSource);
      onEdited(delta);
      return;
    }
    final renames = _renamesPhoto(delta);
    history.ignoreChange = true;
    try {
      super.compose(delta, changeSource);
    } finally {
      history.ignoreChange = false;
    }
    // For undo it stays the same photo.
    if (!renames) history.transform(delta);
  }

  /// Whether [delta] only gives an uploaded photo its real name.
  bool _renamesPhoto(Delta delta) {
    final ops = delta.toList();
    final start = ops.first.isRetain && ops.first.attributes == null ? 1 : 0;
    if (ops.length != start + 2 || !ops.last.isDelete || ops.last.length != 1) {
      return false;
    }
    final at = start == 0 ? 0 : ops.first.length!;
    final old = toDelta().slice(at, at + 1).toList().firstOrNull?.data;
    return ops[start].length == 1 &&
        old is Map &&
        '${old[NoteEmbed.image]}'.startsWith(NotesStore.localPhoto);
  }
}

/// A line that is followed while the page changes around it.
class NoteLineMark {
  NoteLineMark._(this._session, NoteLine line) {
    moveTo(line.offset);
    release = _session.follow(_move);
  }

  final NoteSession _session;
  late final VoidCallback release;
  late int _start;
  late int _lineBreak;
  bool _gone = false;

  void moveTo(int offset) {
    final line = lineAt(_session.content, offset);
    _start = line.offset;
    _lineBreak = line.end - 1;
    _gone = false;
  }

  void _move(Delta change) {
    _start = change.transformPosition(_start, force: false);
    final after = change.transformPosition(_lineBreak + 1, force: false);
    _lineBreak = change.transformPosition(_lineBreak);
    _gone |= after <= _lineBreak;
  }

  /// Null if it was deleted.
  NoteLine? get line {
    if (_gone) return null;
    final line = lineAt(_session.content, _lineBreak);
    return line.offset < _start ? null : line;
  }
}

/// Where someone's cursor is. Negative when they have the page open, but
/// aren't in its text.
typedef NoteCursor = ({int base, int extent});

/// Connects an open editor to the store.
///
/// What is typed goes into the store shortly after, and what others change
/// comes from there. The two are fitted together in either direction, so
/// typing never waits.
class NoteSession extends ChangeNotifier {
  NoteSession(this.sync, this.pageId, NoteView view,
      {this.saveDelay = const Duration(milliseconds: 200)})
      : _saved = view.content,
        _seq = view.seq,
        _base = view.base,
        _pending = view.pending {
    controller = QuillController(
      document: NoteDocument(Delta.from(view.content), _onEdited),
      selection: const TextSelection.collapsed(offset: 0),
      onReplaceText: _beforeTyping,
      // Other sites' colours, fonts and photos don't belong in a page.
      // ignore_for_file: experimental_member_use
      config: const QuillControllerConfig(
          clipboardConfig:
              QuillClipboardConfig(enableExternalRichPaste: false)),
    );
    _watching = sync.store.watchState(pageId).listen((state) {
      if (state.seq != _seq || state.base != _base) unawaited(save());
    });
  }

  final NotesSync sync;
  final String pageId;
  final Duration saveDelay;
  late final QuillController controller;
  late final StreamSubscription<Object?> _watching;

  /// The page as it was last read from the store, and what was typed since.
  Delta _saved;
  int _seq;
  Delta _unsaved = Delta();

  /// The server's number of the page, and what it doesn't have yet of [_saved].
  int _base;
  Delta _pending;

  Timer? _timer;
  Future<void>? _saving;
  bool _saveAgain = false;
  bool _disposed = false;
  Future<void>? _closed;

  final _followers = <void Function(Delta change)>[];

  /// The editor would make a line break bold at the very start of a page, and
  /// fail on it.
  bool _beforeTyping(int index, int length, Object? data) {
    if (index == 0 && data == '\n') controller.toggledStyle = const Style();
    return true;
  }

  void _onEdited(Delta change) {
    _unsaved = _unsaved.compose(change);
    _tell(change);
    _timer ??= Timer(saveDelay, save);
  }

  Delta get content => controller.document.toDelta();

  /// Changes the page as if the user had typed it, so they can undo it.
  void apply(Delta change) {
    if (change.isEmpty) return;
    _compose(change, ChangeSource.local);
  }

  /// Like [apply], but also works after the page was closed.
  Future<void> applyLater(Delta Function(Delta content) change) async {
    if (!_disposed) return apply(change(content));
    final followers = [..._followers];
    await _closed;
    await sync.edit(pageId, rebase: (now) {
      final news = _since(now);
      for (final follower in followers) {
        follower(news);
      }
      return change(now.content);
    });
  }

  /// Calls [onChange] with every change to the text, at once, until the
  /// returned function is called.
  VoidCallback follow(void Function(Delta change) onChange) {
    _followers.add(onChange);
    return () => _followers.remove(onChange);
  }

  NoteLineMark mark(NoteLine line) => NoteLineMark._(this, line);

  void _tell(Delta change) {
    _movePartner(change);
    for (final follower in [..._followers]) {
      follower(change);
    }
  }

  /// Stores what was typed, and shows what changed in the store.
  Future<void> save() {
    _timer?.cancel();
    _timer = null;
    if (_saving case final saving?) {
      _saveAgain = true;
      return saving;
    }
    return _saving = _saveAll().whenComplete(() => _saving = null);
  }

  Future<void> _saveAll() async {
    do {
      _saveAgain = false;
      final mine = _unsaved;
      _unsaved = Delta();
      var theirs = Delta();
      final NoteView? view;
      try {
        if (mine.isEmpty) {
          view = await sync.store.view(pageId);
          if (view != null) theirs = _since(view);
        } else {
          view = await sync.edit(pageId, rebase: (now) {
            final news = _since(now);
            theirs = mine.transform(news, false);
            return news.transform(mine, true);
          });
        }
      } catch (_) {
        _unsaved = mine.compose(_unsaved);
        rethrow;
      }
      if (view == null) return;
      _saved = view.content;
      _seq = view.seq;
      _base = view.base;
      _pending = view.pending;
      // More may have been typed meanwhile.
      final shown = _unsaved.transform(theirs, false);
      _unsaved = theirs.transform(_unsaved, true);
      if (_disposed) {
        _tell(shown);
        continue;
      }
      if (shown.isNotEmpty) _show(shown, byPartner: view.updatedBy != sync.myId);
      _placePartner();
      notifyListeners();
    } while (_saveAgain);
  }

  /// What changed in the store since this session last looked.
  Delta _since(NoteView now) {
    if (now.seq == _seq) return Delta();
    if (now.seq == _seq + 1) return now.step;
    return changeBetween(_saved, now.content);
  }

  void _show(Delta change, {required bool byPartner}) {
    _tell(change);
    if (byPartner && _partner != null) {
      final end = _endOf(change);
      _partner = (base: end, extent: end);
    }
    _compose(change, ChangeSource.remote);
  }

  void _compose(Delta change, ChangeSource source) {
    // The editor would take the focus and open the keyboard, even when it was
    // the partner who wrote.
    controller.skipRequestKeyboard = true;
    controller.compose(change, controller.selection, source);
    controller.skipRequestKeyboard = false;
  }

  static int _endOf(Delta change) {
    var position = 0;
    for (final op in change.toList()) {
      if (!op.isDelete) position += op.length!;
    }
    return position;
  }

  // ---- Cursors ----

  /// Where the partner is in the text as it is shown here.
  NoteCursor? get partner => _partner;
  NoteCursor? _partner;
  (NoteCursor, int)? _partnerToPlace;

  /// Takes over where the partner is, in the page of the server's number [rev].
  void setPartner(NoteCursor? cursor, int rev) {
    final nowhere = cursor == null || cursor.base < 0;
    _partnerToPlace = nowhere ? null : (cursor, rev);
    if (nowhere) _partner = null;
    _placePartner();
    notifyListeners();
  }

  void _placePartner() {
    if (_partnerToPlace case (final cursor, final rev)?) {
      // Their change is still on its way here, or they don't have ours yet.
      if (rev > _base || (rev < _base && _partner != null)) return;
      int place(int position) =>
          _unsaved.transformPosition(_pending.transformPosition(position));
      _partner = (base: place(cursor.base), extent: place(cursor.extent));
      _partnerToPlace = null;
    }
  }

  void _movePartner(Delta change) {
    if (_partner case final partner?) {
      _partner = (
        base: change.transformPosition(partner.base),
        extent: change.transformPosition(partner.extent),
      );
    }
  }

  /// The server's number of the page, if that is exactly what is shown here.
  /// Only then do positions mean the same on the other device.
  int? get settledAt => _unsaved.isEmpty && _pending.isEmpty ? _base : null;

  @override
  void dispose() {
    if (_disposed) return;
    unawaited(_closed = save().whenComplete(controller.dispose));
    _disposed = true;
    _watching.cancel();
    super.dispose();
  }
}
