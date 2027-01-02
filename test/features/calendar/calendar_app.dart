import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/services/google_calendar_service.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/calendar/domain/calendar_event.dart';
import 'package:ourhub/shared/dates.dart';
import 'package:ourhub/shared/theme/app_theme.dart';

import '../../support/fake_server.dart';

Map<String, dynamic> eventJson(
  int id,
  String title,
  DateTime start, {
  DateTime? end,
  bool allDay = false,
  bool major = false,
  int by = 1,
  String? location,
  String? repeat,
  String? until,
}) =>
    {
      'id': id,
      'couple_id': 1,
      'created_by': by,
      'title': title,
      'start_at': start.toUtc().toIso8601String(),
      'end_at': end?.toUtc().toIso8601String(),
      'all_day': allDay,
      'location': location,
      'is_major': major,
      'reminder_lead_minutes': null,
      'google_event_id': null,
      'repeat': repeat,
      'repeat_until': until,
    };

/// Keeps [events] and answers as the server does.
class CalendarServer extends FakeServer {
  CalendarServer(this.events) : super({}) {
    routes['GET /calendar'] = (_) => {'events': events};
    routes['POST /calendar'] = (RequestOptions request) {
      final event = {
        'id': 100,
        'couple_id': 1,
        'created_by': 1,
        ...request.data as Map<String, dynamic>,
      };
      events.add(event);
      return event;
    };
    for (final event in events) {
      final path = '/calendar/${event['id']}';
      routes['PATCH $path'] = (RequestOptions request) =>
          event..addAll(request.data as Map<String, dynamic>);
      routes['DELETE $path'] = (_) => events.remove(event);
      routes['POST $path/google-exported'] = (RequestOptions request) =>
          event..addAll(request.data as Map<String, dynamic>);
    }
  }

  final List<Map<String, dynamic>> events;

  Map<String, dynamic> get lastSent =>
      requests.last.data as Map<String, dynamic>;
}

class FakeGoogle extends GoogleCalendarService {
  int exports = 0;

  @override
  bool get available => true;

  @override
  Future<String> exportEvent(CalendarEvent event) async => 'g${++exports}';
}

/// [screen] on a phone in Nigeria: weeks start on Monday, and it is 14:00
/// instead of 2 PM.
Future<ProviderContainer> pumpCalendar(
  WidgetTester tester,
  CalendarServer server,
  Widget screen, {
  Size size = const Size(360, 740),
  Locale locale = const Locale('en', 'NG'),
  double textScale = 1,
  bool still = false,
  List<Override> overrides = const [],
  bool settle = true,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher
    ..localeTestValue = locale
    ..alwaysUse24HourFormatTestValue = locale.countryCode != 'US';
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  final container = ProviderContainer(overrides: [
    apiClientProvider.overrideWithValue(server.dio),
    reminderServiceProvider
        .overrideWithValue(LocalReminderService(supported: false)),
    remindersAvailableProvider.overrideWithValue(true),
    coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
          couple: Couple(
            id: 1,
            inviteCode: 'code',
            accentColor: '#adc6ff',
            createdAt: DateTime(2026),
          ),
          user: const OurUser(
              id: 1, name: 'Ada', role: 'partner_a', favoriteColor: '#4b8eff'),
          partner: const OurUser(
              id: 2, name: 'Ben', role: 'partner_b', favoriteColor: '#ef6719'),
        )),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp(
      theme: AppTheme.current,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: still,
          alwaysUse24HourFormat: uses24Hours,
        ),
        child: child!,
      ),
      home: screen,
    ),
  ));
  if (settle) await tester.pumpAndSettle();
  return container;
}
