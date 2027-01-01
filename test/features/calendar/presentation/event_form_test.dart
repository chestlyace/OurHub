import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/features/calendar/domain/calendar_event.dart';
import 'package:ourhub/features/calendar/presentation/event_form_sheet.dart';

void main() {
  Future<CalendarEvent?> edit(WidgetTester tester, CalendarEvent event,
      Future<void> Function() change) async {
    tester.view.physicalSize = const Size(900, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late BuildContext context;
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(body: Builder(builder: (c) {
          context = c;
          return const SizedBox();
        })),
      ),
    ));
    final result = EventFormSheet.show(context,
        initial: event, anchorDay: DateTime(2027, 1, 1));
    await tester.pumpAndSettle();
    await change();
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    return result;
  }

  CalendarEvent dinner({DateTime? end}) => CalendarEvent(
        id: 1,
        coupleId: 1,
        title: 'Dinner',
        startAt: DateTime(2027, 1, 20, 19),
        endAt: end,
      );

  Future<void> pickDay(WidgetTester tester, String day) async {
    await tester.tap(find.text('Wed, Jan 20, 2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text(day));
    await tester.tap(find.text('OK'));
  }

  for (final (day, date) in [('25', 25), ('12', 12)]) {
    testWidgets('moving an event to the ${day}th keeps its length',
        (tester) async {
      final saved = await edit(
          tester,
          dinner(end: DateTime(2027, 1, 20, 21)),
          () => pickDay(tester, day));
      expect(saved!.startAt, DateTime(2027, 1, date, 19));
      expect(saved.endAt, DateTime(2027, 1, date, 21));
    });
  }

  testWidgets('an event without an end keeps none', (tester) async {
    final saved = await edit(tester, dinner(), () async {});
    expect(saved!.endAt, isNull);
  });

  testWidgets('an end time before the start means the next day',
      (tester) async {
    final saved = await edit(
        tester, dinner(end: DateTime(2027, 1, 20, 21)), () async {
      await tester.tap(find.text('9:00 PM (end)'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AM'));
      await tester.tap(find.text('OK'));
    });
    expect(saved!.endAt, DateTime(2027, 1, 21, 9));
  });

  testWidgets('an end can be added to an event without one', (tester) async {
    final saved = await edit(tester, dinner(),
        () => tester.tap(find.text('Add end time')));
    expect(saved!.endAt, DateTime(2027, 1, 20, 20));
  });
}
