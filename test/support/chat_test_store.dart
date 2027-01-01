import 'dart:ffi';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_database.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';
import 'package:sqlite3/open.dart';

/// An empty chat store in memory, closed after the test.
ChatStore memoryChatStore() {
  open.overrideFor(OperatingSystem.linux, () {
    try {
      return DynamicLibrary.open('libsqlite3.so');
    } on ArgumentError {
      // Without the development package only this name exists.
      return DynamicLibrary.open('libsqlite3.so.0');
    }
  });
  final db = ChatDatabase(DatabaseConnection(
    NativeDatabase.memory(),
    // Widget tests fail when a timer is left.
    closeStreamsSynchronously: true,
  ));
  addTearDown(db.close);
  return ChatStore(db);
}
