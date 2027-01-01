import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/domain/bible.dart';
import 'package:ourhub/features/spiritual_life/presentation/chapter_row.dart';
import 'package:ourhub/shared/dates.dart';
import 'package:ourhub/shared/widgets/neu_progress_bar.dart';

import 'spiritual_server.dart';

/// Where John starts in the Bible.
const _john = 998;

void main() {
  late SpiritualServer server;

  setUp(() => server = SpiritualServer());

  Future<void> show(WidgetTester tester, {Size? size}) async {
    await tester.show(server, size: size ?? const Size(400, 3000));
    await tester.tapOn(find.text('Reading'));
  }

  List<String> rows(WidgetTester tester) => [
        for (final row in tester.widgetList<ChapterRow>(find.byType(ChapterRow)))
          row.name
      ];

  testWidgets("today's chapters are on the closed card and can be ticked",
      (tester) async {
    server.addPlan(1, 'The Gospel of John',
        days: [-1, 0, 1], firstChapter: _john, read: 1);
    server.chapters[1]![1]['b_done'] = true;
    await show(tester);
    expect(rows(tester), ['John 2']);
    expect(find.text('1 of 3 chapters'), findsOneWidget);
    expect(server.calls, isNot(contains('GET /reading/plans/1')));

    await tester.tapOn(youAt('John 2'));
    expect(find.text('2 of 3 chapters'), findsOneWidget);
    expect(find.text('Together'), findsOneWidget);
    await tester.tapOn(youAt('John 2'));
    expect(find.text('1 of 3 chapters'), findsOneWidget);
  });

  testWidgets('a tick shows at once and goes back when it fails',
      (tester) async {
    server.addPlan(1, 'John', days: [0, 1], firstChapter: _john);
    await show(tester);
    await tester.tapOn(find.text('Show all chapters'));
    for (final chapter in ['John 1', 'John 2']) {
      final number = chapter.substring(5);
      server.failing.add('POST /reading/plans/1/chapters/$number/confirm');
      await tester.tap(youAt(chapter));
      await tester.pump();
      expect(tester.ticks(chapter).mineDone, isTrue);
      await tester.settle();
      expect(tester.ticks(chapter).mineDone, isFalse);
    }
  });

  testWidgets('a book we do not know counts its chapters', (tester) async {
    server.addPlan(1, 'The Hobbit', days: [0, 1]);
    await show(tester);
    expect(rows(tester), ['Chapter 1']);
  });

  testWidgets('the whole Bible opens at today with only a few rows',
      (tester) async {
    server.addPlan(1, 'The Bible',
        days: [for (var i = 0; i < 1189; i++) i ~/ 3 - 200], firstChapter: 1);
    await show(tester, size: const Size(360, 740));
    final now = rows(tester);
    expect(now, [for (final place in [601, 602, 603]) bibleChapter(place)]);

    await tester.tapOn(find.text('Show all chapters'));
    await tester.waitFor(find.text('Show earlier'));
    final open = rows(tester);
    expect(open, hasLength(lessThan(20)));
    expect(open.take(3), now);
    expect(find.text('Tomorrow'), findsNWidgets(3));
    expect(find.text('Show earlier'), findsOneWidget);

    await tester.tapOn(find.text('Show more'));
    expect(rows(tester), hasLength(open.length + 10));
    await tester.tapOn(find.text('Show earlier'));
    expect(rows(tester), hasLength(open.length + 20));
  });

  testWidgets('opening a plan does not move what is above', (tester) async {
    server.addPlan(1, 'John',
        days: [for (var i = 0; i < 21; i++) i - 10],
        firstChapter: _john,
        read: 10);
    await show(tester, size: const Size(360, 740));
    final before = tester.getTopLeft(find.text('John 11'));
    await tester.tap(find.text('Show all chapters'));
    await tester.settle();
    expect(tester.getTopLeft(find.text('John 11')), before);
  });

  testWidgets('leads to the first chapter to catch up on', (tester) async {
    server.addPlan(1, 'The Bible',
        days: [for (var i = 0; i < 400; i++) i - 300],
        firstChapter: 1,
        read: 297);
    await show(tester, size: const Size(360, 740));
    expect(find.text('You have 3 readings to catch up on.'), findsOneWidget);
    await tester.tap(find.text('Go to the first'));
    await tester.waitFor(find.text('Show earlier'));
    final first = rows(tester)[1];
    final place = tester.getRect(ticksOf(first));
    expect(place.top, greaterThan(0));
    expect(place.bottom, lessThan(740));

    await tester.tap(youAt(first));
    await tester.settle();
    expect(find.text('You have 2 readings to catch up on.'), findsOneWidget);
    expect(tester.ticks(first).mineDone, isTrue);
  });

  testWidgets('a late chapter can be moved', (tester) async {
    server.addPlan(1, 'John', days: [-1, 1], firstChapter: _john);
    await show(tester);
    expect(find.text('Nothing to read today.'), findsOneWidget);
    await tester.tapOn(find.text('Show all chapters'));
    expect(find.text('Move'), findsOneWidget);
    await tester.tapOn(find.text('Move'));
    await tester.tapOn(inCalendar(today));
    await tester.tapOn(find.text('OK'));
    expect(server.chapters[1]!.first['effective_due_date'], isoDay(today));
    expect(find.text('Today, moved'), findsOneWidget);
    expect(find.textContaining('catch up'), findsNothing);
  });

  testWidgets('notes are kept per chapter, also from the closed card',
      (tester) async {
    server.addPlan(1, 'John', days: [0, 1], firstChapter: _john);
    await show(tester);
    await tester.tapOn(find.byTooltip('Add notes for John 1'));
    server.failing.add('PUT /reading/plans/1/chapters/1/notes');
    await tester.enterText(find.byType(TextField), 'The Word');
    await tester.tapOn(find.text('Save'));
    expect(find.text('The Word'), findsOneWidget);

    server.failing.clear();
    await tester.tapOn(find.text('Save'));
    expect(server.chapters[1]!.first['notes'], 'The Word');
    await tester.tapOn(find.byTooltip('Notes for John 1'));
    expect(find.text('The Word'), findsOneWidget);
    await tester.enterText(find.byType(TextField), ' ');
    await tester.tapOn(find.text('Save'));
    expect(server.chapters[1]!.first['notes'], isNull);
    expect(find.byTooltip('Add notes for John 1'), findsOneWidget);
  });

  testWidgets('chapters that did not load can be asked for again',
      (tester) async {
    server.addPlan(1, 'John', days: [0, 1], firstChapter: _john);
    server.failing.add('GET /reading/plans/1');
    await show(tester);
    await tester.tapOn(find.text('Show all chapters'));
    server.failing.clear();
    await tester.tapOn(find.text('Couldn’t load the chapters. Try again'));
    expect(rows(tester), ['John 1', 'John 2']);
  });

  testWidgets('the progress can be heard, and does not move with less motion',
      (tester) async {
    Future<double> widthAfter(Duration time, {required bool still}) async {
      Widget bar(double progress) => MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(disableAnimations: still),
              child: NeuProgressBar(progress: progress),
            ),
          );
      await tester.pumpWidget(bar(0));
      await tester.pumpWidget(bar(50));
      await tester.pump(time);
      return tester
          .widget<FractionallySizedBox>(find.byType(FractionallySizedBox))
          .widthFactor!;
    }

    const halfway = Duration(milliseconds: 100);
    expect(await widthAfter(halfway, still: false), inExclusiveRange(0, 0.5));
    await tester.pumpWidget(const SizedBox());
    expect(await widthAfter(Duration.zero, still: true), 0.5);
    final semantics = tester.ensureSemantics();
    expect(tester.getSemantics(find.byType(NeuProgressBar)),
        matchesSemantics(label: 'Progress', value: '50%'));
    semantics.dispose();
  });
}
