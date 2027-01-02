import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/spiritual_life/presentation/spiritual_life_screen.dart';
import 'package:ourhub/shared/dates.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/confirmation_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_server.dart';

typedef Json = Map<String, Object?>;

final today = dayOf(DateTime.now());

DateTime day(int fromToday) =>
    DateTime(today.year, today.month, today.day + fromToday);

/// Keeps what Ann (slot a, the one who is signed in) and Ben (slot b) do.
class SpiritualServer extends FakeServer {
  SpiritualServer() : super({}) {
    routes.addAll({
      'GET /prayer/points': (_) => {'points': points},
      'POST /prayer/points': (RequestOptions r) =>
          addPoint(9, (r.data as Map)['title'] as String),
      'GET /prayer/schedules': (_) => {'schedules': schedules},
      'GET /prayer/streak': streak,
      'GET /prayer/streak/calendar': _calendar,
      'GET /reading/plans': (_) => {
            'plans': [for (final id in plans.keys) _plan(id)]
          },
      'GET /reading/streak': streak,
      'GET /reading/streak/calendar': _calendar,
      'POST /reading/plans': (RequestOptions r) {
        final draft = r.data as Map;
        addPlan(9, draft['title'] as String,
            days: [0], firstChapter: draft['first_chapter'] as int?);
        return _plan(9);
      },
    });
  }

  static const streak = {'current_streak': 3, 'longest_streak': 5};
  final points = <Json>[];
  final schedules = <Json>[];
  final plans = <int, Json>{};
  final chapters = <int, List<Json>>{};

  static Json _calendar(RequestOptions r) => {
        'days': [
          {
            'date': isoDay(today),
            'authors': [1, 2],
            'is_complete': true,
          }
        ],
        'current_streak': 3,
        'longest_streak': 5,
        'total_complete_days': 12,
        'partners': [
          {'user_id': 1, 'name': 'Ann', 'favorite_color': null},
          {'user_id': 2, 'name': 'Ben', 'favorite_color': null},
        ],
      };

  Json addPoint(int id, String title,
      {bool mine = false,
      bool partner = false,
      int daysPrayed = 0,
      String? note,
      DateTime? answered}) {
    final point = <String, Object?>{
      'id': id,
      'couple_id': 1,
      'author_id': 2,
      'author_name': 'Ben',
      'title': title,
      'note': note,
      'a_done': mine,
      'b_done': partner,
      'my_slot': 'a',
      'answered_at': answered?.toUtc().toIso8601String(),
      'days_prayed': daysPrayed,
      'created_at': '2027-01-01T08:00:00Z',
    };
    points.add(point);
    routes['PATCH /prayer/points/$id'] = (RequestOptions r) {
      final data = r.data as Map;
      if (data['done'] case final bool done) {
        point['days_prayed'] = (point['days_prayed']! as int) + (done ? 1 : -1);
        point['a_done'] = done;
      }
      if (data['answered'] case final bool answered) {
        point['answered_at'] =
            answered ? DateTime.now().toUtc().toIso8601String() : null;
      }
      return point;
    };
    routes['DELETE /prayer/points/$id'] = (_) {
      points.remove(point);
      return null;
    };
    return point;
  }

  Json occurrence(int fromToday,
          {bool mine = false, bool partner = false, DateTime? movedTo}) =>
      {
        'occurrence_date': isoDay(day(fromToday)),
        // An hour after 21:00, so the day after in places to the east.
        'due_at': day(fromToday)
            .add(const Duration(hours: 22))
            .toUtc()
            .toIso8601String(),
        'effective_due_at': (movedTo ?? day(fromToday))
            .add(const Duration(hours: 21))
            .toUtc()
            .toIso8601String(),
        'status': 'pending',
        'a_done': mine,
        'b_done': partner,
        'my_slot': 'a',
        'rescheduled': movedTo != null,
      };

  void addSchedule(int id, String title, List<Json> occurrences) {
    final schedule = <String, Object?>{
      'id': id,
      'couple_id': 1,
      'created_by': 1,
      'title': title,
      'weekdays': [0, 4],
      'time': '21:00',
      'grace_minutes': 60,
      'reminder_enabled': true,
    };
    schedules.add(schedule);
    final path = '/prayer/schedules/$id';
    routes['GET $path/occurrences'] = (_) => {'occurrences': occurrences};
    for (final occurrence in occurrences) {
      final day = '$path/occurrences/${occurrence['occurrence_date']}';
      for (final (method, done) in [('POST', true), ('DELETE', false)]) {
        routes['$method $day/confirm'] = (_) {
          occurrence['a_done'] = done;
          return occurrence;
        };
      }
      routes['POST $day/reschedule'] = (RequestOptions r) => occurrence
        ..['effective_due_at'] = (r.data as Map)['to']
        ..['rescheduled'] = true;
    }
    routes['PATCH $path'] = (RequestOptions r) =>
        schedule..addAll(Json.from(r.data as Map));
    routes['POST $path/reminder'] = (RequestOptions r) =>
        schedule..['reminder_enabled'] = (r.data as Map)['enabled'];
    routes['DELETE $path'] = (_) {
      schedules.remove(schedule);
      return null;
    };
  }

  /// Has one chapter on each of [days], counted from today. [read] are those
  /// that both have read.
  void addPlan(int id, String title,
      {required List<int> days, int? firstChapter, int read = 0}) {
    plans[id] = {
      'id': id,
      'couple_id': 1,
      'created_by': 1,
      'title': title,
      'source_type': 'bible',
      'total_chapters': days.length,
      'start_date': isoDay(day(days.first)),
      'end_date': isoDay(day(days.last)),
      'reminder_enabled': false,
      'first_chapter': firstChapter,
    };
    final all = chapters[id] = [
      for (final (i, fromToday) in days.indexed)
        {
          'chapter_number': i + 1,
          'due_date': isoDay(day(fromToday)),
          'effective_due_date': isoDay(day(fromToday)),
          'status': 'pending',
          'a_done': i < read,
          'b_done': i < read,
          'my_slot': 'a',
          'rescheduled': false,
          'notes': null,
        }
    ];
    final path = '/reading/plans/$id';
    routes['GET $path'] = (_) => {..._plan(id), 'chapters': all};
    routes['DELETE $path'] = (_) {
      plans.remove(id);
      return null;
    };
    for (final chapter in all) {
      final each = '$path/chapters/${chapter['chapter_number']}';
      for (final (method, done) in [('POST', true), ('DELETE', false)]) {
        routes['$method $each/confirm'] = (_) => chapter..['a_done'] = done;
      }
      routes['PUT $each/notes'] = (RequestOptions r) =>
          chapter..['notes'] = (r.data as Map)['notes'];
      routes['POST $each/reschedule'] = (RequestOptions r) => chapter
        ..['effective_due_date'] = (r.data as Map)['to']
        ..['rescheduled'] = true;
    }
  }

  Json _plan(int id) {
    final all = chapters[id]!;
    final done = all.where((c) => c['a_done']! as bool && c['b_done']! as bool);
    final now = isoDay(today);
    return {
      ...plans[id]!,
      'done_chapters': done.length,
      'progress_pct': done.length * 100 ~/ all.length,
      'today': [
        for (final c in all)
          if (c['effective_due_date'] == now) c
      ],
      'behind': all
          .where((c) =>
              !(c['a_done']! as bool) &&
              (c['effective_due_date']! as String).compareTo(now) < 0)
          .length,
    };
  }
}

/// The real font, because the one of the tests is twice as wide.
Future<void> loadInter() async {
  final inter = FontLoader('Inter');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    inter.addFont(rootBundle.load('assets/fonts/Inter-$weight.ttf'));
  }
  await inter.load();
}

extension SpiritualTester on WidgetTester {
  Future<void> show(
    SpiritualServer server, {
    Size size = const Size(400, 3000),
    double textScale = 1,
    bool still = false,
    bool reminders = true,
    List<Override> overrides = const [],
  }) async {
    SharedPreferences.setMockInitialValues({'user_id': 1});
    view.physicalSize = size;
    view.devicePixelRatio = 1;
    platformDispatcher.alwaysUse24HourFormatTestValue = true;
    addTearDown(view.reset);
    addTearDown(platformDispatcher.clearAllTestValues);
    await pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider.overrideWithValue(server.dio),
        reminderServiceProvider
            .overrideWithValue(LocalReminderService(supported: false)),
        remindersAvailableProvider.overrideWithValue(reminders),
        coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
              couple: Couple(
                id: 1,
                inviteCode: 'ABC123',
                accentColor: '#adc6ff',
                createdAt: DateTime.utc(2026),
              ),
              user: const OurUser(id: 1, name: 'Ann', role: 'owner'),
              partner: const OurUser(id: 2, name: 'Ben', role: 'partner'),
            )),
        ...overrides,
      ],
      child: MaterialApp(
        theme: AppTheme.current,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            disableAnimations: still,
          ),
          child: child!,
        ),
        home: const SpiritualLifeScreen(),
      ),
    ));
    await settle();
  }

  /// Also waits for answers, which come without a frame being planned.
  Future<void> settle() async {
    for (var i = 0; i < 10; i++) {
      await pump(const Duration(milliseconds: 50));
    }
    await pumpAndSettle();
  }

  /// For a long answer, which Dio reads in an isolate, in real time.
  Future<void> waitFor(Finder finder) async {
    for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
      await runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await settle();
    }
  }

  Future<void> tapOn(Finder finder) async {
    await ensureVisible(finder);
    await pump();
    await tap(finder);
    await settle();
  }

  ConfirmationRow ticks(String about) => widget(ticksOf(about));
}

Finder ticksOf(String about) => find.byWidgetPredicate(
    (widget) => widget is ConfirmationRow && widget.about == about);

/// A day of this month in the date picker.
Finder inCalendar(DateTime date) => find
    .descendant(
        of: find.byType(CalendarDatePicker), matching: find.text('${date.day}'))
    .first;

Finder youAt(String about) =>
    find.descendant(of: ticksOf(about), matching: find.text('You'));
