import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/journal/data/background_chat.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';
import 'package:ourhub/features/notes/data/background_notes.dart';
import 'package:ourhub/features/notes/data/notes_api.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/notes/domain/note_reminders.dart';

import '../../support/chat_overrides.dart';
import '../../support/fake_chat_server.dart';
import '../../support/fake_server.dart';

const _id = '11111111-2222-3333-4444-555555555555';

NotePage _page(Map<String, dynamic> props, Delta content) => NotePage(
      id: _id,
      props: NoteProps({'title': 'Trip', ...props}),
      content: content,
      createdAt: DateTime(2026, 5, 31, 20),
      updatedAt: DateTime(2026, 6),
    );

Delta _tasks(List<(String, {String due, int? person, bool done})> tasks) {
  final delta = Delta();
  for (final (text, :due, :person, :done) in tasks) {
    delta.insert(text);
    if (person != null) delta.insert({NoteEmbed.person: '$person'});
    delta
      ..insert({NoteEmbed.due: due})
      ..insert('\n', {'list': done ? 'checked' : 'unchecked'});
  }
  return delta;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('pages and tasks that concern the user get a reminder', () {
    final content = _tasks([
      ('Passport', due: '2027-03-01T08:30', person: 1, done: false),
      ('Tickets', due: '2027-03-02T09:00', person: null, done: false),
      ('Only a day', due: '2027-03-02', person: null, done: false),
      ('For Ben', due: '2027-03-02T09:00', person: 2, done: false),
      ('Done', due: '2027-03-02T09:00', person: null, done: true),
    ]);
    const weekly = {
      'reminder_cadence': 'weekly',
      'reminder_hour': 7,
      'reminder_minute': 15,
    };
    final found = noteReminders([_page(weekly, content)], 1);
    expect([for (final r in found) (r.body, r.cadence, r.at)], [
      ('Reminder: Trip', ReminderCadence.weekly, DateTime(2026, 5, 31, 7, 15)),
      ('Passport', null, DateTime(2027, 3, 1, 8, 30)),
      ('Tickets', null, DateTime(2027, 3, 2, 9)),
    ]);
    for (final gone in ['deleted', 'is_template']) {
      expect(noteReminders([_page({...weekly, gone: true}, content)], 1),
          isEmpty);
    }
  });

  test('a phone schedules what is still ahead and drops the rest', () async {
    final pending = <int, String?>{};
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('dexterous.com/flutter/local_notifications'),
            (call) async {
      final arguments = call.arguments;
      switch (call.method) {
        case 'initialize' || 'requestNotificationsPermission':
          return true;
        case 'zonedSchedule':
          pending[arguments['id'] as int] = arguments['payload'] as String?;
        case 'cancel':
          pending.remove(arguments['id']);
        case 'pendingNotificationRequests':
          return [
            for (final id in pending.keys)
              {'id': id, 'title': '', 'body': '', 'payload': ''}
          ];
      }
      return null;
    });
    final service = LocalReminderService();
    await service.init();
    pending[eventNotificationId(1)] = 'event';

    NoteReminder task(DateTime at) =>
        (pageId: _id, title: 'Trip', body: 'Pack', cadence: null, at: at);
    final now = DateTime.now();
    await service.syncNotes([
      task(now.subtract(const Duration(hours: 1))),
      for (var i = 1; i <= 30; i++) task(now.add(Duration(days: i))),
      (
        pageId: _id,
        title: 'Trip',
        body: 'Reminder: Trip',
        cadence: ReminderCadence.monthly,
        at: DateTime(2026, 5, 31, 9),
      ),
    ]);
    expect(pending, hasLength(1 + 1 + 20));
    expect(pageOfNotification(pending[0]), _id);

    await service.syncNotes([]);
    expect(pending.keys, [eventNotificationId(1)]);
  });

  test('a tapped notification leads to its page', () {
    expect(pageOfNotification('note-$_id'), _id);
    expect(pageOfNotification('page-$_id'), _id);
    expect(pageOfNotification('task-$_id-3'), _id);
    for (final other in [null, 'chat', 'event-3', 'note-7']) {
      expect(pageOfNotification(other), isNull);
    }
  });

  group('with the app closed', () {
    late FakeServer server;
    late FakeRealtime realtime;
    late List<String> shown;
    late bool enabled, showsText;
    late int seen;

    Map<String, dynamic> alert(int rev, {String kind = 'task'}) => {
          'rev': rev,
          'page_id': _id,
          'kind': kind,
          'page_title': 'Trip',
          'author_name': 'Ben',
          'text': 'Pack',
        };

    setUp(() {
      shown = [];
      enabled = true;
      showsText = false;
      seen = 4;
      server = FakeServer({
        'GET /notes/alerts': (request) {
          final after = request.queryParameters['after'] as int;
          return {
            'alerts': [
              for (final rev in [3, 6]) if (rev > after) alert(rev),
            ],
            'rev': 6,
          };
        },
      });
      final chat = BackgroundChat(
        api: ChatApi(FakeChatServer().dioFor(1)),
        myId: 1,
        createService: (onMessage) => realtime = FakeRealtime(onMessage),
        showsText: () async => showsText,
        show: (_, _) async {},
        clear: () async {},
        notes: BackgroundNotes(
          api: NotesApi(server.dio),
          enabled: () async => enabled,
          showsText: () async => showsText,
          lastSeen: () async => seen,
          show: (alert, title, body) async =>
              shown.add('${alert.pageId == _id} $title: $body'),
        ),
      );
      addTearDown(chat.dispose);
      chat.setAppInFront(false);
    });

    Future<void> connect() async {
      realtime.open();
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }

    Future<void> receive(Map<String, dynamic> alert, {bool quiet = false}) {
      realtime
          .onMessage({'type': 'note_alert', 'alert': alert, 'quiet': quiet});
      return Future<void>.delayed(const Duration(milliseconds: 30));
    }

    test('only what the app has not seen is announced, once', () async {
      await connect();
      expect(shown, ['true Twofold: You were given a task']);
      await connect();
      expect(shown, hasLength(1));
      await receive(alert(7, kind: 'reply'));
      expect(shown.last, 'true Twofold: New reply to your comment');
    });

    test('the text shows only when asked to', () async {
      showsText = true;
      await connect();
      await receive(alert(7, kind: 'reply'));
      expect(shown, [
        'true Ben gave you a task: Pack · Trip',
        'true Ben replied: Pack · Trip',
      ]);
    });

    test('nothing comes when turned off or in use elsewhere', () async {
      await receive(alert(7), quiet: true);
      enabled = false;
      await receive(alert(8));
      expect(shown, isEmpty);
    });
  });
}
