import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ourhub/features/journal/data/chat_providers.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';
import 'package:ourhub/features/journal/data/journal_realtime_service.dart';
import 'package:ourhub/features/notes/data/notes_api.dart';
import 'package:ourhub/features/notes/data/notes_providers.dart';

import 'chat_test_store.dart';
import 'fake_notes_server.dart';

/// A live connection that the test controls.
class FakeRealtime extends JournalRealtimeService {
  FakeRealtime(void Function(Json message) onMessage)
      : super(
          baseUrl: '',
          readToken: () async => null,
          renewToken: () async {},
          onMessage: onMessage,
        );

  final active = <bool>[];
  final notes = <Map<String, dynamic>?>[];
  int typed = 0;

  @override
  Future<void> connect() async {}

  @override
  Future<void> reconnect() async {}

  @override
  void disconnect() {}

  @override
  void setActive(bool value) => active.add(value);

  @override
  void typing() => typed++;

  @override
  void showNote(Map<String, dynamic>? note) => notes.add(note);

  void open() {
    connected.value = true;
    onMessage({'type': 'ready'});
  }
}

/// Keeps the chat and the notes in memory and off the network. [onRealtime]
/// gets each live connection as it is made.
List<Override> chatOverrides({
  ChatStore? store,
  FakeNotesServer? notes,
  void Function(FakeRealtime realtime)? onRealtime,
}) =>
    [
      chatStoreProvider.overrideWithValue(store ?? memoryChatStore()),
      notesApiProvider.overrideWithValue(
          NotesApi((notes ?? FakeNotesServer()).dioFor(1))),
      realtimeFactoryProvider.overrideWithValue((onMessage) {
        final realtime = FakeRealtime(onMessage);
        onRealtime?.call(realtime);
        return realtime;
      }),
    ];
