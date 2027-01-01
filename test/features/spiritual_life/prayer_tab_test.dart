import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/presentation/occurrence_row.dart';
import 'package:ourhub/shared/dates.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';

import 'spiritual_server.dart';

void main() {
  late SpiritualServer server;

  setUp(() => server = SpiritualServer());

  group('prayer points', () {
    testWidgets('tick for today and count the days', (tester) async {
      final point = server.addPoint(1, 'Family', daysPrayed: 11);
      await tester.show(server);
      expect(find.text('Prayed on 11 days'), findsOneWidget);
      await tester.tapOn(youAt('Family, today'));
      expect(tester.ticks('Family, today').mineDone, isTrue);
      expect(find.text('Prayed on 12 days'), findsOneWidget);
      expect(point['a_done'], isTrue);
      await tester.tapOn(youAt('Family, today'));
      expect(tester.ticks('Family, today').mineDone, isFalse);
      expect(point['a_done'], isFalse);
    });

    testWidgets('a tick shows at once and goes back when it fails',
        (tester) async {
      server.addPoint(1, 'Family');
      await tester.show(server);
      server.failing.add('PATCH /prayer/points/1');
      await tester.tap(youAt('Family, today'));
      await tester.pump();
      expect(tester.ticks('Family, today').mineDone, isTrue);
      await tester.settle();
      expect(tester.ticks('Family, today').mineDone, isFalse);
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    });

    testWidgets("your partner's tick is not yours to change", (tester) async {
      server.addPoint(1, 'Family');
      await tester.show(server);
      server.requests.clear();
      await tester.tapOn(find.descendant(
          of: ticksOf('Family, today'), matching: find.text('Ben')));
      expect(server.requests, isEmpty);
    });

    testWidgets('an answered one moves away, and can be put back',
        (tester) async {
      server
        ..addPoint(1, 'Family', daysPrayed: 12)
        ..addPoint(2, 'Exams', answered: day(-3));
      await tester.show(server);
      expect(find.text('1 answered prayer'), findsOneWidget);
      expect(find.text('Exams'), findsNothing);

      await tester.tapOn(find.text('Answered'));
      expect(find.text('2 answered prayers'), findsOneWidget);
      expect(ticksOf('Family, today'), findsNothing);
      expect(find.textContaining('is answered'), findsOneWidget);

      await tester.tapOn(find.text('2 answered prayers'));
      expect(find.text('Answered ${formatShortDate(today)}'), findsOneWidget);
      expect(find.text('Answered ${formatShortDate(day(-3))}'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Family')).dy,
          lessThan(tester.getTopLeft(find.text('Exams')).dy));

      await tester.tapOn(find.text('Put back').first);
      expect(ticksOf('Family, today'), findsOneWidget);
      expect(find.text('1 answered prayer'), findsOneWidget);
    });

    testWidgets('one that fails to save stays open to retry', (tester) async {
      await tester.show(server);
      server.failing.add('POST /prayer/points');
      await tester.tapOn(find.text('Add a prayer point'));
      await tester.enterText(find.byType(TextField).first, 'Exams');
      await tester.pump();
      await tester.tapOn(find.widgetWithText(MainButton, 'Add'));
      expect(find.text('Exams'), findsOneWidget);
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);

      server.failing.clear();
      await tester.tapOn(find.widgetWithText(MainButton, 'Add'));
      expect(find.byType(TextField), findsNothing);
      expect(ticksOf('Exams, today'), findsOneWidget);
    });

    testWidgets('can be deleted', (tester) async {
      server.addPoint(1, 'Family');
      await tester.show(server);
      await tester.tapOn(find.byTooltip('Options for Family'));
      await tester.tapOn(find.text('Delete'));
      await tester.tapOn(find.text('Delete'));
      expect(server.points, isEmpty);
      expect(find.text('Family'), findsNothing);
    });
  });

  group('prayer times', () {
    testWidgets("today's prayer is large and can be ticked", (tester) async {
      final now = server.occurrence(0, partner: true);
      server.addSchedule(1, 'Evening', [server.occurrence(-7), now]);
      await tester.show(server);
      expect(find.text('Today 21:00'), findsOneWidget);
      expect(find.byType(OccurrenceRow), findsNothing);
      await tester.tapOn(youAt('Evening'));
      expect(now['a_done'], isTrue);
      expect(find.text('Together'), findsOneWidget);
      await tester.tapOn(youAt('Evening'));
      expect(now['a_done'], isFalse);
    });

    testWidgets('without one today, the next is shown', (tester) async {
      server.addSchedule(1, 'Evening',
          [server.occurrence(-2), server.occurrence(1), server.occurrence(3)]);
      await tester.show(server);
      expect(find.text('Next: Tomorrow 21:00'), findsOneWidget);
      expect(ticksOf('Evening'), findsNothing);
    });

    testWidgets('all days are readable, and a missed one can be moved',
        (tester) async {
      server.addSchedule(1, 'Evening', [
        server.occurrence(-3, mine: true, partner: true),
        server.occurrence(-2, partner: true),
        server.occurrence(-1),
        server.occurrence(4),
      ]);
      await tester.show(server);
      await tester.tapOn(find.text('Show all days'));
      for (final text in [
        'Both prayed',
        'Only Ben prayed',
        'Missed',
        'Coming up',
        formatShortDate(day(-3)),
      ]) {
        expect(find.text(text), findsOneWidget);
      }

      await tester.tapOn(find.text('Move'));
      await tester.tapOn(inCalendar(today));
      await tester.tapOn(find.text('OK'));
      expect(find.text('Moved to ${formatShortDate(today)}'), findsOneWidget);
      expect(find.text('Today 21:00'), findsOneWidget);
      expect(find.text('Moved from ${formatShortDate(day(-1))}'),
          findsOneWidget);

      await tester.tapOn(find.text('Show fewer days'));
      expect(find.byType(OccurrenceRow), findsNothing);
    });

    testWidgets('a past day can still be ticked', (tester) async {
      final yesterday = server.occurrence(-1);
      server.addSchedule(1, 'Evening', [yesterday, server.occurrence(4)]);
      await tester.show(server);
      await tester.tapOn(find.text('Show all days'));
      final semantics = tester.ensureSemantics();
      await tester.tapOn(
          find.bySemanticsLabel('You, ${formatShortDate(day(-1))}'));
      semantics.dispose();
      expect(yesterday['a_done'], isTrue);
      expect(find.text('Only you prayed'), findsOneWidget);
    });

    testWidgets('name, days and time can be edited', (tester) async {
      tester.platformDispatcher.localeTestValue = const Locale('en', 'GB');
      server.addSchedule(1, 'Evening', [server.occurrence(1)]);
      await tester.show(server);
      await tester.tapOn(find.byTooltip('Options for Evening'));
      await tester.tapOn(find.text('Edit'));
      expect(find.text('21:00'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Night');
      await tester.tapOn(find.text('Mon'));
      await tester.tapOn(find.text('Sun'));
      server.requests.clear();
      await tester.tapOn(find.text('Save'));
      final RequestOptions sent = server.requests.first;
      expect(sent.method, 'PATCH');
      expect(sent.data, {
        'title': 'Night',
        'weekdays': [4, 6],
        'time': '21:00',
      });
      expect(find.text('Night'), findsOneWidget);
      // The days may be others now.
      expect(server.calls, contains('GET /prayer/schedules/1/occurrences'));
      expect(find.text('Next: Tomorrow 21:00'), findsOneWidget);
    });

    testWidgets('without a name or days it can not be saved', (tester) async {
      await tester.show(server);
      await tester.tapOn(find.text('Add a prayer time'));
      MainButton create() => tester.widget(find.byType(MainButton));
      expect(create().onTap, isNull);
      await tester.enterText(find.byType(TextField), 'Morning');
      await tester.pump();
      expect(create().onTap, isNull);
      await tester.tapOn(find.text('Fri'));
      expect(create().onTap, isNotNull);
    });

    testWidgets('can be deleted', (tester) async {
      server.addSchedule(1, 'Evening', [server.occurrence(0)]);
      await tester.show(server);
      await tester.tapOn(find.byTooltip('Options for Evening'));
      await tester.tapOn(find.text('Delete'));
      await tester.tapOn(find.text('Delete'));
      expect(server.schedules, isEmpty);
      expect(find.text('Evening'), findsNothing);
    });

    testWidgets('the reminder says what it is for and switches at once',
        (tester) async {
      server.addSchedule(1, 'Evening', [server.occurrence(0)]);
      await tester.show(server);
      expect(find.text('Remind us'), findsOneWidget);
      NeuToggle toggle() => tester.widget(find.byType(NeuToggle));
      expect(toggle().label, 'Reminder for Evening');
      server.failing.add('POST /prayer/schedules/1/reminder');
      await tester.tap(find.byType(NeuToggle));
      await tester.pump();
      expect(toggle().value, isFalse);
      await tester.settle();
      expect(toggle().value, isTrue);
    });

    testWidgets('there is no switch where reminders do not work',
        (tester) async {
      server.addSchedule(1, 'Evening', [server.occurrence(0)]);
      await tester.show(server, reminders: false);
      expect(find.text('Evening'), findsOneWidget);
      expect(find.byType(NeuToggle), findsNothing);
      expect(find.text('Remind us'), findsNothing);
    });

    testWidgets('can be asked for again when they did not load',
        (tester) async {
      server.addSchedule(1, 'Evening', [server.occurrence(0)]);
      server.failing.add('GET /prayer/schedules/1/occurrences');
      await tester.show(server);
      server.failing.clear();
      await tester.tapOn(
          find.text('Couldn’t load these prayer times. Try again'));
      expect(find.text('Today 21:00'), findsOneWidget);
    });
  });
}
