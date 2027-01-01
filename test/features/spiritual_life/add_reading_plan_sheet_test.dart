import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/domain/bible.dart';
import 'package:ourhub/shared/dates.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';

import 'spiritual_server.dart';

void main() {
  late SpiritualServer server;

  setUp(() => server = SpiritualServer());

  Future<void> open(WidgetTester tester, {Size? size}) async {
    await tester.show(server, size: size ?? const Size(400, 1600));
    await tester.tapOn(find.text('Reading'));
    await tester.tapOn(find.text('Start a reading plan'));
  }

  Map<String, dynamic> sent() => server.requests
      .lastWhere((RequestOptions r) => r.method == 'POST')
      .data as Map<String, dynamic>;

  Finder field(String label) => find.widgetWithText(TextField, label);

  testWidgets('a ready-made plan fills in everything', (tester) async {
    await open(tester);
    await tester.tapOn(find.text('The four Gospels in 40 days'));
    expect(find.text('Matthew 1 to John 21. About 2 chapters a day.'),
        findsOneWidget);
    await tester.tapOn(find.text('Create'));
    expect(sent(), {
      'title': 'The four Gospels in 40 days',
      'source_type': 'bible',
      'total_chapters': 89,
      'start_date': isoDay(today),
      'end_date': isoDay(day(39)),
      'first_chapter': 930,
    });
    expect(find.text('Create'), findsNothing);
  });

  testWidgets('a ready-made plan can still be changed', (tester) async {
    await open(tester);
    await tester.tapOn(find.text('The Gospel of John'));
    await tester.enterText(field('Name of the plan'), 'Our John');
    await tester.enterText(field('Number of chapters'), '10');
    await tester.pump();
    await tester.tapOn(find.text('Create'));
    expect(sent()['title'], 'Our John');
    expect(sent()['total_chapters'], 10);
    expect(sent()['end_date'], isoDay(day(20)));
  });

  testWidgets('a book of the Bible fills in its chapters', (tester) async {
    await open(tester);
    await tester.tapOn(find.text('Your own'));
    await tester.tapOn(find.text('Starts with'));
    await tester.tapOn(find.text('Exodus').last);
    expect(find.text('Exodus 1 to Exodus 40. About a chapter a day.'),
        findsOneWidget);
    await tester.tapOn(find.text('Create'));
    expect(sent()['title'], 'Exodus');
    expect(sent()['total_chapters'], 40);
    expect(sent()['first_chapter'], 51);
  });

  testWidgets('another book needs a name and a number of chapters',
      (tester) async {
    await open(tester);
    await tester.tapOn(find.text('Your own'));
    await tester.tapOn(find.text('Another book'));
    expect(find.text('Starts with'), findsNothing);
    MainButton create() => tester.widget(find.byType(MainButton));
    expect(create().onTap, isNull);
    await tester.enterText(field('Name of the plan'), 'The Hobbit');
    await tester.enterText(field('Number of chapters'), '19');
    await tester.pump();
    await tester.tapOn(find.text('Create'));
    expect(sent()['source_type'], 'book');
    expect(sent()['first_chapter'], isNull);
    expect(sent()['end_date'], isoDay(day(18)));
  });

  testWidgets('a plan can not go past the end of the Bible', (tester) async {
    await open(tester);
    await tester.tapOn(find.text('The Gospel of John'));
    await tester.enterText(field('Number of chapters'), '$bibleChapters');
    await tester.pump();
    expect(find.text('That goes past the end of the Bible.'), findsOneWidget);
    expect(
        tester.widget<MainButton>(find.byType(MainButton)).onTap, isNull);
  });

  testWidgets('a plan is edited with what it has', (tester) async {
    server.addPlan(1, 'John', days: [0, 1, 2], firstChapter: 998);
    Map<String, dynamic>? patched;
    server.routes['PATCH /reading/plans/1'] = (RequestOptions r) {
      patched = r.data as Map<String, dynamic>;
      server.plans[1]!['title'] = patched!['title'];
      return {...server.plans[1]!, 'today': const <Object>[], 'behind': 0};
    };
    await tester.show(server, size: const Size(400, 1600));
    await tester.tapOn(find.text('Reading'));
    await tester.tapOn(find.byTooltip('Options for John'));
    await tester.tapOn(find.text('Edit'));
    await tester.enterText(field('Name of the plan'), 'John again');
    await tester.pump();
    await tester.tapOn(find.text('Save'));
    expect(patched, {
      'title': 'John again',
      'source_type': 'bible',
      'total_chapters': 3,
      'start_date': isoDay(today),
      'end_date': isoDay(day(2)),
      'first_chapter': 998,
    });
    expect(find.text('John again'), findsOneWidget);
  });

  testWidgets('works on a small phone with the keyboard open',
      (tester) async {
    await loadInter();
    await open(tester, size: const Size(320, 568));
    await tester.tapOn(find.text('The New Testament in 90 days'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.settle();
    await tester.tapOn(find.text('Create'));
    expect(sent()['total_chapters'], 260);
    expect(tester.takeException(), isNull);
  });
}
