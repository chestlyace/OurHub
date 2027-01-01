import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/features/spiritual_life/domain/reading_plan.dart';
import 'package:ourhub/features/spiritual_life/presentation/add_reading_plan_sheet.dart';

void main() {
  late DateTime start, end;

  Future<void> pump(WidgetTester tester, {ReadingPlan? initial}) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: AddReadingPlanSheet(
          initial: initial,
          onSubmit: ({
            required title,
            required sourceType,
            required totalChapters,
            required startDate,
            required endDate,
          }) async {
            start = startDate;
            end = endDate;
          },
        ),
      ),
    ));
  }

  String shown(DateTime d) => '${d.month}/${d.day}/${d.year}';

  testWidgets('the end date shown is the one that is saved', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField).first, 'John');
    await tester.enterText(find.byType(TextField).last, '21');
    await tester.pump();
    final now = DateTime.now();
    final expected = DateTime(now.year, now.month, now.day + 20);
    expect(find.text(shown(expected)), findsOneWidget);
    await tester.tap(find.text('Create'));
    await tester.pumpAndSettle();
    expect(DateUtils.isSameDay(end, expected), isTrue);
  });

  testWidgets('a start after the end moves the end', (tester) async {
    await pump(
      tester,
      initial: ReadingPlan(
        id: 1,
        coupleId: 1,
        createdBy: 1,
        title: 'John',
        sourceType: 'bible',
        totalChapters: 3,
        startDate: DateTime(2027, 1, 4),
        endDate: DateTime(2027, 1, 6),
        reminderEnabled: false,
        doneChapters: 0,
        progressPct: 0,
      ),
    );
    await tester.tap(find.text('1/4/2027'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('20'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save Changes'));
    await tester.pumpAndSettle();
    expect(start, DateTime(2027, 1, 20));
    expect(end.isBefore(start), isFalse);
  });
}
