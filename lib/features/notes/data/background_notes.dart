import '../domain/note_page.dart';
import '../domain/note_reminders.dart';
import 'notes_api.dart';

/// Announces tasks and replies while the app is not in front. Like
/// `BackgroundChat`, it never touches the app's own store.
class BackgroundNotes {
  BackgroundNotes({
    required this.api,
    required this.enabled,
    required this.showsText,
    required this.lastSeen,
    required this.show,
  });

  final NotesApi api;
  final Future<bool> Function() enabled;
  final Future<bool> Function() showsText;

  /// The last change that the app itself had when it was in front.
  final Future<int?> Function() lastSeen;
  final Future<void> Function(NoteAlert alert, String title, String body) show;

  int _newest = 0;

  Future<void> catchUp() async {
    final seen = await lastSeen();
    final known = seen == null || _newest > seen ? _newest : seen;
    final answer = await api.alerts(known == 0 ? null : known);
    for (final alert in (answer['alerts'] as List).cast<Json>()) {
      await _announce(alert);
    }
    _newest = answer['rev'] as int;
  }

  /// [quiet] when the user is looking at the app on another device, which
  /// shows it.
  Future<void> receive(Json alert, {required bool quiet}) async {
    _newest = alert['rev'] as int;
    if (!quiet) await _announce(alert);
  }

  Future<void> _announce(Json json) async {
    if (!await enabled()) return;
    final alert = NoteAlert.fromJson(json);
    final text = alert.wording(showText: await showsText());
    await show(alert, text.title, text.body);
  }
}
