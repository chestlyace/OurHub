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
import 'package:ourhub/features/auth/data/biometrics.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/auth/presentation/login_screen.dart';
import 'package:ourhub/features/couples/presentation/pin_lock_screen.dart';
import 'package:ourhub/features/notes/presentation/notes_screen.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/auth/presentation/pairing_screen.dart';
import 'package:ourhub/routing/app_lock.dart';
import 'package:ourhub/routing/app_router.dart';
import 'package:ourhub/features/today/presentation/today_screen.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/theme/theme_choice.dart';
import 'package:ourhub/shared/widgets/glass_nav_bar.dart';

import '../support/account_app.dart' show FakeBiometrics;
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
  late FakeRealtime realtime;
  CoupleWithUser? current;
  setUp(() {
    server = _Server();
    current = couple;
  });

  Future<ProviderContainer> openAt(
    WidgetTester tester,
    String location, {
    required bool signedIn,
    Object? sessionError,
    AppLock? lock,
    bool realCouple = false,
    Biometrics? biometrics,
  }) async {
    SharedPreferences.setMockInitialValues({
      if (signedIn) ...{'access_token': 'token', 'user_id': 1},
      if (biometrics != null) biometricUserKey: 1,
    });
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(overrides: [
      apiClientProvider
          .overrideWithValue(Dio()..httpClientAdapter = server),
      if (!realCouple)
        coupleWithUserProvider.overrideWith(
            (ref) async => sessionError == null ? current : throw sessionError),
      ...chatOverrides(onRealtime: (made) => realtime = made),
      if (biometrics != null) biometricsProvider.overrideWithValue(biometrics),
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

  for (final location in [
    '/home',
    '/settings',
    '/journal/new',
    '/pin-lock',
    '/pairing',
    '/onboarding/join',
  ]) {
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

  testWidgets('settings cannot be opened before the PIN', (tester) async {
    final container = await openAt(tester, '/settings', signedIn: true);
    expect(find.byType(PinLockScreen), findsOneWidget);
    container.read(appRouterProvider).go('/settings');
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(PinLockScreen), findsOneWidget);
    expect(find.text('ABC123'), findsNothing);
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
        await openAt(tester, '/notes/page?id=7', signedIn: true);
    await enterPin(tester, '1234');
    expect(find.byType(NotePageScreen), findsOneWidget);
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

  testWidgets('a session that ends takes the recent emoji with it',
      (tester) async {
    final container = await openAt(tester, '/', signedIn: true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('recent_emojis', ['😂']);
    await prefs.remove('access_token');
    await container.read(authStateProvider.notifier).refresh();
    await tester.pump(const Duration(milliseconds: 400));
    expect(prefs.containsKey('recent_emojis'), isFalse);
  });

  testWidgets('leaving the couple on another device clears this one',
      (tester) async {
    final container = await openAt(tester, '/',
        signedIn: true, biometrics: FakeBiometrics());
    expect(find.byType(HomeShell), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saved:1/calendar', '{}');
    current = null;
    container.invalidate(coupleWithUserProvider);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(find.byType(PairingScreen), findsOneWidget);
    expect(find.byType(HomeShell), findsNothing);
    expect(prefs.getKeys(), isNot(contains('saved:1/calendar')));
    expect(prefs.getKeys(), isNot(contains(biometricUserKey)));
    expect(prefs.getString('access_token'), 'token');
  });

  testWidgets('a partner who joined meanwhile is there on connecting',
      (tester) async {
    final container = await openAt(tester, '/',
        signedIn: true, biometrics: FakeBiometrics());
    expect(container.read(currentPartnerProvider), isNull);
    current = CoupleWithUser(
      couple: couple.couple,
      user: couple.user,
      partner: OurUser(id: 2, name: 'Ben', role: 'partner'),
    );
    realtime.open();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 400));
    }
    expect(container.read(currentPartnerProvider)?.name, 'Ben');
    expect(find.byType(HomeShell), findsOneWidget);
  });

  testWidgets('another theme changes what is open, which keeps its state',
      (tester) async {
    addTearDown(() => NeuColors.isLight = false);
    final container =
        await openAt(tester, '/', signedIn: true, biometrics: FakeBiometrics());
    final shell = tester.state(find.byType(HomeShell));
    Color title() => tester
        .widget<Text>(find
            .descendant(
                of: find.byType(TodayScreen), matching: find.text('Today'))
            .first)
        .style!
        .color!;
    final before = title();
    await container.read(themeChoiceProvider.notifier).set(ThemeChoice.light);
    await tester.pump();
    expect(title(), isNot(before));
    expect(Theme.of(tester.element(find.byType(HomeShell))).brightness,
        Brightness.light);
    expect(tester.state(find.byType(HomeShell)), same(shell));

    await container.read(themeChoiceProvider.notifier).set(ThemeChoice.device);
    expect(NeuColors.isLight, isTrue);
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pump();
    expect(title(), before);
    await tester.pump(const Duration(seconds: 2));
  });

  testWidgets('a short message leaves the tabs free', (tester) async {
    await openAt(tester, '/', signedIn: true, biometrics: FakeBiometrics());
    Future<Rect> message() async {
      ScaffoldMessenger.of(tester.element(find.byType(GlassNavBar)))
          .showSnackBar(const SnackBar(content: Text('Hello')));
      await tester.pumpAndSettle();
      final place = tester.getRect(find
          .ancestor(of: find.text('Hello'), matching: find.byType(Material))
          .first);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      return place;
    }

    expect((await message()).width, 440);
    tester.view.physicalSize = const Size(390, 800);
    await tester.pumpAndSettle();
    final place = await message();
    expect(place.bottom,
        lessThan(tester.getTopLeft(find.byType(GlassNavBar)).dy));
    expect(place.width, greaterThan(340));
  });

  testWidgets('a tapped notification does not throw a long entry away',
      (tester) async {
    final container = await openAt(tester, '/', signedIn: true);
    await enterPin(tester, '1234');
    container.read(appRouterProvider).push('/journal/new');
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Half a thought');
    container.read(reminderServiceProvider).onTap!('event-5');
    await tester.pumpAndSettle();
    expect(find.text('Half a thought'), findsOneWidget);
    expect(container.read(homeTabProvider), HomeTab.calendar);
  });

  group('after a while in the background', () {
    late DateTime now;

    Future<ProviderContainer> writeThenLeave(
        WidgetTester tester, Duration away,
        {Duration delay = defaultLockDelay, Biometrics? biometrics}) async {
      now = DateTime(2027);
      final container = await openAt(tester, '/',
          signedIn: true,
          lock: AppLock(now: () => now)..delay = delay,
          biometrics: biometrics);
      if (biometrics == null) await enterPin(tester, '1234');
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

    testWidgets('a fingerprint opens it again, also when it locks immediately',
        (tester) async {
      final finger = FakeBiometrics();
      await writeThenLeave(tester, const Duration(seconds: 1),
          delay: Duration.zero, biometrics: finger);
      // Once to open the app, and once to come back.
      expect(finger.asked, 2);
      expect(find.byType(PinLockScreen), findsNothing);
      expect(find.text('Half a thought'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
    });

    testWidgets('a quick look elsewhere does not lock', (tester) async {
      await writeThenLeave(tester, const Duration(seconds: 20));
      expect(find.byType(PinLockScreen), findsNothing);
      expect(find.text('Half a thought'), findsOneWidget);
    });
  });

  group('the lock', () {
    late DateTime now;
    late AppLock lock;

    setUp(() {
      now = DateTime(2027);
      lock = AppLock(now: () => now)
        ..passGate()
        ..unlock();
    });

    bool locksAfter(Duration away) {
      lock.hidden();
      now = now.add(away);
      return lock.shown();
    }

    for (final minutes in [1, 2, 5, 15]) {
      test('allows $minutes minutes when that was chosen', () {
        lock.delay = Duration(minutes: minutes);
        expect(locksAfter(lock.delay - const Duration(seconds: 1)), isFalse);
        expect(locksAfter(lock.delay), isTrue);
      });
    }

    test('allows nothing when it locks immediately', () {
      lock.delay = Duration.zero;
      expect(locksAfter(Duration.zero), isTrue);
    });

    test('allows for what the app itself asked the system, but not for long',
        () async {
      lock.delay = Duration.zero;
      await lock.errand(() async {
        expect(locksAfter(const Duration(seconds: 30)), isFalse);
      });
      await lock.errand(() async {
        expect(locksAfter(const Duration(minutes: 3)), isTrue);
      });
      lock.unlock();
      expect(locksAfter(const Duration(seconds: 30)), isTrue);
    });

    test('knows whether the PIN itself was entered', () {
      lock.signedOut();
      lock.unlock(byPin: false);
      expect(lock.pinEntered, isFalse);
      lock.unlock();
      lock.unlock(byPin: false);
      expect(lock.pinEntered, isTrue);
      lock.signedOut();
      expect(lock.pinEntered, isFalse);
    });

    test('takes the saved choice when the app starts', () async {
      SharedPreferences.setMockInitialValues({'lock_after_minutes': 15});
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final started = container.read(appLockProvider);
      expect(started.delay, defaultLockDelay);
      await Future<void>.delayed(Duration.zero);
      expect(started.delay, const Duration(minutes: 15));
    });
  });
}
