import 'package:dart_quill_delta/dart_quill_delta.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/notes/data/notes_providers.dart';
import 'package:ourhub/features/notes/domain/note_page.dart';
import 'package:ourhub/features/today/data/today_providers.dart';
import 'package:ourhub/features/today/presentation/memories_screen.dart';
import 'package:ourhub/features/today/presentation/questions_screen.dart';
import 'package:ourhub/features/today/presentation/today_screen.dart';
import 'package:ourhub/shared/dates.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/chat_overrides.dart';
import '../../support/fake_server.dart';

const _ana = OurUser(id: 1, name: 'Ana', role: 'owner', favoriteColor: '#FF6B6B');
const _ben =
    OurUser(id: 2, name: 'Ben', role: 'partner', favoriteColor: '#4D96FF');

void main() {
  final now = DateTime.now();
  final today = dayOf(now);
  late FakeServer server;
  late ProviderContainer container;

  Map<String, dynamic> question({String? mine, String? theirs, bool? has}) => {
        'day': isoDay(today),
        'question': 'What made you smile?',
        'my_answer': mine,
        'partner_answer': theirs,
        'partner_answered': has ?? theirs != null,
      };

  Map<String, dynamic> occurrence({bool a = false, bool b = false}) => {
        'occurrence_date': isoDay(today),
        'due_at': DateTime(now.year, now.month, now.day, 22).toIso8601String(),
        'effective_due_at':
            DateTime(now.year, now.month, now.day, 22).toIso8601String(),
        'status': a && b ? 'done' : 'pending',
        'a_done': a,
        'b_done': b,
        'my_slot': 'a',
        'rescheduled': false,
      };

  setUp(() {
    SharedPreferences.setMockInitialValues(
        {'access_token': 'token', 'user_id': 1});
    server = FakeServer({
      'GET /questions/today': question(has: true),
      'PUT /questions/today': (RequestOptions r) =>
          question(mine: (r.data as Map)['text'] as String, theirs: 'The sea'),
      'GET /calendar': {
        'events': [
          {
            'id': 5,
            'couple_id': 1,
            'title': 'Anniversary',
            'start_at': DateTime(now.year, now.month, now.day + 12)
                .toIso8601String(),
            'end_at': null,
            'all_day': true,
            'location': null,
            'is_major': true,
            'reminder_lead_minutes': null,
            'google_event_id': null,
            'created_by': 1,
            'repeat': 'yearly',
            'repeat_until': null,
          }
        ]
      },
      'GET /prayer/schedules': {
        'schedules': [
          {
            'id': 3,
            'couple_id': 1,
            'created_by': 1,
            'title': 'Evening prayer',
            'weekdays': [0, 1, 2, 3, 4, 5, 6],
            'time': '21:00',
            'grace_minutes': 60,
            'reminder_enabled': true,
          }
        ]
      },
      'GET /prayer/schedules/3/occurrences': {
        'occurrences': [occurrence(b: true)]
      },
      'POST /reading/plans/2/chapters/1/confirm': <String, dynamic>{},
      'GET /reading/plans': {
        'plans': [
          {
            'id': 2,
            'couple_id': 1,
            'created_by': 1,
            'title': 'The Gospel of John',
            'source_type': 'bible',
            'total_chapters': 21,
            'start_date': isoDay(today),
            'end_date': isoDay(today.add(const Duration(days: 20))),
            'reminder_enabled': true,
            'done_chapters': 0,
            'progress_pct': 0,
            'first_chapter': 998,
            'behind': 0,
            'today': [
              {
                'chapter_number': 1,
                'due_date': isoDay(today),
                'effective_due_date': isoDay(today),
                'status': 'pending',
                'a_done': false,
                'b_done': false,
                'my_slot': 'a',
                'rescheduled': false,
                'notes': null,
              }
            ],
          }
        ]
      },
      'GET /news': {
        'last_id': 8,
        'news': [
          for (final (id, kind, text, tag) in [
            (4, 'prayer', 'Ben prayed: Evening prayer', 'prayer-3'),
            (5, 'event', 'Ben added Anniversary', 'event-5'),
            (6, 'thinking', 'Ben is thinking of you', 'thinking'),
            (8, 'reading', 'Ben read John 1', 'reading-2'),
          ])
            {
              'id': id,
              'kind': kind,
              'text': text,
              'tag': tag,
              'author_id': 2,
              'author_name': 'Ben',
              'created_at': now.toUtc().toIso8601String(),
            }
        ]
      },
      'POST /news/thinking': null,
      'GET /journal/memories': {
        'entries': [
          {
            'id': 1,
            'author_id': 2,
            'author_name': 'Ben',
            'author_favorite_color': '#4D96FF',
            'text': 'We found the little beach',
            'mood': 'happy',
            'created_at':
                DateTime(now.year - 2, now.month, now.day, 10).toIso8601String(),
          }
        ]
      },
      'GET /journal/moods': {
        'moods': [
          {'day': isoDay(today), 'user_id': 1, 'mood': 'calm', 'entry_id': 3},
          {'day': isoDay(today), 'user_id': 2, 'mood': 'happy', 'entry_id': 4},
        ]
      },
      'GET /questions': (RequestOptions r) =>
          r.queryParameters.containsKey('before')
              ? {
                  'has_more': false,
                  'questions': [
                    {
                      'day': '2026-01-01',
                      'question': 'What is home?',
                      'my_answer': 'You',
                      'partner_answer': null,
                      'partner_answered': false,
                    }
                  ]
                }
              : {
                  'has_more': true,
                  'questions': [
                    {
                      'day': '2026-01-02',
                      'question': 'Where next?',
                      'my_answer': 'Lisbon',
                      'partner_answer': 'Porto',
                      'partner_answered': true,
                    }
                  ]
                },
    });
  });

  NotePage page() => NotePage(
        id: 'p1',
        props: const NoteProps({'title': 'Home', 'kind': 'todo'}),
        content: Delta()
          ..insert('Buy a lamp')
          ..insert('\n', {'list': 'unchecked'})
          ..insert('Call mum')
          ..insert('\n', {'list': 'checked'}),
        updatedAt: now,
        createdAt: now,
      );

  /// The server answers between frames.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> start(WidgetTester tester,
      {Size size = const Size(390, 2600),
      OurUser? partner = _ben,
      double textScale = 1,
      List<Override> overrides = const []}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [
      ...chatOverrides(),
      ...overrides,
      apiClientProvider.overrideWithValue(server.dio),
      allNotesProvider.overrideWith((ref) => Stream.value([page()])),
      coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
            couple: Couple(
                id: 1,
                inviteCode: 'ABC123',
                accentColor: '#adc6ff',
                createdAt: DateTime.utc(2026)),
            user: _ana,
            partner: partner,
          )),
    ]);
    addTearDown(container.dispose);
    await container.read(coupleWithUserProvider.future);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: MaterialApp.router(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        routerConfig: GoRouter(routes: [
          GoRoute(path: '/', builder: (_, _) => const TodayScreen()),
          GoRoute(
              path: '/questions', builder: (_, _) => const QuestionsScreen()),
          GoRoute(path: '/memories', builder: (_, _) => const MemoriesScreen()),
          GoRoute(
              path: '/settings',
              builder: (_, _) => const Scaffold(body: Text('the settings'))),
        ]),
      ),
    ));
    await settle(tester);
  }

  testWidgets('shows what today holds', (tester) async {
    await start(tester);
    for (final text in [
      'What made you smile?',
      'Ben has answered. Answer to see it.',
      'Evening prayer',
      formatClock('21:00'),
      'John 1',
      'The Gospel of John',
      'Anniversary',
      'Buy a lamp',
      'Ben read John 1',
      'On this day, 2 years ago',
      'We found the little beach',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('in 12 days'), findsOneWidget);
    expect(find.text('Call mum'), findsNothing);
  });

  testWidgets('an answer opens the other one', (tester) async {
    await start(tester);
    await tester.enterText(find.byType(TextField), ' You did ');
    await tester.pump();
    await tester.tap(find.text('Answer'));
    await settle(tester);
    expect(find.text('You did'), findsOneWidget);
    expect(find.text('The sea'), findsOneWidget);
    expect(find.text('Change my answer'), findsNothing);
    final sent = server.requests.firstWhere((r) => r.method == 'PUT');
    expect(sent.data, {'text': 'You did', 'day': isoDay(today)});
  });

  testWidgets('an answer that can not be saved stays in the field',
      (tester) async {
    server.failing.add('PUT /questions/today');
    await start(tester);
    await tester.enterText(find.byType(TextField), 'You did');
    await tester.pump();
    await tester.tap(find.text('Answer'));
    await settle(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.widgetWithText(TextField, 'You did'), findsOneWidget);
  });

  testWidgets('an answer can change until both have answered', (tester) async {
    server.routes['GET /questions/today'] = question(mine: 'Tea');
    await start(tester);
    expect(find.text('Ben hasn’t answered yet.'), findsOneWidget);
    await tester.tap(find.text('Change my answer'));
    await settle(tester);
    expect(find.widgetWithText(TextField, 'Tea'), findsOneWidget);
  });

  testWidgets('begins anew when the app is opened on another day',
      (tester) async {
    var day = DateTime(today.year, today.month, today.day - 1);
    await start(tester, overrides: [todayProvider.overrideWith((ref) => day)]);
    expect(find.text(formatShortDate(day)), findsOneWidget);
    day = today;
    server.requests.clear();
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(find.text(formatShortDate(today)), findsOneWidget);
    expect(
        server.calls,
        containsAll([
          'GET /questions/today',
          'GET /prayer/schedules',
          'GET /prayer/schedules/3/occurrences',
          'GET /reading/plans',
          'GET /calendar',
        ]));
  });

  testWidgets('prayer and reading can be ticked here', (tester) async {
    server.routes['POST /prayer/schedules/3/occurrences/${isoDay(today)}/confirm'] =
        occurrence(a: true, b: true);
    final semantics = tester.ensureSemantics();
    await start(tester);
    await tester.tap(find.bySemanticsLabel('You, Evening prayer'));
    await settle(tester);
    expect(find.text('Together'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('You, John 1'));
    await tester.pump();
    await settle(tester);
    expect(
        server.calls,
        containsAllInOrder([
          'POST /prayer/schedules/3/occurrences/${isoDay(today)}/confirm',
          'POST /reading/plans/2/chapters/1/confirm',
        ]));
    semantics.dispose();
  });

  testWidgets('a tap leads to where it belongs', (tester) async {
    await start(tester);
    await tester.tap(find.text('Anniversary'));
    expect(container.read(homeTabProvider), HomeTab.calendar);
    expect(container.read(itemToOpenProvider), 'event-5');
    await tester.tap(find.text('Ben read John 1'));
    expect(container.read(homeTabProvider), HomeTab.spiritual);
    expect(container.read(itemToOpenProvider), 'reading-2');
    await settle(tester);
  });

  testWidgets('tells the partner that you think of them', (tester) async {
    await start(tester);
    await tester.tap(find.text('Thinking of you'));
    await settle(tester);
    expect(server.calls, contains('POST /news/thinking'));
    expect(
        find.text('Ben knows you’re thinking of them.'), findsOneWidget);
  });

  testWidgets('leads to the invite code while nobody has joined',
      (tester) async {
    await start(tester, partner: null);
    expect(find.text('Thinking of you'), findsNothing);
    expect(find.text('Ben read John 1'), findsNothing);
    await tester.tap(find.text('Show the invite code'));
    await settle(tester);
    expect(find.text('the settings'), findsOneWidget);
  });

  testWidgets('earlier questions load in parts', (tester) async {
    await start(tester);
    await tester.tap(find.text('Earlier'));
    await settle(tester);
    expect(find.text('Porto'), findsOneWidget);
    await tester.tap(find.text('Show more'));
    await settle(tester);
    expect(find.text('What is home?'), findsOneWidget);
    expect(find.text('Where next?'), findsOneWidget);
    expect(find.text('Show more'), findsNothing);
    expect(server.requests.last.queryParameters, {'before': '2026-01-02'});
  });

  testWidgets('memories and moods', (tester) async {
    await start(tester);
    await tester.tap(find.text('On this day, 2 years ago'));
    await settle(tester);
    expect(find.text('We found the little beach'), findsOneWidget);
    expect(find.text('Ben, 2 years ago'), findsOneWidget);
    expect(find.text('You: mostly calm · Ben: mostly happy'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(find.bySemanticsLabel('${today.day}, You: Calm, Ben: Happy'),
        findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Previous month'));
    await settle(tester);
    expect(find.text(formatMonth(DateTime(now.year, now.month - 1))),
        findsOneWidget);
    semantics.dispose();
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.3),
    (const Size(360, 740), 1.0),
    (const Size(1280, 800), 1.0),
  ]) {
    testWidgets('fits ${size.width} wide, with named controls of 48',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await start(tester, size: size, textScale: scale);
      for (var i = 0; i < 6; i++) {
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
        await tester.drag(
            find.byType(CustomScrollView), const Offset(0, -400));
        await settle(tester);
      }
      semantics.dispose();
    });
  }
}
