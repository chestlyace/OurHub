import 'dart:convert';

import 'package:drift/drift.dart';

import '../domain/chat_message.dart';
import 'chat_database.dart';

typedef Json = Map<String, dynamic>;

/// Kinds of outbox items.
abstract final class Op {
  static const send = 'send';
  static const edit = 'edit';
  static const delete = 'delete';
  static const react = 'react';
}

/// Reads and writes this device's copy of the conversation.
class ChatStore {
  ChatStore(this.db);

  final ChatDatabase db;

  static const _owner = 'owner';
  static const _cursor = 'cursor';
  static const _complete = 'history_complete';
  static const _receipts = 'receipts';
  static const _myRead = 'my_read';

  /// Downloaded files are removed, least recently used first, beyond this.
  static const _maxFileBytes = 300 * 1024 * 1024;

  /// Messages that were already read from JSON, to avoid doing it on every change.
  final _parsed = <String, (String, String?, ChatMessage)>{};

  // ---- Ownership ----

  /// Empties the store unless it already belongs to [owner], so nobody ever
  /// sees the conversation of the last person who used this device.
  Future<void> claim(String owner) => db.transaction(() async {
        _claimedBy = owner;
        if (await _read(_owner) == owner) return;
        await clear();
        await _write(_owner, owner);
      });

  String? _claimedBy;

  /// False once someone else signed in on this device, in another tab.
  Future<bool> get isMine async =>
      _claimedBy == null || await _read(_owner) == _claimedBy;

  Future<void> _requireMine() async {
    if (!await isMine) throw StateError('The store belongs to someone else');
  }

  Future<void> clear() async {
    await db.transaction(() async {
      for (final table in db.allTables) {
        await db.delete(table).go();
      }
    });
    _parsed.clear();
  }

  // ---- Reading ----

  /// The newest [limit] messages, oldest first, updated on every change.
  Stream<List<ChatMessage>> watchNewest(int limit) =>
      _newest(limit).watch().map(_toMessages);

  Future<List<ChatMessage>> newest(int limit) async =>
      _toMessages(await _newest(limit).get());

  Selectable<Message> _newest(int limit) => db.select(db.messages)
    ..where((m) => m.hidden.equals(false))
    ..orderBy([
      // Unsent messages follow everything the server has.
      (m) => OrderingTerm.desc(m.serverId.isNull()),
      (m) => OrderingTerm.desc(m.serverId),
      (m) => OrderingTerm.desc(m.createdAt),
    ])
    ..limit(limit);

  List<ChatMessage> _toMessages(List<Message> rows) =>
      [for (final row in rows.reversed) _toMessage(row)];

  /// Whether the newest messages were loaded at least once.
  Stream<bool> watchLoaded() => (db.select(db.settings)
        ..where((s) => s.key.equals(_cursor)))
      .watchSingleOrNull()
      .map((row) => row != null);

  /// Null when it was deleted or isn't on this device.
  Stream<ChatMessage?> watchByServerId(int id) => (db.select(db.messages)
        ..where((m) => m.serverId.equals(id) & m.hidden.equals(false)))
      .watchSingleOrNull()
      .map((row) => row == null ? null : _toMessage(row));

  Stream<int> watchUnread(int myId) => db.customSelect(
        'SELECT COUNT(*) AS n FROM messages WHERE server_id IS NOT NULL '
        'AND author_id <> ?1 AND NOT hidden AND server_id > '
        "COALESCE((SELECT CAST(value AS INTEGER) FROM settings WHERE key = '$_myRead'), 0)",
        variables: [Variable.withInt(myId)],
        readsFrom: {db.messages, db.settings},
      ).watchSingle().map((row) => row.read<int>('n'));

  Stream<Map<int, Receipt>> watchReceipts() => (db.select(db.settings)
        ..where((s) => s.key.equals(_receipts)))
      .watchSingleOrNull()
      .map((row) => receiptsFromJson(row?.value));

  Stream<List<ChatMessage>> watchPhotos(int limit) => db
      .customSelect(
        "SELECT * FROM messages WHERE NOT hidden AND json_array_length(body, '\$.image_urls') > 0 "
        'AND server_id IS NOT NULL ORDER BY server_id DESC LIMIT ?1',
        variables: [Variable.withInt(limit)],
        readsFrom: {db.messages},
      )
      .watch()
      .map((rows) =>
          [for (final row in rows) _toMessage(db.messages.map(row.data))]);

  /// Messages containing [text] that are on this device, newest first.
  Future<List<ChatMessage>> search(String text) async {
    final rows = await db.customSelect(
      "SELECT * FROM messages WHERE NOT hidden AND instr(lower(json_extract(body, '\$.text')), ?1) > 0 "
      'ORDER BY server_id IS NULL DESC, server_id DESC LIMIT 50',
      variables: [Variable.withString(text.toLowerCase())],
    ).get();
    return [for (final row in rows) _toMessage(db.messages.map(row.data))];
  }

  Future<Message?> row(String localId) =>
      (db.select(db.messages)..where((m) => m.localId.equals(localId)))
          .getSingleOrNull();

  /// How many of the newest messages to show for [id] to be among them.
  Future<int> countFrom(int id) async {
    final row = await db.customSelect(
      'SELECT COUNT(*) AS n FROM messages WHERE NOT hidden AND (server_id IS NULL OR server_id >= ?1)',
      variables: [Variable.withInt(id)],
    ).getSingle();
    return row.read<int>('n');
  }

  /// The first message written at or after [time].
  Future<int?> firstSince(DateTime time) async {
    final row = await db.customSelect(
      'SELECT MIN(server_id) AS id FROM messages WHERE NOT hidden AND created_at >= ?1',
      variables: [Variable.withInt(time.millisecondsSinceEpoch)],
    ).getSingle();
    return row.readNullable<int>('id');
  }

  // ---- What the server sent ----

  /// The number of the last change this device has, or null before the first load.
  Future<int?> cursor() async => int.tryParse(await _read(_cursor) ?? '');

  Future<void> setCursor(int rev) => _write(_cursor, '$rev');

  /// Whether the whole history is on this device.
  Future<bool> historyComplete() async => await _read(_complete) == '1';

  Future<({int? id, DateTime? time})> oldest() async {
    final row = await (db.select(db.messages)
          ..where((m) => m.serverId.isNotNull())
          ..orderBy([(m) => OrderingTerm.asc(m.serverId)])
          ..limit(1))
        .getSingleOrNull();
    return (
      id: row?.serverId,
      time: row == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row.createdAt),
    );
  }

  Future<int> newestId() async {
    final max = db.messages.serverId.max();
    final row =
        await (db.selectOnly(db.messages)..addColumns([max])).getSingle();
    return row.read(max) ?? 0;
  }

  /// Saves a page of older messages that directly precede the stored ones.
  Future<void> addHistory(List<Json> entries, {required bool hasMore}) =>
      db.transaction(() async {
        await _save(entries);
        if (!hasMore) await _write(_complete, '1');
      });

  /// Saves changes that follow the cursor, and moves it to [rev].
  Future<void> applyChanges(List<Json> entries, {int? rev}) =>
      db.transaction(() async {
        await _save(entries,
            oldestId: await historyComplete() ? null : (await oldest()).id);
        if (rev != null) await setCursor(rev);
      });

  /// All at once, because in a browser every statement is a trip to a worker.
  ///
  /// New entries before [oldestId] are left out. They would have a gap above
  /// them, and come along when scrolling there.
  Future<void> _save(List<Json> entries, {int? oldestId}) async {
    final messages = [
      for (final entry in entries) (ChatMessage.fromJson(entry), entry),
    ];
    final ids = [for (final (message, _) in messages) message.localId];
    final id = db.messages.localId, rev = db.messages.rev;
    final revs = {
      for (final row in await (db.selectOnly(db.messages)
            ..addColumns([id, rev])
            ..where(id.isIn(ids)))
          .get())
        row.read(id): row.read(rev)!,
    };
    final ops = await (db.select(db.outbox)
          ..where((o) => o.localId.isIn(ids))
          ..orderBy([(o) => OrderingTerm.asc(o.id)]))
        .get();

    final rows = <MessagesCompanion>[];
    for (final (message, entry) in messages) {
      final known = revs[message.localId];
      if (known != null && known > message.rev) continue;
      if (message.deleted) {
        if (known != null) await remove(message.localId);
        continue;
      }
      if (known == null && oldestId != null && message.id! < oldestId) continue;
      final own = ops.where((op) => op.localId == message.localId);
      rows.add(MessagesCompanion.insert(
        localId: message.localId,
        serverId: Value(message.id),
        rev: Value(message.rev),
        authorId: message.authorId,
        createdAt: message.createdAt.millisecondsSinceEpoch,
        body: jsonEncode(own.fold<Json>(entry, (body, op) => _applied(op, body))),
        hidden: Value(own.any((op) => op.kind == Op.delete)),
        sendError: const Value(null),
      ));
    }
    await db.batch(
        (batch) => batch.insertAllOnConflictUpdate(db.messages, rows));
  }

  Future<void> remove(String localId) => db.transaction(() async {
        await (db.delete(db.messages)..where((m) => m.localId.equals(localId)))
            .go();
        await (db.delete(db.outbox)..where((o) => o.localId.equals(localId)))
            .go();
        await (db.delete(db.files)
              ..where((f) => f.key.like('${localRef(localId, '')}%')))
            .go();
        _parsed.remove(localId);
      });

  // ---- What was done here ----

  /// Names file [n] of a message until the upload gives it its real name.
  static String localRef(String localId, Object n) => 'local:$localId/$n';

  /// Shows a new message and queues it, in one step.
  Future<void> addDraft(Json body, Map<String, Attachment> files,
          {String? replyTo}) =>
      db.transaction(() async {
        await _requireMine();
        final localId = body['client_id'] as String;
        for (final MapEntry(key: ref, value: file) in files.entries) {
          await saveFile(fileKey(ref, 'original'), file.bytes, pinned: true);
        }
        await db.into(db.messages).insert(MessagesCompanion.insert(
              localId: localId,
              authorId: body['author_id'] as int,
              createdAt: DateTime.parse(body['created_at'] as String)
                  .millisecondsSinceEpoch,
              body: jsonEncode(body),
            ));
        await _queue(localId, Op.send, {
          'files': {for (final f in files.entries) f.key: f.value.name},
          'reply_to': replyTo,
        });
      });

  /// Shows a change to a message and queues it. [payload] depends on [kind].
  Future<void> addOp(String localId, String kind, Json payload) =>
      db.transaction(() async {
        await _requireMine();
        final message = await row(localId);
        if (message == null) return;
        await _queue(localId, kind, payload);
        final op = (await opsFor(localId)).last;
        await (db.update(db.messages)..where((m) => m.localId.equals(localId)))
            .write(MessagesCompanion(
          body: Value(
              jsonEncode(_applied(op, jsonDecode(message.body) as Json))),
          hidden: Value(message.hidden || kind == Op.delete),
        ));
      });

  Future<void> _queue(String localId, String kind, Json payload) =>
      db.into(db.outbox).insert(OutboxCompanion.insert(
          localId: localId, kind: kind, payload: jsonEncode(payload)));

  static Json _applied(OutboxItem op, Json body) {
    final payload = jsonDecode(op.payload) as Json;
    return switch (op.kind) {
      Op.edit => {...body, 'text': payload['text'], 'edited_at': payload['at']},
      Op.react => {
          ...body,
          'reactions': [
            for (final r in body['reactions'] as List? ?? const [])
              if (r['user_id'] != payload['user_id']) r,
            if (payload['emoji'] != null) payload,
          ],
        },
      _ => body,
    };
  }

  Future<List<OutboxItem>> opsFor(String localId) => (db.select(db.outbox)
        ..where((o) => o.localId.equals(localId))
        ..orderBy([(o) => OrderingTerm.asc(o.id)]))
      .get();

  /// The next thing to send. Changes to a refused message wait with it.
  Future<OutboxItem?> nextOp() async {
    final row = await db
        .customSelect('SELECT o.* FROM outbox o WHERE NOT EXISTS '
            '(SELECT 1 FROM outbox f WHERE f.local_id = o.local_id AND f.failed) '
            'ORDER BY o.id LIMIT 1')
        .getSingleOrNull();
    return row == null ? null : db.outbox.map(row.data);
  }

  Future<int> unsentCount() async {
    final row = await db
        .customSelect(
            "SELECT COUNT(*) AS n FROM outbox WHERE kind = '${Op.send}'")
        .getSingle();
    return row.read<int>('n');
  }

  Future<void> markStarted(int opId) =>
      _updateOp(opId, const OutboxCompanion(started: Value(true)));

  Future<void> removeOp(int opId) =>
      (db.delete(db.outbox)..where((o) => o.id.equals(opId))).go();

  Future<void> _updateOp(int opId, OutboxCompanion values) =>
      (db.update(db.outbox)..where((o) => o.id.equals(opId))).write(values);

  /// The files of [op] that still have to be uploaded, or null once it is sent.
  Future<Iterable<String>?> waitingFiles(OutboxItem op) async {
    final current =
        (await opsFor(op.localId)).where((o) => o.id == op.id).firstOrNull;
    if (current == null) return null;
    return ((jsonDecode(current.payload) as Json)['files'] as Json).keys;
  }

  /// Notes that [ref] was uploaded as [uploaded], so a retry doesn't repeat it.
  Future<void> fileUploaded(OutboxItem op, String ref, String uploaded) =>
      db.transaction(() async {
        final message = await row(op.localId);
        final current =
            (await opsFor(op.localId)).where((o) => o.id == op.id).firstOrNull;
        if (message == null || current == null) return; // Deleted meanwhile.
        final payload = jsonDecode(current.payload) as Json;
        (payload['files'] as Map).remove(ref);
        await _updateOp(
            op.id, OutboxCompanion(payload: Value(jsonEncode(payload))));
        final body = jsonDecode(message.body) as Json;
        await (db.update(db.messages)
              ..where((m) => m.localId.equals(op.localId)))
            .write(MessagesCompanion(
                body: Value(jsonEncode({
          ...body,
          'image_urls': [
            for (final image in body['image_urls'] as List)
              image == ref ? uploaded : image,
          ],
          'voice_url': body['voice_url'] == ref ? uploaded : body['voice_url'],
        }))));
        await (db.update(db.files)
              ..where((f) => f.key.equals(fileKey(ref, 'original'))))
            .write(FilesCompanion(
          key: Value(fileKey(uploaded, 'original')),
          pinned: const Value(false),
        ));
      });

  Future<void> markRefused(OutboxItem op, String reason) =>
      db.transaction(() async {
        await _updateOp(op.id, const OutboxCompanion(failed: Value(true)));
        await (db.update(db.messages)
              ..where((m) => m.localId.equals(op.localId)))
            .write(MessagesCompanion(sendError: Value(reason)));
      });

  Future<void> retry(String localId, DateTime now) => db.transaction(() async {
        await (db.update(db.outbox)..where((o) => o.localId.equals(localId)))
            .write(const OutboxCompanion(failed: Value(false)));
        await (db.update(db.messages)..where((m) => m.localId.equals(localId)))
            .write(MessagesCompanion(
          sendError: const Value(null),
          createdAt: Value(now.millisecondsSinceEpoch),
        ));
      });

  // ---- Read positions ----

  Future<Map<int, Receipt>> receipts() async =>
      receiptsFromJson(await _read(_receipts));

  Future<void> mergeReceipts(Map<int, Receipt> news, {required int myId}) =>
      db.transaction(() async {
        final known = await receipts();
        final merged = {
          ...known,
          for (final MapEntry(:key, :value) in news.entries)
            key: known[key]?.merge(value) ?? value,
        };
        await _write(_receipts, receiptsToJson(merged));
        // Read on another device of mine.
        if (merged[myId] case final mine?) await markRead(mine.readId);
      });

  Future<int> myRead() async => int.parse(await _read(_myRead) ?? '0');

  Future<void> markRead(int id) => db.transaction(() async {
        if (id > await myRead()) await _write(_myRead, '$id');
      });

  // ---- Files ----

  static String fileKey(String ref, String variant) => '$ref#$variant';

  Future<Uint8List?> file(String key) async {
    final row = await (db.select(db.files)..where((f) => f.key.equals(key)))
        .getSingleOrNull();
    if (row == null) return null;
    await (db.update(db.files)..where((f) => f.key.equals(key))).write(
        FilesCompanion(usedAt: Value(DateTime.now().millisecondsSinceEpoch)));
    return row.bytes;
  }

  Future<void> saveFile(String key, List<int> bytes,
      {bool pinned = false}) async {
    await db.into(db.files).insertOnConflictUpdate(FilesCompanion.insert(
          key: key,
          bytes: Uint8List.fromList(bytes),
          size: bytes.length,
          usedAt: DateTime.now().millisecondsSinceEpoch,
          pinned: Value(pinned),
        ));
    await db.customUpdate(
      'DELETE FROM files WHERE NOT pinned AND key IN (SELECT key FROM '
      '(SELECT key, SUM(size) OVER (ORDER BY used_at DESC, key) AS total '
      'FROM files WHERE NOT pinned) WHERE total > $_maxFileBytes)',
      updates: {db.files},
      updateKind: UpdateKind.delete,
    );
  }

  // ---- Helpers ----

  Future<String?> _read(String key) async =>
      (await (db.select(db.settings)..where((s) => s.key.equals(key)))
              .getSingleOrNull())
          ?.value;

  Future<void> _write(String key, String value) => db
      .into(db.settings)
      .insertOnConflictUpdate(SettingsCompanion.insert(key: key, value: value));

  ChatMessage _toMessage(Message row) {
    final known = _parsed[row.localId];
    if (known != null && known.$1 == row.body && known.$2 == row.sendError) {
      return known.$3;
    }
    final message = ChatMessage.fromJson(jsonDecode(row.body) as Json,
        sendError: row.sendError);
    _parsed[row.localId] = (row.body, row.sendError, message);
    return message;
  }
}
