import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/goals/domain/goal.dart';
import 'package:ourhub/features/goals/presentation/goal_details_screen.dart';
import 'package:ourhub/features/goals/presentation/goal_form_screen.dart';

import '../../support/fake_server.dart';

void main() {
  final goal = {
    'id': 1,
    'couple_id': 1,
    'owner_id': 7,
    'owner_type': 'mine',
    'title': 'Run',
    'description': null,
    'period': 'monthly',
    'deadline': null,
    'reminder_cadence': null,
    'reminder_hour': null,
    'reminder_minute': null,
    'progress_pct': 0,
    'done_count': 0,
    'total_count': 1,
    'created_at': '2027-01-01T08:00:00Z',
    'tasks': [
      {'id': 3, 'goal_id': 1, 'title': 'Shoes', 'done': false, 'sort_order': 0}
    ],
  };
  late FakeServer server;
  setUp(() => server = FakeServer({'GET /goals/1': goal}));

  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(server.dio),
        reminderServiceProvider
            .overrideWithValue(LocalReminderService(supported: false)),
      ],
      child: MaterialApp(home: screen),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('edits that fail to save keep the form open', (tester) async {
    server.failing.add('PATCH /goals/1');
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('Home')),
      GoRoute(
          path: '/edit',
          builder: (_, _) => GoalFormScreen(goal: Goal.fromJson(goal))),
    ]);
    addTearDown(router.dispose);
    await tester.pumpWidget(ProviderScope(
      overrides: [apiClientProvider.overrideWithValue(server.dio)],
      child: MaterialApp.router(routerConfig: router),
    ));
    router.push('/edit');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.enterText(find.byType(TextField).first, 'Run 10 km');
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(find.text('Could not save. Try again.'), findsOneWidget);
    expect(find.text('Run 10 km'), findsOneWidget);
  });

  testWidgets('a milestone that fails to save keeps its text', (tester) async {
    server.failing.add('POST /goals/1/tasks');
    await pump(tester, const GoalDetailsScreen(goalId: 1));
    await tester.enterText(find.byType(TextField), 'Socks');
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
    expect(find.text('Socks'), findsOneWidget);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });

  testWidgets('a milestone tick that fails to save is explained',
      (tester) async {
    server.failing.add('PATCH /goals/1/tasks/3');
    await pump(tester, const GoalDetailsScreen(goalId: 1));
    await tester.tap(find.text('Shoes'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });
}
