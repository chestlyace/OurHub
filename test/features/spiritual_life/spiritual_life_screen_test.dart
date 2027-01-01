import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/features/spiritual_life/presentation/spiritual_life_screen.dart';
import 'package:ourhub/shared/dates.dart';

import 'spiritual_server.dart';

void main() {
  late SpiritualServer server;

  setUpAll(loadInter);
  setUp(() => server = SpiritualServer());

  void fill({String name = 'Evening prayer'}) {
    for (var i = 1; i <= 12; i++) {
      server.addPoint(i, '$name $i', daysPrayed: i, note: 'A note');
    }
    server.addPoint(13, '$name 13', daysPrayed: 4, answered: day(-2));
    for (var i = 1; i <= 3; i++) {
      server
        ..addSchedule(i, '$name $i',
            [for (var d = -7; d <= 21; d++) server.occurrence(d, mine: d < -4)])
        ..addPlan(i, '$name $i',
            days: [for (var d = 0; d < 30; d++) d - 10],
            firstChapter: 998,
            read: 7);
    }
  }

  ProviderContainer container(WidgetTester tester) =>
      ProviderScope.containerOf(
          tester.element(find.byType(SpiritualLifeScreen)));

  void ask(WidgetTester tester, String item) =>
      container(tester).read(itemToOpenProvider.notifier).state = item;

  String? left(WidgetTester tester) =>
      container(tester).read(itemToOpenProvider);

  const phone = Size(360, 740);

  testWidgets('a phone shows one part, and loads only that', (tester) async {
    await tester.show(server, size: phone);
    expect(find.text('Prayer points'), findsOneWidget);
    expect(find.text('Reading plans'), findsNothing);
    expect(server.calls, isNot(contains('GET /reading/plans')));
    await tester.tapOn(find.text('Reading'));
    expect(find.text('Reading plans'), findsOneWidget);
    expect(find.text('Prayer points'), findsNothing);
  });

  testWidgets('a wide window shows both', (tester) async {
    await tester.show(server, size: const Size(1200, 800));
    expect(tester.getTopLeft(find.text('Prayer points')).dy,
        tester.getTopLeft(find.text('Reading plans')).dy);
    expect(find.text('Reading'), findsNothing);
  });

  testWidgets('pulling down reloads what is shown', (tester) async {
    server.addSchedule(1, 'Evening', [server.occurrence(0)]);
    await tester.show(server, size: phone);
    server.requests.clear();
    await tester.fling(
        find.text('Prayer points'), const Offset(0, 400), 1000);
    await tester.settle();
    expect(
        server.calls.toSet(),
        {
          'GET /prayer/points',
          'GET /prayer/schedules',
          'GET /prayer/schedules/1/occurrences',
          'GET /prayer/streak',
        });
  });

  testWidgets('a list that did not load can be asked for again',
      (tester) async {
    server.failing.add('GET /prayer/points');
    server.addPoint(1, 'Family');
    await tester.show(server);
    expect(find.text('Couldn’t load your prayer points.'), findsOneWidget);
    server.failing.clear();
    await tester.tapOn(find.text('Try again'));
    expect(find.text('Family'), findsOneWidget);
  });

  group('after a notification', () {
    testWidgets('goes to a prayer time far down', (tester) async {
      fill();
      await tester.show(server, size: phone);
      ask(tester, 'prayer-3');
      await tester.settle();
      final place =
          tester.getRect(find.byTooltip('Options for Evening prayer 3').last);
      expect(place.top, inInclusiveRange(0, 740));
      expect(left(tester), isNull);
    });

    testWidgets('goes to the points and back to the other part',
        (tester) async {
      fill();
      await tester.show(server, size: phone);
      await tester.tapOn(find.text('Reading'));
      ask(tester, 'points');
      await tester.settle();
      expect(find.text('Prayer points'), findsOneWidget);
      expect(left(tester), isNull);
    });

    testWidgets('opens a reading plan that was asked for before the screen',
        (tester) async {
      fill();
      await tester.show(server, size: phone, overrides: [
        itemToOpenProvider.overrideWith((ref) => 'reading-2'),
      ]);
      expect(find.text('Show fewer chapters', skipOffstage: false),
          findsOneWidget);
      expect(tester.getRect(find.text('Evening prayer 2')).top,
          inInclusiveRange(0, 740));
      expect(left(tester), isNull);
    });

    testWidgets('finds what was made after the last time we asked',
        (tester) async {
      await tester.show(server, size: phone);
      server.addSchedule(5, 'New one', [server.occurrence(0)]);
      ask(tester, 'prayer-5');
      await tester.settle();
      expect(find.text('New one'), findsOneWidget);
      expect(left(tester), isNull);
    });

    testWidgets('forgets what is no longer there', (tester) async {
      fill();
      await tester.show(server, size: phone);
      for (final item in ['prayer-99', 'reading-99']) {
        ask(tester, item);
        await tester.settle();
        expect(left(tester), isNull);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('leaves what belongs to another screen', (tester) async {
      await tester.show(server, size: phone);
      ask(tester, 'event-5');
      await tester.settle();
      expect(left(tester), 'event-5');
    });
  });

  testWidgets('everything is named and big enough to tap', (tester) async {
    final semantics = tester.ensureSemantics();
    fill();
    await tester.show(server, size: phone);
    Future<void> check() async {
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }

    await check();
    expect(find.bySemanticsLabel('Add prayer point'), findsOneWidget);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -4000));
    await tester.settle();
    await check();
    await tester.tapOn(find.text('Show all days').last);
    await check();
    await tester.tapOn(find.byTooltip('Options for Evening prayer 3'));
    await check();
    await tester.tapOn(find.text('Edit'));
    await check();
    expect(
        tester.getSemantics(find.bySemanticsLabel('Friday')),
        matchesSemantics(
          label: 'Friday',
          isButton: true,
          hasEnabledState: true,
          isEnabled: true,
          hasSelectedState: true,
          isSelected: true,
          hasTapAction: true,
        ));
    await tester.tapAt(const Offset(180, 10));
    await tester.settle();

    await tester.tapOn(find.text('Reading'));
    await check();
    await tester.tapOn(find.text('Show all chapters').first);
    await check();
    semantics.dispose();
  });

  for (final width in [320.0, 360.0, 900.0]) {
    testWidgets('long names and large text fit in $width', (tester) async {
      final semantics = tester.ensureSemantics();
      fill(name: 'For a long and very patient marriage and Aufmerksamkeit');
      await tester.show(server, size: Size(width, 9000), textScale: 1.3);
      await tester.tapOn(find.text('Show all days').first);
      await tester.tapOn(find.text('1 answered prayer'));
      if (width < 840) await tester.tapOn(find.text('Reading'));
      await tester.tapOn(find.text('Show all chapters').first);
      await tester.tapOn(find.text('Go to the first').first);
      await tester.drag(
          find.byType(CustomScrollView), const Offset(0, 9000));
      await tester.settle();
      await tester.tapOn(find.bySemanticsLabel('Streak: 3 days').last);
      await tester.tapOn(find.byTooltip('Previous month'));
      expect(tester.takeException(), isNull);
      semantics.dispose();
    });
  }

  for (final (i, name) in ['prayer', 'reading'].indexed) {
    testWidgets('the $name streak shows who took part, and other months',
        (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.show(server, size: phone);
      if (i == 1) await tester.tapOn(find.text('Reading'));
      await tester.tapOn(find.bySemanticsLabel('Streak: 3 days'));
      expect(find.text(formatMonth(today)), findsOneWidget);
      await tester.tapOn(find.bySemanticsLabel(
          '${weekdayNames[today.weekday - 1]} ${formatDate(today)}, today, Ann, Ben'));
      expect(find.text('Ben took part'), findsOneWidget);
      Navigator.pop(tester.element(find.text('Ben took part')));
      await tester.settle();
      await tester.tapOn(find.byTooltip('Previous month'));
      final before = DateTime(today.year, today.month - 1);
      expect(find.text(formatMonth(before)), findsOneWidget);
      expect(
          [
            for (final r in server.requests)
              if (r.path == '/$name/streak/calendar')
                r.queryParameters['month']
          ],
          [today.month, before.month]);
      semantics.dispose();
    });
  }
}
