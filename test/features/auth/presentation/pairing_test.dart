import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/auth_provider.dart';
import 'package:ourhub/features/auth/presentation/create_couple_screen.dart';
import 'package:ourhub/features/auth/presentation/join_couple_screen.dart';
import 'package:ourhub/features/auth/presentation/pairing_screen.dart';

import '../../../support/account_app.dart';

void main() {
  late AccountServer server;

  setUpAll(loadInter);
  setUp(() {
    final couple = coupleJson(partner: null)['couple'];
    server = AccountServer()
      ..answers['POST /couples'] = (201, couple)
      ..answers['POST /couples/join'] = (200, couple);
  });

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> tap(WidgetTester tester, String text) =>
      tapOn(tester, find.text(text).last);

  Future<void> create(WidgetTester tester) async {
    await tester.enterText(field('Your name'), ' Alicia ');
    await tester.enterText(field('Choose a 4-digit PIN'), '1234');
    await tap(tester, 'Create couple');
  }

  testWidgets('who creates a couple gets the code to send, then enters the PIN',
      (tester) async {
    final app =
        await pumpScreen(tester, const CreateCoupleScreen(), server: server);
    expect(find.textContaining('you both use the same one'), findsOneWidget);
    await create(tester);

    final sent = server.sent('POST /couples') as Map;
    expect(sent['name'], 'Alicia');
    expect(sent['pin_hash'], pinHash('1234'));
    expect(sent['accent_color'], '#adc6ff');

    expect(find.text('Invite your partner'), findsOneWidget);
    expect(find.text('XK7PQ2'), findsOneWidget);
    await tap(tester, 'Share');
    expect(app.shared.single.text, contains('XK7PQ2'));
    expect(app.shared.single.text, isNot(contains('1234')));
    await tap(tester, 'Continue');
    expect(app.location, '/pin-lock');
  });

  testWidgets('a browser that cannot share copies the code', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    await pumpScreen(tester, const CreateCoupleScreen(),
        server: server, canShare: false);
    await create(tester);
    await tap(tester, 'Share');
    expect(copied, 'XK7PQ2');
    expect(find.text('Invite code copied'), findsOneWidget);
  });

  testWidgets('a code may be typed in small letters and with spaces',
      (tester) async {
    final app =
        await pumpScreen(tester, const JoinCoupleScreen(), server: server);
    await tester.enterText(field('Your name'), 'Bob');
    await tester.enterText(field('Invite code'), ' xk7 pq2 ');
    await tap(tester, 'Join');
    expect(server.sent('POST /couples/join'),
        {'invite_code': 'XK7PQ2', 'name': 'Bob'});
    expect(app.location, '/pin-lock');
  });

  testWidgets('an unknown code is explained', (tester) async {
    server.answers['POST /couples/join'] =
        (404, {'detail': 'Invalid invite code'});
    await pumpScreen(tester, const JoinCoupleScreen(), server: server);
    await tester.enterText(field('Your name'), 'Bob');
    await tester.enterText(field('Invite code'), 'xk7');
    await tap(tester, 'Join');
    expect(find.text('An invite code has 6 letters and digits.'),
        findsOneWidget);
    await tester.enterText(field('Invite code'), 'AAAAAA');
    await tap(tester, 'Join');
    expect(
        find.text('No couple has this invite code. Check it with your partner.'),
        findsOneWidget);
  });

  testWidgets('someone with the wrong account can log out', (tester) async {
    final app = await pumpScreen(tester, const PairingScreen(), server: server);
    await tap(tester, 'Log out');
    await tap(tester, 'Log out');
    expect(app.container.read(authStateProvider).isAuthenticated, isFalse);
  });

  for (final (name, screen) in const [
    ('pairing', PairingScreen()),
    ('creating', CreateCoupleScreen()),
    ('joining', JoinCoupleScreen()),
  ]) {
    testWidgets('$name fits a small phone and is named', (tester) async {
      await pumpScreen(tester, screen,
          server: server, size: const Size(320, 480), textScale: 1.3);
      await expectFits(tester);
      await pumpScreen(tester, screen, server: server);
      await expectAccessible(tester);
    });
  }

  testWidgets('the invite code fits a small phone', (tester) async {
    await pumpScreen(tester, const CreateCoupleScreen(),
        server: server, size: const Size(320, 480), textScale: 1.3);
    await create(tester);
    await expectFits(tester);
  });
}
