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
import 'package:ourhub/core/providers/auth_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/auth/presentation/login_screen.dart';
import 'package:ourhub/features/couples/presentation/pin_lock_screen.dart';
import 'package:ourhub/features/goals/presentation/goal_details_screen.dart';
import 'package:ourhub/routing/app_lock.dart';
import 'package:ourhub/routing/app_router.dart';

import '../support/chat_overrides.dart';

/// Checks the PIN 1234 unless [pinStatus] is set, and knows nothing else.
class _Server implements HttpClientAdapter {
  int? pinStatus;
  final paths = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    paths.add(options.path);
    if (options.path != '/couples/me/pin/verify') {
      return ResponseBody.fromString('{"detail":"not found"}', 404);
    }
    if (pinStatus == 0) throw const FormatException('offline');
    final right = sha256.convert(utf8.encode('1234')).toString();
    final sent = (options.data as Map)['pin_hash'];
    return ResponseBody.fromString(
        '', pinStatus ?? (sent == right ? 204 : 403));
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final couple = CoupleWithUser(
    couple: Couple(
      id: 1,
      inviteCode: 'ABC123',
      accentColor: '#adc6ff',
      createdAt: DateTime.parse('2026-01-01T00:00:00Z'),
    ),
    user: OurUser(id: 1, name: 'Alice', role: 'owner'),
  );

  late _Server server;
  setUp(() => server = _Server());

  Future<ProviderContainer> openAt(
    WidgetTester tester,
    String location, {
    required bool signedIn,
    Object? sessionError,
    AppLock? lock,
    bool realCouple = false,
  }) async {
    SharedPreferences.setMockInitialValues(
        signedIn ? {'access_token': 'token', 'user_id': 1} : {});
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      apiClientProvider
          .overrideWithValue(Dio()..httpClientAdapter = server),
      if (!realCouple)
        coupleWithUserProvider.overrideWith(
            (ref) async => sessionError == null ? couple : throw sessionError),
      ...chatOverrides(),
      if (lock != null) appLockProvider.overrideWithValue(lock),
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
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
  }

  for (final location in ['/home', '/journal/new', '/pin-lock', '/pairing']) {
    testWidgets('signed out: opening $location shows login', (tester) async {
      await openAt(tester, location, signedIn: false);
      expect(find.byType(LoginScreen), findsOneWidget);
    });
  }

  testWidgets('signed out: nothing is requested without a session',
      (tester) async {
    await openAt(tester, '/', signedIn: false, realCouple: true);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(server.paths, isEmpty);
  });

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

  testWidgets('asking for the couple again keeps the keypad', (tester) async {
    final container = await openAt(tester, '/', signedIn: true);
    container.invalidate(coupleWithUserProvider);
    await tester.pump();
    expect(find.text('5'), findsOneWidget);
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

  for (final (status, message) in [
    (null, 'Incorrect PIN'),
    (429, 'Too many tries. Wait a few minutes and try again.'),
    (0, "Can't reach Twofold. Check your connection and try again."),
  ]) {
    testWidgets('a refused PIN explains why: $message', (tester) async {
      server.pinStatus = status;
      await openAt(tester, '/', signedIn: true);
      await enterPin(tester, '9999');
      expect(find.text(message), findsOneWidget);
      expect(find.byType(HomeShell), findsNothing);
    });
  }

  testWidgets('signing out leaves every screen and locks the app',
      (tester) async {
    final container = await openAt(tester, '/', signedIn: true);
    await enterPin(tester, '1234');
    await (await SharedPreferences.getInstance()).clear();
    await container.read(authStateProvider.notifier).refresh();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(LoginScreen), findsOneWidget);
    container.read(appRouterProvider).go('/home');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(HomeShell), findsNothing);
  });

  group('after a while in the background', () {
    late DateTime now;

    Future<ProviderContainer> writeThenLeave(
        WidgetTester tester, Duration away) async {
      now = DateTime(2027);
      final container = await openAt(tester, '/',
          signedIn: true, lock: AppLock(now: () => now));
      await enterPin(tester, '1234');
      container.read(appRouterProvider).push('/journal/new');
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Half a thought');
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      now = now.add(away);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
      return container;
    }

    testWidgets('the PIN is asked again and unsaved text survives',
        (tester) async {
      await writeThenLeave(tester, const Duration(minutes: 10));
      expect(find.byType(PinLockScreen), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PinLockScreen), findsOneWidget);

      await enterPin(tester, '1234');
      await tester.pumpAndSettle();
      expect(find.byType(PinLockScreen), findsNothing);
      expect(find.text('Half a thought'), findsOneWidget);
    });

    testWidgets('a quick look elsewhere does not lock', (tester) async {
      await writeThenLeave(tester, const Duration(seconds: 20));
      expect(find.byType(PinLockScreen), findsNothing);
      expect(find.text('Half a thought'), findsOneWidget);
    });
  });
}
