import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/spiritual_life/domain/prayer_schedule.dart';
import 'package:ourhub/features/spiritual_life/presentation/prayer_week.dart';

// A Wednesday.
final _today = DateTime(2027, 1, 6);

PrayerOccurrence _on(int day,
        {bool mine = false, bool partner = false, int? movedTo}) =>
    PrayerOccurrence(
      occurrenceDate: DateTime(2027, 1, day),
      // The time to tick in ends after midnight.
      dueAt: DateTime(2027, 1, day + 1, 0, 30),
      effectiveDueAt: movedTo == null
          ? DateTime(2027, 1, day + 1, 0, 30)
          : DateTime(2027, 1, movedTo, 23, 30),
      aDone: mine,
      bDone: partner,
      mySlot: 'a',
      rescheduled: movedTo != null,
    );

void main() {
  final device =
      TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
  setUp(() => device.localeTestValue = const Locale('en', 'GB'));
  tearDown(device.clearLocaleTestValue);

  List<DayMark> marks(List<PrayerOccurrence> occurrences) =>
      [for (final (_, mark) in weekOf(occurrences, _today)) mark];

  test('a week shows how each day went', () {
    expect(
        marks([
          _on(4, mine: true, partner: true),
          _on(5, partner: true),
          _on(6),
          _on(8),
        ]),
        [
          DayMark.both,
          DayMark.one,
          DayMark.coming,
          DayMark.none,
          DayMark.coming,
          DayMark.none,
          DayMark.none,
        ]);
  });

  test('only a day that had a prayer can be missed', () {
    expect(marks([_on(5)]).take(3),
        [DayMark.none, DayMark.missed, DayMark.none]);
  });

  test('a prayer that was moved counts on its new day', () {
    expect(marks([_on(4, movedTo: 8)]), [
      for (var day = 4; day < 11; day++)
        day == 8 ? DayMark.coming : DayMark.none
    ]);
  });

  test('says in words how a day went', () {
    String words(PrayerOccurrence o) => o.words(_today, partner: 'Ben');
    expect(words(_on(4, mine: true, partner: true)), 'Both prayed');
    expect(words(_on(4, partner: true)), 'Only Ben prayed');
    expect(words(_on(4, mine: true)), 'Only you prayed');
    expect(words(_on(4)), 'Missed');
    expect(words(_on(4, movedTo: 8)), startsWith('Moved to Fri'));
    expect(words(_on(6)), 'Today');
    expect(words(_on(6, partner: true)), 'Ben prayed');
    expect(words(_on(8)), 'Coming up');
  });

  testWidgets('follows the week of the device and can be heard',
      (tester) async {
    device.localeTestValue = const Locale('en', 'US');
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(MaterialApp(
      home: PrayerWeek(week: weekOf([_on(5)], _today), today: _today),
    ));
    expect(tester.widgetList<Text>(find.byType(Text)).map((t) => t.data),
        ['S', 'M', 'T', 'W', 'T', 'F', 'S']);
    expect(find.bySemanticsLabel('Tuesday: missed'), findsOneWidget);
    expect(find.bySemanticsLabel('Sunday: no prayer'), findsOneWidget);
    semantics.dispose();
  });
}
