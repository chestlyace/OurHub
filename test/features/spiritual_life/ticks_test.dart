import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/spiritual_life/presentation/prayer_tab.dart';
import 'package:ourhub/features/spiritual_life/presentation/reading_tab.dart';

import '../../support/fake_server.dart';

const _today = '2027-01-01';

void main() {
  late FakeServer server;
  late bool aDone, bDone;
  late List<Object> schedules;

  Map<String, dynamic> point() => {
        'id': 1,
        'couple_id': 1,
        'author_id': 7,
        'title': 'Family',
        'a_done': aDone,
        'b_done': bDone,
        'my_slot': 'b',
        'created_at': '2027-01-01T08:00:00Z',
      };
  Map<String, dynamic> occurrence() => {
        'occurrence_date': _today,
        'due_at': '2027-01-01T08:00:00Z',
        'effective_due_at': '2027-01-01T08:00:00Z',
        'status': 'pending',
        'a_done': aDone,
        'b_done': bDone,
        'my_slot': 'b',
        'rescheduled': false,
      };
  Map<String, dynamic> plan() => {
        'id': 1,
        'couple_id': 1,
        'created_by': 7,
        'title': 'John',
        'source_type': 'bible',
        'total_chapters': 1,
        'start_date': _today,
        'end_date': _today,
        'reminder_enabled': false,
        'done_chapters': aDone && bDone ? 1 : 0,
        'progress_pct': aDone && bDone ? 100 : 0,
      };
  Map<String, dynamic> chapter() => {
        'chapter_number': 1,
        'due_date': _today,
        'effective_due_date': _today,
        'status': 'pending',
        'a_done': aDone,
        'b_done': bDone,
        'my_slot': 'b',
        'rescheduled': false,
      };
  Map<String, dynamic> streakCalendar(RequestOptions r) => {
        'days': [],
        'current_streak': 0,
        'longest_streak': r.queryParameters['month'],
        'total_complete_days': 0,
        'partners': [],
      };

  setUp(() {
    aDone = bDone = false;
    schedules = [
      {
        'id': 1,
        'couple_id': 1,
        'created_by': 7,
        'title': 'Morning',
        'weekdays': [0, 4],
        'time': '08:00',
        'grace_minutes': 60,
        'reminder_enabled': false,
      }
    ];
    const occurrences = '/prayer/schedules/1/occurrences';
    const chapters = '/reading/plans/1/chapters/1';
    const streak = {'current_streak': 0, 'longest_streak': 0};
    server = FakeServer({
      'GET /prayer/points': (_) => {
            'points': [point()]
          },
      'PATCH /prayer/points/1': (RequestOptions r) {
        bDone = (r.data as Map)['done'] as bool;
        return point();
      },
      'POST /prayer/points': (_) => point(),
      'GET /prayer/schedules': (_) => {'schedules': schedules},
      'DELETE /prayer/schedules/1': (_) {
        schedules = [];
        return null;
      },
      'GET $occurrences': (_) => {
            'occurrences': [occurrence()]
          },
      'POST $occurrences/$_today/confirm': (_) {
        bDone = true;
        return occurrence();
      },
      'DELETE $occurrences/$_today/confirm': (_) {
        bDone = false;
        return occurrence();
      },
      'GET /prayer/streak': streak,
      'GET /prayer/streak/calendar': streakCalendar,
      'GET /reading/streak': streak,
      'GET /reading/streak/calendar': streakCalendar,
      'GET /reading/plans': (_) => {
            'plans': [plan()]
          },
      'GET /reading/plans/1': (_) => {
            ...plan(),
            'chapters': [chapter()]
          },
      'POST $chapters/confirm': (_) {
        bDone = true;
        return chapter();
      },
      'DELETE $chapters/confirm': (_) {
        bDone = false;
        return chapter();
      },
    });
  });

  Future<void> pump(WidgetTester tester, Widget tab) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(server.dio),
        reminderServiceProvider
            .overrideWithValue(LocalReminderService(supported: false)),
        coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
              couple: Couple(
                id: 1,
                inviteCode: 'ABC123',
                accentColor: '#adc6ff',
                createdAt: DateTime.utc(2026),
              ),
              user: const OurUser(id: 8, name: 'Bob', role: 'partner'),
              partner: const OurUser(id: 7, name: 'Alice', role: 'owner'),
            )),
      ],
      child: MaterialApp(home: Scaffold(body: tab)),
    ));
    await tester.pumpAndSettle();
  }

  /// Whether the tick next to each [label] is on, from top to bottom.
  List<bool> ticks(WidgetTester tester, String label) => [
        for (final text in find.text(label).evaluate())
          tester
                  .widget<Icon>(find
                      .descendant(
                        of: find
                            .ancestor(
                                of: find.byWidget(text.widget),
                                matching: find.byType(Row))
                            .first,
                        matching: find.byType(Icon),
                      )
                      .first)
                  .icon ==
              Icons.check_circle
      ];

  testWidgets("the partner in slot b sees their own tick next to 'You'",
      (tester) async {
    aDone = true;
    await pump(tester, const PrayerTab());
    expect(ticks(tester, 'You'), [false, false]);
    expect(ticks(tester, 'Alice'), [true, true]);
  });

  testWidgets('a prayer point tick can be set and undone', (tester) async {
    await pump(tester, const PrayerTab());
    await tester.tap(find.text('You').first);
    await tester.pumpAndSettle();
    expect(ticks(tester, 'You').first, isTrue);
    await tester.tap(find.text('You').first);
    await tester.pumpAndSettle();
    expect(ticks(tester, 'You').first, isFalse);
    await tester.pump(const Duration(seconds: 1)); // The streak reloads.
  });

  testWidgets("your partner's tick is not yours to change", (tester) async {
    await pump(tester, const PrayerTab());
    server.requests.clear();
    await tester.tap(find.text('Alice').first);
    await tester.tap(find.text('Alice').last);
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
  });

  testWidgets('a prayer time tick can be set and undone', (tester) async {
    await pump(tester, const PrayerTab());
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    expect(bDone, isTrue);
    expect(ticks(tester, 'You').last, isTrue);
    await tester.tap(find.text('You').last);
    await tester.pumpAndSettle();
    expect(bDone, isFalse);
    await tester.pump(const Duration(seconds: 1)); // The streak reloads.
  });

  testWidgets('a tick that fails to save says so', (tester) async {
    await pump(tester, const PrayerTab());
    server.failing.add('PATCH /prayer/points/1');
    await tester.tap(find.text('You').first);
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });

  testWidgets('a prayer point that fails to save stays open to retry',
      (tester) async {
    await pump(tester, const PrayerTab());
    server.failing.add('POST /prayer/points');
    await tester.tap(find.text('Add Intention'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Exams');
    await tester.pump();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.text('Exams'), findsOneWidget);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);

    server.failing.clear();
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsNothing);
  });

  testWidgets('a schedule without a name or days is not sent', (tester) async {
    await pump(tester, const PrayerTab());
    await tester.tap(find.text('New Schedule'));
    await tester.pumpAndSettle();
    server.requests.clear();
    await tester.tap(find.text('Create Schedule'));
    await tester.pumpAndSettle();
    expect(server.requests, isEmpty);
    expect(find.text('Create Schedule'), findsOneWidget);
  });

  testWidgets('a prayer schedule can be deleted', (tester) async {
    await pump(tester, const PrayerTab());
    await tester.tap(find.byTooltip('Delete schedule'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(server.calls, contains('DELETE /prayer/schedules/1'));
    expect(find.text('Morning'), findsNothing);
  });

  testWidgets('a chapter tick can be set and undone, and moves the progress',
      (tester) async {
    aDone = true;
    await pump(tester, const ReadingTab());
    await tester.tap(find.text('John'));
    await tester.pumpAndSettle();
    expect(find.text('0/1'), findsOneWidget);

    await tester.tap(find.byTooltip('Mark as read'));
    await tester.pumpAndSettle();
    expect(find.text('1/1'), findsOneWidget);

    await tester.tap(find.byTooltip('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('0/1'), findsOneWidget);
  });

  for (final (name, tab) in [
    ('prayer', const PrayerTab()),
    ('reading', const ReadingTab()),
  ]) {
    testWidgets('the $name streak calendar loads other months',
        (tester) async {
      await pump(tester, tab);
      await tester.tap(find.text('🔥').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      final months = [
        for (final r in server.requests)
          if (r.path == '/$name/streak/calendar') r.queryParameters['month']
      ];
      final now = DateTime.now();
      expect(months, [now.month, DateTime(now.year, now.month - 1).month]);
    });
  }
}
