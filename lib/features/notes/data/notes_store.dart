import 'dart:convert';

import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../journal/data/chat_database.dart';
import '../../journal/data/chat_store.dart' show ChatStore;
import '../domain/note_page.dart';

/// Kinds of outbox items.
abstract final class NoteOp {
  static const change = 'change';
  static const comment = 'comment';
  static const updateComment = 'update_comment';
}

/// A page for the open editor: its text, and how that came about.
class NoteView {
  const NoteView({
    required this.content,
    required this.seq,
    required this.step,
    required this.base,
    required this.pending,
    required this.updatedBy,
  });

  final Delta content;
  final int seq;

  /// The change that led from number [seq] - 1 to [seq].
  final Delta step;

  /// The last change of the server in it, and what this device added to that.
  final int base;
  final Delta pending;
  final int? updatedBy;
}

/// Reads and writes this device's copy of the notes.
///
/// It lives in the chat's database, so the next person to sign in on this
/// device can't see it either.
class NotesStore {
  NotesStore(this.chat);

  final ChatStore chat;
  ChatDatabase get db => chat.db;

  static const _cursor = 'notes_cursor';
  static const _photoPrefix = 'note_photo:';

  /// Marks a photo that is not uploaded yet.
  static const localPhoto = 'local:note-';

  /// Pages that were already read from JSON, to avoid doing it on every change.
  final _parsed = <String, (NoteRow, NotePage)>{};

  // ---- Reading ----

  Stream<List<NotePage>> watchPages() =>
      db.select(db.notePages).watch().map((rows) {
        _parsed.removeWhere((id, _) => !rows.any((row) => row.id == id));
        return [for (final row in rows) _toPage(row)];
      });

  Stream<NotePage?> watchPage(String id) =>
      _row(id).watchSingleOrNull().map((row) => row == null ? null : _toPage(row));

  Stream<List<NoteComment>> watchComments() =>
      db.select(db.noteComments).watch().map((rows) => [
            for (final row in rows)
              if ((jsonDecode(row.body) as Json) case final body
                  when body['deleted'] != true)
                NoteComment.fromJson(body),
          ]..sort((a, b) => a.createdAt.compareTo(b.createdAt)));

  /// How many changes the server doesn't have yet, by page.
  Stream<Set<String>> watchUnsent() {
    final page = db.noteOutbox.pageId;
    return (db.selectOnly(db.noteOutbox, distinct: true)..addColumns([page]))
        .watch()
        .map((rows) => {for (final row in rows) row.read(page)!});
  }

  Future<NoteView?> view(String id) => db.transaction(() async {
        final row = await _row(id).getSingleOrNull();
        return row == null ? null : _toView(row, await _changesOf(id));
      });

  /// Changes whenever [view] does.
  Stream<({int seq, int base})> watchState(String id) => _row(id)
      .watchSingleOrNull()
      .where((row) => row != null)
      .map((row) => (seq: row!.seq, base: row.base));

  Selectable<NoteRow> _row(String id) =>
      db.select(db.notePages)..where((p) => p.id.equals(id));

  Future<List<NoteOutboxItem>> _changesOf(String id) =>
      (db.select(db.noteOutbox)
            ..where((o) => o.pageId.equals(id) & o.kind.equals(NoteOp.change))
            ..orderBy([(o) => OrderingTerm.asc(o.id)]))
          .get();

  static NoteView _toView(NoteRow row, List<NoteOutboxItem> pending) => NoteView(
        content: deltaFromJson(row.content),
        seq: row.seq,
        step: deltaFromJson(row.step),
        base: row.base,
        pending: pending.fold(
            Delta(), (all, op) => all.compose(deltaFromJson(op.delta))),
        updatedBy: row.updatedBy,
      );

  NotePage _toPage(NoteRow row) {
    final known = _parsed[row.id];
    if (known != null && known.$1 == row) return known.$2;
    final page = NotePage(
      id: row.id,
      props: NoteProps(jsonDecode(row.props) as Json),
      content: known != null && known.$1.content == row.content
          ? known.$2.content
          : deltaFromJson(row.content),
      createdAt: DateTime.fromMillisecondsSinceEpoch(row.createdAt),
      updatedAt: DateTime.fromMillisecondsSinceEpoch(row.updatedAt),
      updatedBy: row.updatedBy,
      sendError: row.sendError,
    );
    _parsed[row.id] = (row, page);
    return page;
  }

  // ---- What was done here ----

  Future<void> _requireMine() async {
    if (!await chat.isMine) {
      throw StateError('The notes belong to someone else');
    }
  }

  Future<String> create(Delta content, Json props, {required int myId}) =>
      db.transaction(() async {
        await _requireMine();
        final id = const Uuid().v4();
        final now = DateTime.now().millisecondsSinceEpoch;
        await db.into(db.notePages).insert(NotePagesCompanion.insert(
              id: id,
              baseContent: '[]',
              baseProps: '{}',
              content: deltaToJson(content),
              props: jsonEncode(props),
              createdBy: Value(myId),
              createdAt: now,
              updatedBy: Value(myId),
              updatedAt: now,
            ));
        await _queueChange(id, content, props);
        return id;
      });

  /// Changes a page and queues the change for the server.
  ///
  /// [rebase] gets the page as it is now and returns the change to its text.
  /// Returns the page afterwards, or null if it is gone.
  Future<NoteView?> edit(
    String id, {
    Delta Function(NoteView now)? rebase,
    Json props = const {},
    required int myId,
  }) =>
      db.transaction(() async {
        await _requireMine();
        final row = await _row(id).getSingleOrNull();
        if (row == null) return null;
        final now = _toView(row, await _changesOf(id));
        final delta = rebase?.call(now) ?? Delta();
        if (delta.isEmpty && props.isEmpty) return now;
        await _queueChange(id, delta, props);
        await _save(
          row,
          step: delta,
          props: {...jsonDecode(row.props) as Json, ...props},
          more: NotePagesCompanion(
            updatedBy: Value(myId),
            updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
            sendError: const Value(null),
          ),
        );
        return _toView(
            await _row(id).getSingle(), await _changesOf(id));
      });

  /// Writes a page's new state. Its number rises only if the text changed.
  Future<void> _save(
    NoteRow row, {
    required Delta step,
    required Json props,
    NotePagesCompanion more = const NotePagesCompanion(),
  }) =>
      (db.update(db.notePages)..where((p) => p.id.equals(row.id))).write(
        more.copyWith(
          props: Value(jsonEncode(props)),
          content: step.isEmpty
              ? const Value.absent()
              : Value(deltaToJson(deltaFromJson(row.content).compose(step))),
          seq: step.isEmpty ? const Value.absent() : Value(row.seq + 1),
          step: step.isEmpty ? const Value.absent() : Value(deltaToJson(step)),
        ),
      );

  /// Adds to the change that waits to be sent, if there is one.
  Future<void> _queueChange(String id, Delta delta, Json props) async {
    final last = (await _changesOf(id)).lastOrNull;
    if (last == null || (last.started && !last.failed)) {
      await db.into(db.noteOutbox).insert(NoteOutboxCompanion.insert(
            pageId: id,
            kind: NoteOp.change,
            clientId: const Uuid().v4(),
            delta: Value(deltaToJson(delta)),
            payload: jsonEncode(props),
          ));
      return;
    }
    await _updateOp(
      last.id,
      NoteOutboxCompanion(
        // The server refused the old one, so this is a different change.
        clientId: last.failed
            ? Value(const Uuid().v4())
            : const Value.absent(),
        delta: Value(deltaToJson(deltaFromJson(last.delta).compose(delta))),
        payload: Value(
            jsonEncode({...jsonDecode(last.payload) as Json, ...props})),
        started: const Value(false),
        failed: const Value(false),
      ),
    );
  }

  Future<void> _updateOp(int opId, NoteOutboxCompanion values) =>
      (db.update(db.noteOutbox)..where((o) => o.id.equals(opId))).write(values);

  Future<void> addComment(Json comment) => db.transaction(() async {
        await _requireMine();
        await db.into(db.noteComments).insert(NoteCommentsCompanion.insert(
              id: comment['id'] as String,
              pageId: comment['page_id'] as String,
              body: jsonEncode(comment),
            ));
        await _queueComment(NoteOp.comment, comment, comment);
      });

  Future<void> updateComment(String id, Json values) =>
      db.transaction(() async {
        await _requireMine();
        final row = await _commentRow(id);
        if (row == null) return;
        final body = {...jsonDecode(row.body) as Json, ...values};
        await (db.update(db.noteComments)..where((c) => c.id.equals(id)))
            .write(NoteCommentsCompanion(body: Value(jsonEncode(body))));
        await _queueComment(NoteOp.updateComment, body, values);
      });

  Future<void> _queueComment(String kind, Json comment, Json payload) =>
      db.into(db.noteOutbox).insert(NoteOutboxCompanion.insert(
            pageId: comment['page_id'] as String,
            kind: kind,
            clientId: comment['id'] as String,
            payload: jsonEncode(payload),
          ));

  Future<NoteCommentRow?> _commentRow(String id) =>
      (db.select(db.noteComments)..where((c) => c.id.equals(id)))
          .getSingleOrNull();

  // ---- Sending ----

  /// The next thing to send. Each page's changes go in order, and a refused
  /// one holds up only its own page.
  Future<NoteOutboxItem?> nextOp() async {
    final row = await db
        .customSelect('SELECT o.* FROM note_outbox o WHERE NOT EXISTS '
            '(SELECT 1 FROM note_outbox f WHERE f.page_id = o.page_id AND f.failed) '
            'ORDER BY o.id LIMIT 1')
        .getSingleOrNull();
    return row == null ? null : db.noteOutbox.map(row.data);
  }

  Future<int> unsentCount() async => (await db.select(db.noteOutbox).get()).length;

  /// Marks a change as on its way, and returns it with the number it follows.
  /// Null if it is no longer waiting.
  Future<({NoteOutboxItem op, int base})?> start(int opId) =>
      db.transaction(() async {
        final op = await _op(opId);
        if (op == null) return null;
        final row = await _row(op.pageId).getSingle();
        await _updateOp(opId, const NoteOutboxCompanion(started: Value(true)));
        return (op: op, base: row.base);
      });

  Future<NoteOutboxItem?> _op(int id) =>
      (db.select(db.noteOutbox)..where((o) => o.id.equals(id)))
          .getSingleOrNull();

  Future<void> removeOp(int opId) =>
      (db.delete(db.noteOutbox)..where((o) => o.id.equals(opId))).go();

  Future<void> markRefused(NoteOutboxItem op, String reason) =>
      db.transaction(() async {
        // What was done after it goes along with it, so that the next edit
        // can correct all of it.
        var delta = Delta();
        var props = <String, dynamic>{};
        for (final change in await _changesOf(op.pageId)) {
          delta = delta.compose(deltaFromJson(change.delta));
          props = {...props, ...jsonDecode(change.payload) as Json};
          if (change.id != op.id) await removeOp(change.id);
        }
        await _updateOp(
            op.id,
            NoteOutboxCompanion(
              delta: Value(deltaToJson(delta)),
              payload: Value(jsonEncode(props)),
              failed: const Value(true),
            ));
        await (db.update(db.notePages)..where((p) => p.id.equals(op.pageId)))
            .write(NotePagesCompanion(sendError: Value(reason)));
      });

  Future<void> retry(String pageId) => db.transaction(() async {
        await (db.update(db.noteOutbox)..where((o) => o.pageId.equals(pageId)))
            .write(const NoteOutboxCompanion(failed: Value(false)));
        await (db.update(db.notePages)..where((p) => p.id.equals(pageId)))
            .write(const NotePagesCompanion(sendError: Value(null)));
      });

  /// Gives up a comment or a change to one that the server refused.
  Future<void> dropComment(NoteOutboxItem op) => db.transaction(() async {
        await removeOp(op.id);
        final row = await _commentRow(op.clientId);
        if (row == null) return;
        final base = row.base;
        if (base == null) {
          await (db.delete(db.noteComments)..where((c) => c.id.equals(row.id)))
              .go();
        } else {
          await (db.update(db.noteComments)..where((c) => c.id.equals(row.id)))
              .write(NoteCommentsCompanion(body: Value(base)));
        }
      });

  // ---- Photos ----

  /// The name that an uploaded photo has on the server, if it is known.
  Future<String?> uploadedPhoto(String local) async =>
      (await (db.select(db.settings)
                ..where((s) => s.key.equals('$_photoPrefix$local')))
              .getSingleOrNull())
          ?.value;

  Future<void> photoUploaded(String local, String ref) =>
      db.transaction(() async {
        await db.into(db.settings).insertOnConflictUpdate(
            SettingsCompanion.insert(key: '$_photoPrefix$local', value: ref));
        await (db.update(db.files)
              ..where((f) => f.key.equals(ChatStore.fileKey(local, 'original'))))
            .write(FilesCompanion(
          key: Value(ChatStore.fileKey(ref, 'original')),
          pinned: const Value(false),
        ));
      });

  /// Puts [replacement], a photo's real name or a space, where [local] stands.
  /// It is just as long, so nothing else moves.
  Future<void> replacePhoto(String pageId, String local, String? replacement) =>
      db.transaction(() async {
        final data = replacement == null ? ' ' : {NoteEmbed.image: replacement};
        bool isLocal(Operation op) =>
            op.data is Map && (op.data as Map)[NoteEmbed.image] == local;
        for (final op in await _changesOf(pageId)) {
          final delta = Delta();
          for (final part in deltaFromJson(op.delta).toList()) {
            delta.push(isLocal(part) ? Operation.insert(data, part.attributes) : part);
          }
          await _updateOp(
              op.id, NoteOutboxCompanion(delta: Value(deltaToJson(delta))));
        }
        final row = await _row(pageId).getSingle();
        final step = Delta();
        for (final part in deltaFromJson(row.content).toList()) {
          isLocal(part)
              ? (step
                ..insert(data, part.attributes)
                ..delete(1))
              : step.retain(part.length!);
        }
        await _save(row, step: step..trim(), props: jsonDecode(row.props) as Json);
      });

  // ---- What the server sent ----

  /// The number of the last change this device has, or null before the first
  /// load.
  Future<int?> cursor() async => int.tryParse((await (db.select(db.settings)
                ..where((s) => s.key.equals(_cursor)))
              .getSingleOrNull())
          ?.value ??
      '');

  Stream<bool> watchLoaded() => (db.select(db.settings)
        ..where((s) => s.key.equals(_cursor)))
      .watchSingleOrNull()
      .map((row) => row != null);

  /// Moves the cursor to [rev], never back.
  Future<void> setCursor(int rev) async {
    if (rev <= (await cursor() ?? -1)) return;
    await db
        .into(db.settings)
        .insertOnConflictUpdate(SettingsCompanion.insert(key: _cursor, value: '$rev'));
  }

  /// Saves the first load. Pages made here before it stay.
  Future<void> addAll(Json answer) => db.transaction(() async {
        await db.batch((batch) => batch.insertAll(
              db.notePages,
              [
                for (final page in (answer['pages'] as List).cast<Json>())
                  NotePagesCompanion.insert(
                    id: page['id'] as String,
                    base: Value(page['rev'] as int),
                    baseContent: page['content'] as String,
                    baseProps: jsonEncode(page['props']),
                    content: page['content'] as String,
                    props: jsonEncode(page['props']),
                    createdBy: Value(page['created_by'] as int?),
                    createdAt: _millis(page['created_at']),
                    updatedBy: Value(page['updated_by'] as int?),
                    updatedAt: _millis(page['updated_at']),
                  ),
              ],
              mode: InsertMode.insertOrIgnore,
            ));
        for (final comment in (answer['comments'] as List).cast<Json>()) {
          await applyComment(comment);
        }
        await setCursor(answer['rev'] as int);
      });

  static int _millis(Object? time) =>
      DateTime.parse(time! as String).millisecondsSinceEpoch;

  /// Adds a change from the server to the page below what was done here.
  Future<void> applyChange(Json change) => db.transaction(() async {
        final pageId = change['page_id'] as String;
        final rev = change['rev'] as int;
        final at = _millis(change['created_at']);
        final author = change['author_id'] as int?;
        var row = await _row(pageId).getSingleOrNull();
        if (row == null) {
          await db.into(db.notePages).insert(NotePagesCompanion.insert(
                id: pageId,
                baseContent: '[]',
                baseProps: '{}',
                content: '[]',
                props: '{}',
                createdBy: Value(author),
                createdAt: at,
                updatedAt: at,
              ));
          row = await _row(pageId).getSingle();
        }
        if (rev <= row.base) return;

        final theirs = deltaFromJson(change['delta'] as String);
        final baseProps = {
          ...jsonDecode(row.baseProps) as Json,
          ...change['props'] as Json,
        };
        final pending = await _changesOf(pageId);
        final own = pending
            .where((op) => op.clientId == change['client_id'])
            .firstOrNull;
        var step = Delta();
        if (own != null) {
          await removeOp(own.id);
        } else {
          step = theirs;
          for (final op in pending) {
            final mine = deltaFromJson(op.delta);
            // Where both insert, what the server has comes first.
            await _updateOp(
                op.id,
                NoteOutboxCompanion(
                    delta: Value(deltaToJson(step.transform(mine, true)))));
            step = mine.transform(step, false);
          }
        }
        await _save(
          row,
          step: step,
          props: {
            ...baseProps,
            for (final op in pending)
              if (op.id != own?.id) ...jsonDecode(op.payload) as Json,
          },
          more: NotePagesCompanion(
            base: Value(rev),
            baseContent: Value(deltaToJson(
                deltaFromJson(row.baseContent).compose(theirs))),
            baseProps: Value(jsonEncode(baseProps)),
            updatedBy: Value(author),
            updatedAt: Value(at),
          ),
        );
      });

  Future<void> applyComment(Json comment) => db.transaction(() async {
        final id = comment['id'] as String;
        final rev = comment['rev'] as int;
        final row = await _commentRow(id);
        if (row != null && rev <= row.rev) return;
        final waiting = await (db.select(db.noteOutbox)
              ..where((o) =>
                  o.clientId.equals(id) & o.kind.equals(NoteOp.updateComment))
              ..orderBy([(o) => OrderingTerm.asc(o.id)]))
            .get();
        await db.into(db.noteComments).insertOnConflictUpdate(
              NoteCommentsCompanion.insert(
                id: id,
                pageId: comment['page_id'] as String,
                rev: Value(rev),
                base: Value(jsonEncode(comment)),
                body: jsonEncode({
                  ...comment,
                  for (final op in waiting) ...jsonDecode(op.payload) as Json,
                }),
              ),
            );
      });
}
