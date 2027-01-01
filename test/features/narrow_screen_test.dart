import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/calendar/presentation/calendar_screen.dart';
import 'package:ourhub/shared/dates.dart';

class _EmptyAdapter implements HttpClientAdapter {
  static const _bodies = {
    '/prayer/points': {'points': []},
    '/prayer/schedules': {'schedules': []},
    '/prayer/streak': {'current_streak': 0, 'longest_streak': 0},
    '/reading/plans': {'plans': []},
    '/reading/streak': {'current_streak': 0, 'longest_streak': 0},
    '/calendar': {'events': []},
  };

  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString(jsonEncode(_bodies[options.path] ?? {}), 200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          });

  @override
  void close({bool force = false}) {}
}

void main() {
  Future<void> pump(WidgetTester tester, Widget screen) async {
    tester.view.physicalSize = const Size(375, 812);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        apiClientProvider
            .overrideWithValue(Dio()..httpClientAdapter = _EmptyAdapter()),
        coupleWithUserProvider.overrideWith((ref) async => null),
      ],
      child: MaterialApp(
        // The test font is about twice as wide as the app's real one.
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(0.55)),
          child: child!,
        ),
        home: screen,
      ),
    ));
    await tester.pump(const Duration(seconds: 1));
  }

  testWidgets('the calendar month stays on one line on a phone',
      (tester) async {
    await pump(tester, const CalendarScreen());
    final month = find.text(formatMonth(DateTime.now()));
    final title = tester.renderObject<RenderBox>(month);
    final style = tester.widget<Text>(month).style!;
    expect(title.size.height, lessThan(style.fontSize! * 0.55 * 2));
  });
}
