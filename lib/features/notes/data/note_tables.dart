import 'package:drift/drift.dart';

/// A page as this device has it. Deltas are stored as JSON.
@DataClassName('NoteRow')
class NotePages extends Table {
  TextColumn get id => text()();

  /// The page's last change the server sent, and the page after it.
  /// 0 while the server doesn't know the page.
  IntColumn get base => integer().withDefault(const Constant(0))();
  TextColumn get baseContent => text()();
  TextColumn get baseProps => text()();

  /// The page with the changes that still wait in the outbox. This is shown.
  TextColumn get content => text()();
  TextColumn get props => text()();

  /// Rises with every change of [content]. [step] is the last one.
  IntColumn get seq => integer().withDefault(const Constant(0))();
  TextColumn get step => text().withDefault(const Constant('[]'))();
  TextColumn get sendError => text().nullable()();
  IntColumn get createdBy => integer().nullable()();
  IntColumn get createdAt => integer()();
  IntColumn get updatedBy => integer().nullable()();
  IntColumn get updatedAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

/// What was done on this device and the server hasn't confirmed, in order.
@DataClassName('NoteOutboxItem')
class NoteOutbox extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get pageId => text()();
  TextColumn get kind => text()();

  /// The change's or comment's own ID, so that sending it twice does no harm.
  TextColumn get clientId => text()();
  TextColumn get delta => text().withDefault(const Constant('[]'))();
  TextColumn get payload => text()();

  /// The server may have received it, so nothing is added to it any more.
  BoolColumn get started => boolean().withDefault(const Constant(false))();
  BoolColumn get failed => boolean().withDefault(const Constant(false))();
}

@DataClassName('NoteCommentRow')
class NoteComments extends Table {
  TextColumn get id => text()();
  TextColumn get pageId => text()();
  IntColumn get rev => integer().withDefault(const Constant(0))();

  /// As the server has it, or null while it doesn't.
  TextColumn get base => text().nullable()();

  /// With the changes that still wait in the outbox.
  TextColumn get body => text()();

  @override
  Set<Column> get primaryKey => {id};
}
