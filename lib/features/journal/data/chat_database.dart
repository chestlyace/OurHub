import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

import '../../notes/data/note_tables.dart';

part 'chat_database.g.dart';

@TableIndex(name: 'messages_order', columns: {#serverId, #createdAt})
class Messages extends Table {
  TextColumn get localId => text()();
  IntColumn get serverId => integer().nullable().unique()();
  IntColumn get rev => integer().withDefault(const Constant(0))();
  IntColumn get authorId => integer()();

  /// In milliseconds since 1970.
  IntColumn get createdAt => integer()();

  /// The message as JSON, in the server's format.
  TextColumn get body => text()();

  /// Deleted here, while the server doesn't know yet.
  BoolColumn get hidden => boolean().withDefault(const Constant(false))();
  TextColumn get sendError => text().nullable()();

  @override
  Set<Column> get primaryKey => {localId};
}

/// What was done on this device and the server hasn't confirmed, in order.
@DataClassName('OutboxItem')
class Outbox extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get localId => text()();
  TextColumn get kind => text()();
  TextColumn get payload => text()();

  /// The server may have received it, even if no answer arrived.
  BoolColumn get started => boolean().withDefault(const Constant(false))();

  /// Refused by the server. It waits for the user to try again.
  BoolColumn get failed => boolean().withDefault(const Constant(false))();
}

/// Photos and voice notes: waiting to be uploaded, or kept after downloading.
@DataClassName('StoredFile')
class Files extends Table {
  TextColumn get key => text()();
  BlobColumn get bytes => blob()();
  IntColumn get size => integer()();
  IntColumn get usedAt => integer()();

  /// Not uploaded yet, so this is the only copy.
  BoolColumn get pinned => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {key};
}

@DataClassName('Setting')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// This device's own copy of the conversation and the notes.
@DriftDatabase(tables: [
  Messages,
  Outbox,
  Files,
  Settings,
  NotePages,
  NoteOutbox,
  NoteComments,
])
class ChatDatabase extends _$ChatDatabase {
  ChatDatabase(super.e);

  ChatDatabase.onDevice()
      : super(driftDatabase(
          name: 'twofold_chat',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ));

  @override
  int get schemaVersion => 2;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onUpgrade: (migrator, from, to) async {
          if (from < 2) {
            await migrator.createTable(notePages);
            await migrator.createTable(noteOutbox);
            await migrator.createTable(noteComments);
          }
        },
      );
}
