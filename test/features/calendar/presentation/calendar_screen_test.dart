import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/calendar/data/calendar_providers.dart';
import 'package:ourhub/features/calendar/data/calendar_repository.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/calendar/presentation/calendar_screen.dart';
import 'package:ourhub/features/goals/domain/goal.dart';
import 'package:ourhub/features/journal/data/journal_providers.dart';
import 'package:ourhub/features/journal/domain/journal_entry.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';
import 'package:ourhub/shared/widgets/neu_well.dart';

/// In-memory stand-in so the screen never hits the network.
class FakeCalendarRepository implements CalendarRepository {
  FakeCalendarRepository(this._events);

  final List<CalendarEvent> _events;

  @override
  Future<List<CalendarEvent>> listEvents() async => List.of(_events);

  @override
  Future<CalendarEvent> createEvent({
    required String title,
    required DateTime startAt,
    DateTime? endAt,
    bool allDay = false,
    String? location,
    bool isMajor = false,
    int? reminderLeadMinutes,
  }) async =>
      _events.first;

  @override
  Future<CalendarEvent> updateEvent(
    int eventId, {
    String? title,
    DateTime? startAt,
    DateTime? endAt,
    bool clearEndAt = false,
    bool? allDay,
    String? location,
    bool clearLocation = false,
    bool? isMajor,
    int? reminderLeadMinutes,
    bool clearReminder = false,
  }) async =>
      _events.firstWhere((e) => e.id == eventId);

  @override
  Future<void> deleteEvent(int eventId) async {}

  @override
  Future<CalendarEvent> markGoogleExported(int eventId, String googleEventId) async =>
      _events.firstWhere((e) => e.id == eventId);
}

/// Stub that does nothing, so tests don't need the notifications plugin.
class _NoopReminders extends LocalReminderService {
  @override
  Future<void> scheduleForEvent(CalendarEvent event) async {}

  @override
  Future<void> cancelForEvent(int eventId) async {}

  @override
  Future<void> scheduleForGoal(Goal goal) async {}

  @override
  Future<void> cancelForGoal(int goalId) async {}
}

void main() {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);

  final events = [
    CalendarEvent(
      id: 1,
      coupleId: 1,
      title: 'Anniversary Dinner',
      startAt: today.add(const Duration(hours: 20)),
      endAt: today.add(const Duration(hours: 22)),
      allDay: false,
      location: 'Osteria Mozza',
      isMajor: true,
      reminderLeadMinutes: 60,
      createdBy: 1,
    ),
    CalendarEvent(
      id: 2,
      coupleId: 1,
      title: 'Weekend Getaway',
      startAt: today.add(const Duration(days: 2)),
      allDay: true,
      isMajor: false,
      // Created by the partner (user 2) to exercise owner coloring.
      createdBy: 2,
    ),
  ];

  // The partner's favorite color, the same hex a chat bubble would use.
  final partnerColor = const Color(0xFFef6719); // tertiaryContainer

  Future<void> _pump(WidgetTester tester, {DateTime? displayedMonth}) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          calendarRepositoryProvider
              .overrideWith((ref) => FakeCalendarRepository(events)),
          if (displayedMonth != null)
            displayedMonthProvider.overrideWith((ref) => displayedMonth),
          reminderServiceProvider.overrideWith((ref) => _NoopReminders()),
          journalStreakProvider
              .overrideWith((ref) => Future<JournalStreak>.value(
                    const JournalStreak(currentStreak: 0, longestStreak: 0),
                  )),
          coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
                couple: Couple(
                id: 1,
                inviteCode: 'code',
                accentColor: '#adc6ff',
                pinHash: 'hash',
                createdAt: DateTime(2026),
              ),
                user: const OurUser(
                  id: 1,
                  name: 'Me',
                  role: 'partner_a',
                  favoriteColor: '#4b8eff',
                ),
                partner: OurUser(
                  id: 2,
                  name: 'Them',
                  role: 'partner_b',
                  favoriteColor: '#ef6719',
                ),
              )),
        ],
        child: MaterialApp(
          theme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: const CalendarScreen(),
        ),
      ),
    );
    // Load the events into the provider state.
    final container =
        ProviderScope.containerOf(tester.element(find.byType(CalendarScreen)));
    await container.read(calendarEventsProvider.notifier).load();
    await tester.pumpAndSettle();
  }

  testWidgets('renders event titles and an upcoming section', (tester) async {
    await _pump(tester);

    expect(find.text('Anniversary Dinner'), findsOneWidget);
    expect(find.text('Weekend Getaway'), findsOneWidget);
    expect(find.text('Upcoming'), findsOneWidget);
  });

  testWidgets('tapping a day shows that day’s events', (tester) async {
    // The getaway event (today+2) may fall in the next month, so show its
    // month in the grid to keep the test valid on any date.
    final getawayDay = today.add(const Duration(days: 2));
    await _pump(
      tester,
      displayedMonth: DateTime(getawayDay.year, getawayDay.month),
    );

    // The grid is in month view by default; tap the second event's day.
    final dayText = '${getawayDay.day}';
    // There may be multiple cells with that number across months; target the
    // one inside the grid by tapping the day text that is on the current month.
    final dayFinder = find.text(dayText, skipOffstage: false);
    expect(dayFinder, findsWidgets);

    await tester.tap(dayFinder.first);
    await tester.pumpAndSettle();

    // The header now shows the explicit day label instead of "Upcoming".
    expect(find.text('Upcoming'), findsNothing);
    expect(find.text('Weekend Getaway'), findsOneWidget);
    expect(find.text('Anniversary Dinner'), findsNothing);
  });

  testWidgets('week toggle switches the controls label', (tester) async {
    await _pump(tester);

    expect(find.text('Month'), findsOneWidget);
    // Tap the toggle pill.
    await tester.tap(find.byType(NeuToggle));
    await tester.pumpAndSettle();

    expect(find.text('Week'), findsOneWidget);
  });

  testWidgets('event indicators use the creator’s color', (tester) async {
    await _pump(tester);

    // The partner-created "Weekend Getaway" badge should use the partner's
    // favorite color (#ef6719), not the default primary. The badge day text
    // lives inside a NeuWell on the event card, distinct from the month-grid
    // day cell that also renders the number.
    final day = today.add(const Duration(days: 2)).day.toString();
    final badgeFinder = find.descendant(
      of: find.byType(NeuWell),
      matching: find.text(day),
    );
    expect(badgeFinder, findsOneWidget);
    final badgeText = tester.widget<Text>(badgeFinder);
    expect(badgeText.style?.color, partnerColor);
  });
}
