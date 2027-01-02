import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/settings/presentation/edit_profile_sheet.dart';
import 'package:ourhub/features/settings/presentation/settings_category.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';
import 'package:ourhub/shared/theme/theme_choice.dart';
import 'package:ourhub/shared/widgets/neu_card.dart';

import '../../../support/account_app.dart';

void main() {
  late AccountServer server;

  setUpAll(loadInter);
  setUp(() => server = AccountServer());

  Future<AccountApp> open(WidgetTester tester,
          {SettingsCategory? category,
          Size size = const Size(360, 740),
          double textScale = 1}) =>
      pumpScreen(tester, SettingsScreen(category: category),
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
    expect(find.bySemanticsLabel('Alicia\nRed'), findsOneWidget);
    expect(find.bySemanticsLabel('Bob\nLight blue'), findsOneWidget);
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
      await tester.enterText(find.byType(TextField).first, ' Ali ');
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
      await tester.enterText(find.byType(TextField).first, 'Ali');
      await tester.pump();
      await tapOn(tester, find.text('Save'));
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(find.text('Ali'), findsOneWidget);
    });

    testWidgets('needs a name', (tester) async {
      await edit(tester);
      await tester.enterText(find.byType(TextField).first, '  ');
      await tester.pump();
      await tapOn(tester, find.text('Save'));
      expect(server.sent('PATCH /couples/me/profile'), isNull);
    });
  });

  const gallery = {
    'current_id': 1,
    'every': 'daily',
    'changes': <String>[],
    'pictures': [
      {
        'id': 1,
        'ref': 'builtin:dusk',
        'added_by': null,
        'dim': 20,
        'min_dim': 40,
        'min_dim_light': 40,
        'focus_x': 0,
        'focus_y': 0,
      },
    ],
  };

  testWidgets('each category says how it is set, and opens its own page',
      (tester) async {
    server.answers['GET /wallpapers'] = (200, gallery);
    await open(tester);
    expect(find.text('Wallpaper changes daily'), findsOneWidget);
    expect(find.text('PIN, password, recovery code'), findsOneWidget);
    expect(find.text('Change PIN'), findsNothing);
    expect(find.text('Delete account'), findsNothing);
    await tapOn(tester, find.text('Security'));
    expect(find.text('at /settings/security'), findsOneWidget);
  });

  testWidgets('a category opened by its address leads back to the menu',
      (tester) async {
    await open(tester, category: SettingsCategory.security);
    expect(find.text('Security'), findsOneWidget);
    expect(find.text('Alicia'), findsNothing);
    await tapOn(tester, find.byType(BackButton));
    expect(find.text('at /settings'), findsOneWidget);
  });

  test('an address that names no category is the menu', () {
    expect(SettingsCategory.named('security'), SettingsCategory.security);
    expect(SettingsCategory.named('nothing'), isNull);
  });

  testWidgets('light or dark is kept on this device', (tester) async {
    final app = await open(tester, category: SettingsCategory.theme);
    expect(app.container.read(themeChoiceProvider), ThemeChoice.dark);
    await tapOn(tester, find.text('Light'));
    expect(app.container.read(themeChoiceProvider), ThemeChoice.light);
    expect(await ThemeChoiceNotifier.saved(), ThemeChoice.light);
  });

  testWidgets('everything fits a small phone with larger text',
      (tester) async {
    server.answers['GET /couples/me'] =
        (200, coupleJson(partner: null, hasRecoveryCode: false));
    const rows = {
      null: ['Edit'],
      SettingsCategory.theme: <String>[],
      SettingsCategory.notifications: <String>[],
      SettingsCategory.security: [
        'Change PIN',
        'Lock after',
        'Change password',
        'New recovery code',
      ],
      SettingsCategory.account: ['Leave couple', 'Delete account'],
    };
    for (final MapEntry(key: category, value: names) in rows.entries) {
      await open(tester,
          category: category, size: const Size(320, 560), textScale: 1.3);
      await expectFits(tester);
      for (final row in names) {
        await tapOn(tester, find.text(row).first);
        await expectFits(tester);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('everything is named and big enough', (tester) async {
    for (final category in [null, ...SettingsCategory.values]) {
      await open(tester, category: category, size: const Size(360, 2400));
      await expectAccessible(tester);
      await tester.pumpWidget(const SizedBox());
    }
    await open(tester);
    await tapOn(tester, find.text('Edit'));
    await expectAccessible(tester);
  });

  testWidgets('a wide window shows the menu beside the chosen category',
      (tester) async {
    await open(tester,
        category: SettingsCategory.security, size: const Size(1400, 900));
    expect(find.text('Settings'), findsOneWidget);
    final menu = tester.getRect(find.byType(NeuCard).first);
    final page = tester.getRect(find.text('Change PIN'));
    expect(page.left, greaterThan(menu.right));
    await tapOn(tester, find.text('Account'));
    expect(find.text('at /settings/account'), findsOneWidget);
  });

  testWidgets('a wide window starts with the first category', (tester) async {
    await open(tester, size: const Size(1400, 900));
    expect(find.text('Only on this device'), findsOneWidget);
  });
}
