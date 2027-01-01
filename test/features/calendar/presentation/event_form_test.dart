import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/services/google_calendar_service.dart';
import 'package:ourhub/features/calendar/presentation/calendar_screen.dart';
import 'package:ourhub/features/calendar/presentation/event_card.dart';
import 'package:ourhub/features/calendar/presentation/event_form_sheet.dart';
import 'package:ourhub/shared/dates.dart';

import '../calendar_app.dart';

void main() {
  final now = DateTime.now();
  // Two months from now, so that it is always coming.
  final day = DateTime(now.year, now.month + 2, 20);
  DateTime at(int date, int hour) => DateTime(day.year, day.month, date, hour);

  late CalendarServer server;
  late FakeGoogle google;

  void use({DateTime? end, String? repeat, String? until}) {
    server = CalendarServer([
      eventJson(1, 'Dinner', at(20, 19),
          end: end, repeat: repeat, until: until),
    ]);
  }

  setUp(() {
    use(end: at(20, 21));
    google = FakeGoogle();
  });

  Future<void> pump(WidgetTester tester,
      {Size size = const Size(800, 2000), double textScale = 1}) async {
    await pumpCalendar(tester, server, const CalendarScreen(),
        size: size,
        textScale: textScale,
        overrides: [googleCalendarServiceProvider.overrideWithValue(google)]);
  }

  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target);
    await tester.tap(target);
    await tester.pumpAndSettle();
  }

  Future<void> edit(WidgetTester tester, {Size? size}) async {
    await pump(tester, size: size ?? const Size(800, 2000));
    await tap(tester, find.text('Dinner'));
  }

  Future<void> save(WidgetTester tester) => tap(tester, find.text('Save'));

  Future<void> pickDay(WidgetTester tester, String row, int date) async {
    await tap(tester, find.text(row));
    await tester.tap(find.descendant(
        of: find.byType(DatePickerDialog), matching: find.text('$date')));
    await tap(tester, find.text('OK'));
  }

  Future<void> pickTime(
      WidgetTester tester, String row, int hour, int minute) async {
    await tap(tester, find.text(row));
    await tap(tester, find.byIcon(Icons.keyboard_outlined));
    final fields = find.descendant(
        of: find.byType(TimePickerDialog), matching: find.byType(TextField));
    await tester.enterText(fields.first, '$hour');
    await tester.enterText(fields.last, '$minute');
    await tap(tester, find.text('OK'));
  }

  DateTime sent(String key) =>
      DateTime.parse(server.lastSent[key] as String).toLocal();

  for (final date in [25, 12]) {
    testWidgets('moving an event to the ${date}th keeps its length',
        (tester) async {
      await edit(tester);
      await pickDay(tester, formatShortDate(day), date);
      await save(tester);
      expect(sent('start_at'), at(date, 19));
      expect(sent('end_at'), at(date, 21));
    });
  }

  testWidgets('an event without an end keeps none', (tester) async {
    use();
    await edit(tester);
    await save(tester);
    expect(server.calls.last, 'PATCH /calendar/1');
    expect(server.lastSent['end_at'], isNull);
  });

  testWidgets('an end time before the start means the next day',
      (tester) async {
    await edit(tester);
    await pickTime(tester, '21:00', 9, 0);
    expect(find.text('09:00, next day'), findsOneWidget);
    await save(tester);
    expect(sent('end_at'), at(21, 9));
  });

  testWidgets('an end can be added to an event without one', (tester) async {
    use();
    await edit(tester);
    await pickTime(tester, 'Add a time', 20, 30);
    await save(tester);
    expect(sent('end_at'), at(20, 20).add(const Duration(minutes: 30)));
  });

  testWidgets('a failed save keeps the form and what was typed',
      (tester) async {
    await edit(tester);
    await tester.enterText(find.byType(TextField).first, 'Late dinner');
    await tester.pump();
    server.failing.add('PATCH /calendar/1');
    await save(tester);
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    expect(find.text('Late dinner'), findsOneWidget);

    server.failing.clear();
    await save(tester);
    expect(find.byType(EventFormSheet), findsNothing);
    expect(find.text('Late dinner'), findsOneWidget);
  });

  testWidgets('an event needs a name', (tester) async {
    await edit(tester);
    await tester.enterText(find.byType(TextField).first, '  ');
    await tester.pump();
    final before = server.calls.length;
    await save(tester);
    expect(find.byType(EventFormSheet), findsOneWidget);
    expect(server.calls, hasLength(before));
  });

  testWidgets('a repeat is saved with its last day, and shown',
      (tester) async {
    await edit(tester);
    expect(find.text('Until'), findsNothing);
    await tap(tester, find.text('Every week'));
    await pickDay(tester, 'No end', 27);
    await save(tester);
    expect(server.lastSent['repeat'], 'weekly');
    expect(server.lastSent['repeat_until'], isoDay(at(27, 0)));
    expect(find.bySemanticsLabel(RegExp('Repeats every week')),
        findsOneWidget);
  });

  testWidgets('a repeat can be turned off', (tester) async {
    use(repeat: 'weekly', until: isoDay(at(27, 0)));
    await edit(tester);
    expect(find.text('Changes apply every time it repeats.'), findsOneWidget);
    await tap(tester, find.byTooltip('Remove the end'));
    expect(find.text('No end'), findsOneWidget);
    await tap(tester, find.text('Never'));
    await save(tester);
    expect(server.lastSent['repeat'], isNull);
    expect(server.lastSent['repeat_until'], isNull);
  });

  testWidgets('it can not stop repeating before it starts', (tester) async {
    use(repeat: 'weekly', until: isoDay(at(22, 0)));
    await edit(tester);
    await pickDay(tester, formatShortDate(day), 25);
    expect(find.text("It can't end before its first day."), findsOneWidget);
    final before = server.calls.length;
    await save(tester);
    expect(server.calls, hasLength(before));
    await pickDay(tester, formatShortDate(at(22, 0)), 26);
    await save(tester);
    expect(server.lastSent['repeat_until'], isoDay(at(26, 0)));
  });

  testWidgets('deleting asks first, and then it is gone at once',
      (tester) async {
    await edit(tester);
    await tap(tester, find.bySemanticsLabel('Delete event'));
    expect(find.text('Delete event?'), findsOneWidget);
    await tap(tester, find.text('Cancel'));
    expect(find.byType(EventFormSheet), findsOneWidget);
    await tap(tester, find.bySemanticsLabel('Delete event'));
    await tap(tester, find.text('Delete'));
    expect(find.byType(EventFormSheet), findsNothing);
    expect(find.byType(EventCard), findsNothing);
    expect(server.events, isEmpty);
  });

  testWidgets('an event that could not be deleted comes back',
      (tester) async {
    server.failing.add('DELETE /calendar/1');
    await edit(tester);
    await tap(tester, find.bySemanticsLabel('Delete event'));
    await tap(tester, find.text('Delete'));
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });

  testWidgets('trying an export again does not add it to Google twice',
      (tester) async {
    server.failing.add('POST /calendar/1/google-exported');
    await edit(tester);
    await tap(tester, find.text('Add to Google Calendar'));
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
    server.failing.clear();
    await tap(tester, find.text('Add to Google Calendar'));
    expect(find.text('This event is in Google Calendar.'), findsOneWidget);
    expect(google.exports, 1);
    expect(server.events.single['google_event_id'], 'g1');
  });

  testWidgets('everything in the form is named and big enough',
      (tester) async {
    use(repeat: 'weekly', until: isoDay(at(27, 0)));
    final semantics = tester.ensureSemantics();
    await pump(tester, size: const Size(360, 740));
    await tap(tester, find.bySemanticsLabel('New event'));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tap(tester, find.bySemanticsLabel('Close'));
    await tap(tester, find.text('Dinner'));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('the form fits on a small phone with large text',
      (tester) async {
    use(repeat: 'weekly', until: isoDay(at(27, 0)));
    await pump(tester, size: const Size(320, 640), textScale: 1.3);
    await tap(tester, find.text('Dinner'));
    await tester.ensureVisible(find.text('Save'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
