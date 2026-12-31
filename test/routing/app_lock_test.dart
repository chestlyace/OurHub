import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/app.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/auth/presentation/login_screen.dart';
import 'package:ourhub/features/couples/presentation/pin_lock_screen.dart';
import 'package:ourhub/features/goals/presentation/goal_details_screen.dart';
import 'package:ourhub/features/journal/data/journal_realtime_service.dart';
import 'package:ourhub/routing/app_router.dart';

class _OfflineAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions options,
          Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async =>
      ResponseBody.fromString('{"detail":"not found"}', 404);

  @override
  void close({bool force = false}) {}
}

void main() {
  final couple = CoupleWithUser(
    couple: Couple(
      id: 1,
      inviteCode: 'ABC123',
      accentColor: '#adc6ff',
      pinHash: sha256.convert(utf8.encode('1234')).toString(),
      createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
    ),
    user: OurUser(id: 1, name: 'Alice', role: 'owner'),
  );

  Future<ProviderContainer> openAt(
    WidgetTester tester,
    String location, {
    required bool signedIn,
    Object? sessionError,
  }) async {
    SharedPreferences.setMockInitialValues(
        signedIn ? {'access_token': 'token', 'user_id': 1} : {});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      apiClientProvider
          .overrideWithValue(Dio()..httpClientAdapter = _OfflineAdapter()),
      coupleWithUserProvider.overrideWith(
          (ref) async => sessionError == null ? couple : throw sessionError),
      journalRealtimeProvider.overrideWith((ref) => const Stream.empty()),
    ]);
    addTearDown(container.dispose);

    container.read(appRouterProvider).go(location);
    await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const App()));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    return container;
  }

  Future<void> enterPin(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  for (final location in ['/home', '/journal/new', '/pin-lock', '/pairing']) {
    testWidgets('signed out: opening $location shows login', (tester) async {
      await openAt(tester, location, signedIn: false);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  }

  testWidgets('signed in: opening /home directly asks for the PIN',
      (tester) async {
    await openAt(tester, '/home', signedIn: true);
    expect(find.byType(PinLockScreen), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);
  });

  testWidgets('an expired session goes back to login', (tester) async {
    final request = RequestOptions(path: '/couples/me');
    await openAt(
      tester,
      '/',
      signedIn: true,
      sessionError: DioException(
        requestOptions: request,
        response: Response(requestOptions: request, statusCode: 401),
      ),
    );
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('an unreachable server offers a retry', (tester) async {
    await openAt(
      tester,
      '/',
      signedIn: true,
      sessionError:
          DioException(requestOptions: RequestOptions(path: '/couples/me')),
    );
    expect(find.text("Can't reach Twofold"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('editing the address on the PIN screen does not unlock',
      (tester) async {
    final container = await openAt(tester, '/', signedIn: true);
    container.read(appRouterProvider).go('/home');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(PinLockScreen), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);
  });

  testWidgets('the PIN opens home', (tester) async {
    await openAt(tester, '/', signedIn: true);
    await enterPin(tester, '1234');
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('going back to the PIN screen once unlocked stays on home',
      (tester) async {
    final container = await openAt(tester, '/', signedIn: true);
    await enterPin(tester, '1234');
    container.read(appRouterProvider).go('/pin-lock');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(PinLockScreen), findsNothing);
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('the PIN returns to the screen that was opened, above home',
      (tester) async {
    final container =
        await openAt(tester, '/goals/detail?id=7', signedIn: true);
    await enterPin(tester, '1234');
    expect(find.byType(GoalDetailsScreen), findsOneWidget);
    expect(container.read(appRouterProvider).canPop(), isTrue);
  });
}
