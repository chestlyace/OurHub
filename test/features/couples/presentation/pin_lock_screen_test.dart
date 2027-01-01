import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/data/biometrics.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/couples/presentation/pin_lock_screen.dart';
import 'package:ourhub/features/couples/presentation/pin_pad.dart';
import 'package:ourhub/routing/app_lock.dart';

import '../../../support/account_app.dart';

const _verify = 'POST /couples/me/pin/verify';
const _signedIn = {'access_token': 'a', 'refresh_token': 'r', 'user_id': 7};

void main() {
  late AccountServer server;
  late List<Object?> felt;

  setUpAll(loadInter);
  setUp(() {
    server = AccountServer()..answers[_verify] = (204, null);
    felt = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'HapticFeedback.vibrate') felt.add(call.arguments);
      return null;
    });
  });

  Future<AccountApp> open(
    WidgetTester tester, {
    Size size = const Size(360, 740),
    double textScale = 1,
    bool still = false,
    FakeBiometrics? biometrics,
    Map<String, Object> saved = _signedIn,
  }) =>
      pumpScreen(tester, const PinLockScreen(),
          server: server,
          size: size,
          textScale: textScale,
          still: still,
          biometrics: biometrics,
          saved: saved);

  Future<void> enter(WidgetTester tester, String pin) async {
    for (final digit in pin.split('')) {
      await tester.tap(find.text(digit));
      await tester.pump();
    }
  }

  testWidgets('waits for the couple before it asks', (tester) async {
    final couple = Completer<CoupleWithUser?>();
    SharedPreferences.setMockInitialValues({});
    final opening = pumpScreen(tester, const PinLockScreen(),
        server: server,
        overrides: [
          coupleWithUserProvider.overrideWith((ref) => couple.future)
        ]);
    couple.complete(CoupleWithUser.fromJson(coupleJson()));
    await opening;
    expect(find.text('Enter your shared PIN'), findsOneWidget);
  });

  testWidgets('counts the digits aloud and never shows them', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    await enter(tester, '12');
    expect(find.bySemanticsLabel('2 of 4'), findsOneWidget);
    expect(
        tester
            .getSemantics(find.bySemanticsLabel('2 of 4'))
            .flagsCollection
            .isLiveRegion,
        isTrue);
    expect(find.text('12'), findsNothing);
    await tester.tap(find.bySemanticsLabel('Delete'));
    await tester.pump();
    expect(find.bySemanticsLabel('1 of 4'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('a wrong PIN shakes once, is felt and moves nothing else',
      (tester) async {
    server.answers[_verify] = (403, {'detail': 'Wrong PIN'});
    await open(tester);
    final key = tester.getRect(find.text('5'));
    final dots = tester.getCenter(find.byType(PinDots));
    await enter(tester, '9999');
    final seen = <double>{};
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      seen.add(tester.getCenter(find.byType(PinDots)).dx);
    }
    expect(seen.length, greaterThan(3));
    await tester.pumpAndSettle();
    expect(tester.getCenter(find.byType(PinDots)), dots);
    expect(find.text('Incorrect PIN'), findsOneWidget);
    expect(tester.getRect(find.text('5')), key);
    expect(felt, ['HapticFeedbackType.heavyImpact']);
  });

  testWidgets('with less motion nothing shakes', (tester) async {
    server.answers[_verify] = (403, null);
    await open(tester, still: true);
    final dots = tester.getCenter(find.byType(PinDots));
    await enter(tester, '9999');
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      expect(tester.getCenter(find.byType(PinDots)), dots);
    }
    expect(find.text('Incorrect PIN'), findsOneWidget);
  });

  testWidgets('a lost connection is not called a wrong PIN', (tester) async {
    await open(tester);
    server.offline = true;
    await enter(tester, '1234');
    await tester.pumpAndSettle();
    expect(find.textContaining("Can't reach Twofold"), findsOneWidget);
    expect(felt, isEmpty);
  });

  testWidgets('the keys of a keyboard work', (tester) async {
    final app = await open(tester);
    final semantics = tester.ensureSemantics();
    for (final key in [
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit9,
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.numpad2,
    ]) {
      await tester.sendKeyEvent(key,
          character: key == LogicalKeyboardKey.numpad2 ? '2' : null);
      await tester.pump();
    }
    expect(find.bySemanticsLabel('2 of 4'), findsOneWidget);
    semantics.dispose();
    await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
    await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
    await tester.pumpAndSettle();
    expect(server.sent(_verify), {'pin_hash': pinHash('1234')});
    expect(app.location, '/home');
  });

  group('whoever joined', () {
    testWidgets('is told whom to ask', (tester) async {
      server.answers['GET /couples/me'] = (200, coupleJson(role: 'partner'));
      await open(tester);
      expect(find.text('Ask Bob for the PIN you share.'), findsOneWidget);
    });

    testWidgets('but not once they know the PIN', (tester) async {
      server.answers['GET /couples/me'] = (200, coupleJson(role: 'partner'));
      await open(tester, saved: {..._signedIn, 'offline_pin': '{"user":7}'});
      expect(find.textContaining('Ask Bob'), findsNothing);
    });

    testWidgets('but not whoever chose it', (tester) async {
      await open(tester);
      expect(find.textContaining('Ask Bob'), findsNothing);
    });
  });

  group('a forgotten PIN', () {
    Future<void> reset(WidgetTester tester) async {
      await tester.tap(find.text('Forgot the PIN?'));
      await tester.pumpAndSettle();
      for (final (label, text) in [
        ('Your password', 'secret'),
        ('New PIN', '5678'),
        ('Repeat new PIN', '5678'),
      ]) {
        await tester.enterText(find.widgetWithText(TextField, label), text);
      }
      await tester.tap(find.text('Save PIN'));
      await tester.pumpAndSettle();
    }

    testWidgets('is replaced with the password, and opens the app',
        (tester) async {
      server.answers['PUT /couples/me/pin/reset'] = (204, null);
      final app = await open(tester);
      await reset(tester);
      expect(server.sent('PUT /couples/me/pin/reset'),
          {'password': 'secret', 'new_pin_hash': pinHash('5678')});
      expect(app.location, '/home');
      expect(app.container.read(appLockProvider).pinEntered, isTrue);
      expect(
          (await SharedPreferences.getInstance()).getString('offline_pin'),
          isNotNull);
    });

    testWidgets('stays when the password is wrong', (tester) async {
      server.answers['PUT /couples/me/pin/reset'] =
          (403, {'detail': 'Wrong password'});
      final app = await open(tester);
      await reset(tester);
      expect(find.text('Wrong password'), findsOneWidget);
      expect(app.location, '/');
      expect(app.container.read(appLockProvider).isUnlocked, isFalse);
    });
  });

  group('a fingerprint or face', () {
    const turnedOn = {..._signedIn, biometricUserKey: 7};

    testWidgets('opens the app when it is turned on', (tester) async {
      final finger = FakeBiometrics();
      final app = await open(tester, biometrics: finger, saved: turnedOn);
      expect(finger.asked, 1);
      expect(app.location, '/home');
      expect(app.container.read(appLockProvider).pinEntered, isFalse);
      expect(server.sent(_verify), isNull);
    });

    testWidgets('is asked for once, then by button, and the PIN still works',
        (tester) async {
      final finger = FakeBiometrics()..result = BiometricResult.dismissed;
      final app = await open(tester, biometrics: finger, saved: turnedOn);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(finger.asked, 1);

      finger.result = BiometricResult.unavailable;
      await tester.tap(find.byIcon(Icons.fingerprint));
      await tester.pumpAndSettle();
      expect(finger.asked, 2);
      expect(find.text("That didn't work. Enter your PIN."), findsOneWidget);

      await enter(tester, '1234');
      await tester.pumpAndSettle();
      expect(app.location, '/home');
    });

    testWidgets('waits until the app is in front', (tester) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      final finger = FakeBiometrics()..result = BiometricResult.dismissed;
      await open(tester, biometrics: finger, saved: turnedOn);
      expect(finger.asked, 0);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(finger.asked, 1);
    });

    for (final (name, saved) in const [
      ('of somebody else', {..._signedIn, biometricUserKey: 8}),
      ('that is turned off', _signedIn),
    ]) {
      testWidgets('$name opens nothing', (tester) async {
        final finger = FakeBiometrics();
        final app = await open(tester, biometrics: finger, saved: saved);
        expect(finger.asked, 0);
        expect(find.byIcon(Icons.fingerprint), findsNothing);
        expect(app.location, '/');
      });
    }
  });

  for (final (size, scale) in const [
    (Size(320, 560), 1.0),
    (Size(320, 560), 1.3),
    (Size(640, 320), 1.3),
    (Size(1400, 900), 1.0),
  ]) {
    testWidgets('fits $size at $scale', (tester) async {
      server.answers['GET /couples/me'] = (200, coupleJson(role: 'partner'));
      await open(tester,
          size: size,
          textScale: scale,
          biometrics: FakeBiometrics()..result = BiometricResult.dismissed,
          saved: {..._signedIn, biometricUserKey: 7});
      await expectFits(tester);
      final key = tester.getSize(find
          .ancestor(of: find.text('5'), matching: find.byType(Container))
          .first);
      expect(key.width, greaterThanOrEqualTo(64));
      if (scale == 1) {
        final delete = find.byIcon(Icons.backspace_outlined);
        expect(tester.getBottomLeft(delete).dy, lessThan(size.height));
      }
    });
  }

  testWidgets('every key is named and big enough', (tester) async {
    await open(tester,
        biometrics: FakeBiometrics()..result = BiometricResult.dismissed,
        saved: {..._signedIn, biometricUserKey: 7});
    await expectAccessible(tester);
  });
}
