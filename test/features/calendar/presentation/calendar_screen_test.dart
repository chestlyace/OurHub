import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/features/calendar/presentation/calendar_screen.dart';
import 'package:ourhub/features/calendar/presentation/day_pages.dart';
import 'package:ourhub/features/calendar/presentation/event_card.dart';
import 'package:ourhub/features/calendar/presentation/event_form_sheet.dart';
import 'package:ourhub/shared/dates.dart';

import '../calendar_app.dart';

void main() {
  final now = DateTime.now();
  final today = dayOf(now);
  DateTime after(int days, [int hour = 0]) =>
      DateTime(now.year, now.month, now.day + days, hour);
  String monthAfter(int months) =>
      formatMonth(DateTime(now.year, now.month + months));

  late CalendarServer server;

  setUp(() {
    server = CalendarServer([
      eventJson(1, 'Dinner', after(0, 20), end: after(0, 22)),
      eventJson(2, 'Getaway', after(2), allDay: true, by: 2),
    ]);
  });

  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Size size = const Size(360, 740),
    Locale locale = const Locale('en', 'NG'),
    double textScale = 1,
    bool still = false,
    bool settle = true,
    List<Override> overrides = const [],
  }) =>
      pumpCalendar(tester, server, const CalendarScreen(),
          size: size,
          locale: locale,
          textScale: textScale,
          still: still,
          settle: settle,
          overrides: overrides);

  Finder button(String label) => find.bySemanticsLabel(label);
  Finder dayCell(DateTime day) => find.descendant(
      of: find.byType(PageView),
      matching: find.bySemanticsLabel(RegExp('${formatFullDay(day)}(,|\$)')));

  Future<void> tapDay(WidgetTester tester, DateTime day) async {
    await tester.tap(dayCell(day));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  testWidgets('the days are there before the events', (tester) async {
    await pump(tester, settle: false);
    expect(dayCell(today), findsOneWidget);
    expect(find.text('Dinner'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Dinner'), findsOneWidget);
  });

  testWidgets('a failed load keeps the days and can be tried again',
      (tester) async {
    server.failing.add('GET /calendar');
    await pump(tester);
    expect(dayCell(today), findsOneWidget);
    expect(find.text("Couldn't load your events."), findsOneWidget);
    server.failing.clear();
    await tap(tester, find.text('Try again'));
    expect(find.text('Dinner'), findsOneWidget);
  });

  testWidgets('the arrows move by a month, and Today leads back',
      (tester) async {
    await pump(tester);
    expect(find.text('Today'), findsNothing);
    await tap(tester, button('Next month'));
    expect(dayCell(DateTime(now.year, now.month + 1, 15)), findsOneWidget);
    await tap(tester, button('Next month'));
    expect(find.text(monthAfter(2)), findsOneWidget);
    await tap(tester, button('Previous month'));
    expect(find.text(monthAfter(1)), findsOneWidget);
    await tap(tester, find.text('Today'));
    expect(find.text(monthAfter(0)), findsOneWidget);
    expect(dayCell(today), findsOneWidget);
    expect(find.text('Today'), findsNothing);
  });

  testWidgets('quick taps on an arrow all count', (tester) async {
    await pump(tester);
    for (var i = 0; i < 3; i++) {
      await tester.tap(button('Next month'));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pumpAndSettle();
    expect(find.text(monthAfter(3)), findsOneWidget);
    expect(dayCell(DateTime(now.year, now.month + 3, 15)), findsOneWidget);
  });

  testWidgets('in week view the arrows move by a week', (tester) async {
    await pump(tester);
    await tap(tester, find.text('Week'));
    expect(dayCell(today), findsOneWidget);
    await tap(tester, button('Next week'));
    final page = CalendarView.week.pageOf(after(7));
    expect(find.text(CalendarView.week.title(page)), findsOneWidget);
    expect(dayCell(after(7)), findsOneWidget);
    expect(dayCell(today), findsNothing);
    await tap(tester, button('Previous week'));
    expect(dayCell(today), findsOneWidget);
  });

  testWidgets('a week is named by its first and last day', (tester) async {
    await pump(tester);
    String title(DateTime day) =>
        CalendarView.week.title(CalendarView.week.pageOf(day));
    final year = now.year == 2026 ? '' : ' 2026';
    expect(title(DateTime(2026, 6, 30)), '29 Jun – 5 Jul$year');
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    expect(title(DateTime(2026, 6, 30)),
        'Jun 28 – Jul 4${now.year == 2026 ? '' : ', 2026'}');
  });

  testWidgets('tapping the chosen day again shows everything',
      (tester) async {
    await pump(tester);
    // The getaway may be next month.
    if (after(2).month != now.month) await tap(tester, button('Next month'));
    await tapDay(tester, after(2));
    expect(find.text(formatFullDay(after(2))), findsOneWidget);
    expect(find.text('Dinner'), findsNothing);
    expect(find.text('Getaway'), findsOneWidget);
    await tapDay(tester, after(2));
    expect(find.text('Upcoming'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
  });

  testWidgets('the days follow the finger and settle quickly',
      (tester) async {
    await pump(tester);
    final pages = find.byType(PageView);
    double at() => tester.widget<PageView>(pages).controller!.page!;
    final start = at();
    final finger = await tester.startGesture(tester.getCenter(pages));
    await finger.moveBy(const Offset(-30, 0));
    await finger.moveBy(const Offset(-170, 0));
    await tester.pump();
    expect(at(), greaterThan(start + 0.4));
    await tester.pump(const Duration(milliseconds: 200));
    await finger.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(at(), closeTo(start + 1, 0.002));
    await tester.pumpAndSettle();
    expect(find.text(monthAfter(1)), findsOneWidget);
  });

  testWidgets('with less motion the arrows jump', (tester) async {
    await pump(tester, still: true);
    await tester.tap(button('Next month'));
    await tester.pump();
    await tester.pump();
    final page =
        tester.widget<PageView>(find.byType(PageView)).controller!.page!;
    expect(page, page.roundToDouble());
    expect(dayCell(DateTime(now.year, now.month + 1, 15)), findsOneWidget);
  });

  testWidgets('a month takes the rows that it needs', (tester) async {
    await pump(tester);
    int rows(int year, int month) => CalendarView.month
        .rows(CalendarView.month.pageOf(DateTime(year, month)));
    expect([rows(2027, 2), rows(2027, 1), rows(2027, 5)], [4, 5, 6]);
  });

  testWidgets('the week starts as it does in the country', (tester) async {
    for (final (country, first) in [('NG', 'Mon'), ('US', 'Sun')]) {
      await pump(tester, locale: Locale('en', country));
      final left = {
        for (final name in ['Mon', 'Sun'])
          name: tester.getTopLeft(find.text(name)).dx
      };
      expect(left[first], left.values.reduce((a, b) => a < b ? a : b));
    }
  });

  testWidgets('rows say the weekday, the month and the time',
      (tester) async {
    await pump(tester);
    expect(find.text('${formatShortDate(today)} · 20:00 – 22:00'),
        findsOneWidget);
    expect(find.text('${formatShortDate(after(2))} · All day'),
        findsOneWidget);
  });

  testWidgets('the color tells who added an event', (tester) async {
    await pump(tester);
    Color dot(String title) => tester
        .widget<CreatorDot>(find.descendant(
            of: find.ancestor(
                of: find.text(title), matching: find.byType(EventCard)),
            matching: find.byType(CreatorDot)))
        .color;
    expect(dot('Dinner'), const Color(0xFF4b8eff));
    expect(dot('Getaway'), const Color(0xFFef6719));
    expect(
        tester
            .widgetList<CreatorDot>(find.descendant(
                of: find.byType(PageView), matching: find.byType(CreatorDot)))
            .first
            .color,
        const Color(0xFF4b8eff));
  });

  testWidgets('the next major event counts down', (tester) async {
    server.events.addAll([
      eventJson(3, 'Wedding', after(12),
          allDay: true, major: true, repeat: 'yearly'),
      eventJson(4, 'Birthday', after(40), allDay: true, major: true),
      eventJson(5, 'Far away', after(500), allDay: true, major: true),
    ]);
    await pump(tester, size: const Size(360, 1400));
    expect(
        find.descendant(
            of: find.byType(ComingUpCard), matching: find.text('Wedding')),
        findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Repeats every year')),
        findsOneWidget);
    expect(find.text('Wedding'), findsOneWidget);
    expect(find.text('in 12 days'), findsOneWidget);
    expect(find.text('in 40 days'), findsOneWidget);
    await tapDay(tester, today);
    expect(find.byType(ComingUpCard), findsNothing);
  });

  testWidgets('a major event over a year away is only in the list',
      (tester) async {
    server.events.add(
        eventJson(5, 'Far away', after(500), allDay: true, major: true));
    await pump(tester, size: const Size(360, 1400));
    expect(find.byType(ComingUpCard), findsNothing);
    expect(find.text('Far away'), findsOneWidget);
  });

  testWidgets('an event that repeats is on each of its days',
      (tester) async {
    server.events.add(
        eventJson(6, 'Gym', after(-7, 7), repeat: 'weekly'));
    await pump(tester, size: const Size(360, 1400));
    expect(find.text('${formatShortDate(today)} · 07:00'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Repeats every week')),
        findsOneWidget);
    await tap(tester, find.text('Week'));
    await tap(tester, button('Next week'));
    await tapDay(tester, after(7));
    expect(find.text('Gym'), findsOneWidget);
  });

  testWidgets('days say what is on them', (tester) async {
    server.events.add(eventJson(3, 'Birthday', after(0), major: true));
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(button('Today, ${formatFullDay(today)}, 2 events, 1 major'),
        findsOneWidget);
    tester.platformDispatcher.localeTestValue = const Locale('en', 'NG');
    expect(formatFullDay(DateTime(2027, 1, 8)), 'Friday 8 January');
    tester.platformDispatcher.localeTestValue = const Locale('en', 'US');
    expect(formatFullDay(DateTime(2027, 1, 8)), 'Friday, January 8');
    semantics.dispose();
  });

  testWidgets('an empty calendar offers to add something', (tester) async {
    server.events.clear();
    await pump(tester);
    expect(find.text('Nothing planned yet.'), findsOneWidget);
    await tap(tester, find.text('Add an event'));
    expect(find.byType(EventFormSheet), findsOneWidget);
  });

  testWidgets('a new event is on the chosen day', (tester) async {
    server.events.clear();
    await pump(tester);
    final day = DateTime(now.year, now.month, now.day == 15 ? 16 : 15);
    await tapDay(tester, day);
    await tap(tester, button('New event'));
    await tester.enterText(find.byType(TextField).first, 'Lunch');
    await tester.pump();
    await tap(tester, find.text('Add event'));
    expect(DateTime.parse(server.events.single['start_at'] as String),
        DateTime(day.year, day.month, day.day, 9).toUtc());
    expect(find.text('Lunch'), findsOneWidget);
  });

  group('a tapped notification', () {
    Future<void> tapped(
        WidgetTester tester, ProviderContainer container, String item) async {
      container.read(itemToOpenProvider.notifier).state = item;
      await tester.pumpAndSettle();
      // The server's answer.
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pumpAndSettle();
    }

    List<Override> opening(String item) =>
        [itemToOpenProvider.overrideWith((ref) => item)];

    testWidgets('opens its event, in its month', (tester) async {
      server.events.add(eventJson(7, 'Concert', after(70, 19)));
      final container = await pump(tester, overrides: opening('event-7'));
      expect(find.text('Edit event'), findsOneWidget);
      expect(container.read(itemToOpenProvider), isNull);
      await tap(tester, button('Close'));
      expect(find.text(formatMonth(after(70))), findsOneWidget);
      expect(find.text(formatFullDay(after(70))), findsOneWidget);
    });

    testWidgets('opens one that was not loaded yet', (tester) async {
      final container = await pump(tester);
      server.events.add(eventJson(8, 'New one', after(1, 9), by: 2));
      await tapped(tester, container, 'event-8');
      expect(find.text('Edit event'), findsOneWidget);
      expect(find.widgetWithText(TextField, 'New one'), findsOneWidget);
    });

    testWidgets('leads to the next time of one that repeats',
        (tester) async {
      server.events.addAll([
        eventJson(9, 'Gym', after(-10, 7), repeat: 'weekly'),
        eventJson(10, 'Course', after(-20, 7),
            repeat: 'weekly', until: isoDay(after(-2))),
      ]);
      final container = await pump(tester, overrides: opening('event-9'));
      await tap(tester, button('Close'));
      expect(find.text(formatFullDay(after(4))), findsOneWidget);
      await tapped(tester, container, 'event-10');
      await tap(tester, button('Close'));
      expect(find.text(formatFullDay(after(-6))), findsOneWidget);
    });

    testWidgets('is forgotten when the event is gone', (tester) async {
      final container = await pump(tester, overrides: opening('event-99'));
      expect(container.read(itemToOpenProvider), isNull);
      expect(find.byType(EventFormSheet), findsNothing);
    });

    testWidgets('waits while another screen is on top', (tester) async {
      final container = await pump(tester);
      final navigator = Navigator.of(tester.element(find.byType(PageView)));
      navigator.push(MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('PIN'))));
      await tester.pumpAndSettle();
      await tapped(tester, container, 'event-1');
      expect(find.byType(EventFormSheet), findsNothing);
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.byType(EventFormSheet), findsOneWidget);
    });

    testWidgets('of another screen is left alone', (tester) async {
      final container = await pump(tester, overrides: opening('prayer-1'));
      expect(container.read(itemToOpenProvider), 'prayer-1');
    });
  });

  testWidgets('everything is named and big enough', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    await tap(tester, button('Next month'));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    // Seven days don't fit at 48 on this phone.
    await expectLater(
        tester,
        meetsGuideline(const MinimumTapTargetGuideline(
            size: Size(44, 48), link: 'https://m3.material.io')));
    for (final label in ['Previous month', 'Next month', 'New event']) {
      expect(tester.getSemantics(button(label)).rect.width,
          greaterThanOrEqualTo(48));
    }
    semantics.dispose();
  });

  for (final (size, scale) in [
    (const Size(320, 640), 1.0),
    (const Size(360, 740), 1.3),
    (const Size(320, 640), 1.3),
  ]) {
    testWidgets('fits on ${size.width.round()} px with text at $scale',
        (tester) async {
      server.events.add(eventJson(3, 'A wedding with a long name', after(12),
          major: true, repeat: 'yearly', location: 'A place far from here'));
      await pump(tester, size: size, textScale: scale);
      expect(tester.takeException(), isNull);
      await tap(tester, button('Next month'));
      await tap(tester, find.text('Week'));
      expect(tester.takeException(), isNull);
      await tester.drag(
          find.byType(CustomScrollView), const Offset(0, -600));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on a wide window the list is beside the days',
      (tester) async {
    await pump(tester, size: const Size(1200, 800));
    expect(tester.getTopLeft(find.text('Upcoming')).dx,
        greaterThan(tester.getBottomRight(find.byType(PageView)).dx));
    // The page that was open stays when the window gets narrower.
    await tap(tester, button('Next month'));
    tester.view.physicalSize = const Size(400, 800);
    await tester.pumpAndSettle();
    expect(find.text(monthAfter(1)), findsOneWidget);
    expect(dayCell(DateTime(now.year, now.month + 1, 15)), findsOneWidget);
    expect(tester.getTopLeft(find.text('Upcoming')).dy,
        greaterThan(tester.getBottomLeft(find.byType(PageView)).dy));
  });
}
