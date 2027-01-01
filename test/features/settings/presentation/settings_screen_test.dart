import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/settings/presentation/edit_profile_sheet.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';

import '../../../support/account_app.dart';

void main() {
  late AccountServer server;

  setUpAll(loadInter);
  setUp(() => server = AccountServer());

  Future<AccountApp> open(WidgetTester tester,
          {Size size = const Size(360, 740), double textScale = 1}) =>
      pumpScreen(tester, const SettingsScreen(),
          server: server,
          size: size,
          textScale: textScale,
          biometrics: FakeBiometrics());

  testWidgets('shows both people with their colors, and no codes or roles',
      (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Alicia'), findsOneWidget);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.bySemanticsLabel('Red'), findsOneWidget);
    expect(find.bySemanticsLabel('Light blue'), findsOneWidget);
    for (final gone in ['#', 'owner', 'partner', 'XK7PQ2', 'Accent']) {
      expect(
          find.byWidgetPredicate((w) =>
              w is Text &&
              (w.data == gone || gone == '#' && (w.data ?? '').contains('#'))),
          findsNothing);
    }
    semantics.dispose();
  });

  testWidgets('who waits for their partner finds the invite code',
      (tester) async {
    server.answers['GET /couples/me'] = (200, coupleJson(partner: null));
    final app = await open(tester);
    expect(find.text('XK7PQ2'), findsOneWidget);
    await tapOn(tester, find.text('Share'));
    expect(app.shared.single.text, contains('XK7PQ2'));
    expect(find.textContaining('pairing'), findsNothing);
  });

  testWidgets('what was there stays while it is asked again', (tester) async {
    var answer = Completer<CoupleWithUser?>()
      ..complete(CoupleWithUser.fromJson(coupleJson()));
    final app = await pumpScreen(tester, const SettingsScreen(),
        server: server,
        overrides: [coupleWithUserProvider.overrideWith((_) => answer.future)]);
    answer = Completer();
    app.container.invalidate(coupleWithUserProvider);
    await tester.pump();
    expect(find.text('Alicia'), findsOneWidget);
    answer.complete(null);
    await tester.pumpAndSettle();
    expect(find.text('Create or join one'), findsOneWidget);
  });

  group('the profile', () {
    Future<void> edit(WidgetTester tester) async {
      await open(tester);
      await tapOn(tester, find.text('Edit'));
    }

    testWidgets('has named colors and marks the one of the partner',
        (tester) async {
      server.answers['PATCH /couples/me/profile'] = (200, coupleJson());
      final semantics = tester.ensureSemantics();
      await edit(tester);
      expect(
          tester
              .getSemantics(find.descendant(
                  of: find.byType(EditProfileSheet),
                  matching: find.bySemanticsLabel('Red')))
              .flagsCollection
              .isSelected
              .toString(),
          contains('True'));
      await tapOn(tester, find.bySemanticsLabel("Light blue, Bob's color"));
      await tester.enterText(find.byType(TextField), ' Ali ');
      await tester.pump();
      await tapOn(tester, find.text('Save'));
      expect(server.sent('PATCH /couples/me/profile'),
          {'name': 'Ali', 'favorite_color': '#80d8ff'});
      expect(find.byType(EditProfileSheet), findsNothing);
      semantics.dispose();
    });

    testWidgets('stays open with what was typed when it can\'t be saved',
        (tester) async {
      server.answers['PATCH /couples/me/profile'] = (500, null);
      await edit(tester);
      await tester.enterText(find.byType(TextField), 'Ali');
      await tester.pump();
      await tapOn(tester, find.text('Save'));
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(find.text('Ali'), findsOneWidget);
    });

    testWidgets('needs a name', (tester) async {
      await edit(tester);
      await tester.enterText(find.byType(TextField), '  ');
      await tester.pump();
      await tapOn(tester, find.text('Save'));
      expect(server.sent('PATCH /couples/me/profile'), isNull);
    });
  });

  testWidgets('everything fits a small phone with larger text',
      (tester) async {
    server.answers['GET /couples/me'] =
        (200, coupleJson(partner: null, hasRecoveryCode: false));
    await open(tester, size: const Size(320, 560), textScale: 1.3);
    await expectFits(tester);
    for (final row in [
      'Edit',
      'Change PIN',
      'Lock after',
      'Change password',
      'New recovery code',
      'Leave couple',
      'Delete account',
    ]) {
      await tapOn(tester, find.text(row).first);
      await expectFits(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }
  });

  testWidgets('everything is named and big enough', (tester) async {
    await open(tester, size: const Size(360, 2400));
    await expectAccessible(tester);
    await tapOn(tester, find.text('Edit'));
    await expectAccessible(tester);
  });

  testWidgets('a wide window keeps one column in the middle', (tester) async {
    await open(tester, size: const Size(1400, 900));
    final card = tester.getRect(find.byType(NeuCard).first);
    expect(card.width, lessThanOrEqualTo(680));
    expect(card.center.dx, 700);
  });
}
