import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/spiritual_life/domain/prayer_schedule.dart';
import 'package:ourhub/features/spiritual_life/presentation/prayer_schedule_card.dart';
import 'package:ourhub/shared/widgets/neu_toggle.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString('{"occurrences": []}', 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}

void main() {
  const schedule = PrayerSchedule(
    id: 1,
    coupleId: 1,
    createdBy: 1,
    title: 'Morning',
    weekdays: [0, 2],
    time: '08:00',
    graceMinutes: 60,
    reminderEnabled: true,
  );

  for (final supported in [true, false]) {
    testWidgets(
        'reminder toggle is ${supported ? 'shown' : 'hidden'} when reminders '
        'are ${supported ? '' : 'not '}supported', (tester) async {
      await tester.pumpWidget(ProviderScope(
        overrides: [
          apiClientProvider
              .overrideWithValue(Dio()..httpClientAdapter = _OfflineAdapter()),
          reminderServiceProvider
              .overrideWithValue(LocalReminderService(supported: supported)),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PrayerScheduleCard(schedule: schedule),
          ),
        ),
      ));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(NeuToggle), supported ? findsOneWidget : findsNothing);
    });
  }
}
