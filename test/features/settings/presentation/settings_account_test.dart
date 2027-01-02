import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/auth_provider.dart';
import 'package:ourhub/core/services/push_browser.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/features/auth/data/biometrics.dart';
import 'package:ourhub/features/journal/data/chat_providers.dart';
import 'package:ourhub/features/settings/presentation/settings_category.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';
import 'package:ourhub/features/settings/presentation/widgets/settings_group.dart';
import 'package:ourhub/routing/app_lock.dart';

import '../../../support/account_app.dart';

class _Push extends PushRemindersNotifier {
  _Push(super.browser, super.dio) {
    state = PushStatus.on;
  }
  bool disabled = false;
  final loadedWith = <String?>[];

  @override
  Future<void> load() async => loadedWith
      .add((await SharedPreferences.getInstance()).getString('access_token'));

  @override
  Future<void> disable() async {
    disabled = true;
    throw Exception('server down');
  }
}

void main() {
  late AccountServer server;
  late _Push push;
  late FakeBiometrics finger;

  setUpAll(loadInter);
  setUp(() {
    server = AccountServer();
    finger = FakeBiometrics();
  });

  Future<AccountApp> open(WidgetTester tester,
          [SettingsCategory? category]) =>
      pumpScreen(
        tester,
        SettingsScreen(category: category),
        server: server,
        biometrics: finger,
        overrides: [
          pushRemindersProvider.overrideWith((ref) => push = _Push(
              ref.watch(pushBrowserProvider), ref.watch(apiClientProvider))),
        ],
      );

  Future<void> fill(WidgetTester tester, Map<String, String> values) async {
    for (final MapEntry(:key, :value) in values.entries) {
      await tester.enterText(find.widgetWithText(TextField, key), value);
    }
  }

  Finder button(String label) => find.widgetWithText(FilledButton, label);

  bool signedIn(AccountApp app) =>
      app.container.read(authStateProvider).isAuthenticated;

  group('the PIN', () {
    Future<void> change(WidgetTester tester, String repeat) async {
      await open(tester, SettingsCategory.security);
      await tapOn(tester, find.text('Change PIN'));
      await fill(tester, {
        'Current PIN': '1234',
        'New PIN': '5678',
        'Repeat new PIN': repeat,
      });
      await tapOn(tester, button('Save PIN'));
    }

    testWidgets('changes with both hashes', (tester) async {
      server.answers['PUT /couples/me/pin'] = (204, null);
      await change(tester, '5678');
      expect(server.sent('PUT /couples/me/pin'), {
        'current_pin_hash': pinHash('1234'),
        'new_pin_hash': pinHash('5678'),
      });
      expect(find.text('PIN changed. Tell Bob the new one.'), findsOneWidget);
    });

    testWidgets('stays when the current one is wrong', (tester) async {
      server.answers['PUT /couples/me/pin'] = (403, null);
      await change(tester, '5678');
      expect(find.text('Incorrect PIN'), findsOneWidget);
      expect(find.text('Repeat new PIN'), findsOneWidget);
    });

    testWidgets('must be entered twice', (tester) async {
      await change(tester, '5679');
      expect(find.text("The new PINs don't match."), findsOneWidget);
      expect(server.sent('PUT /couples/me/pin'), isNull);
    });

    testWidgets('can be replaced with the password', (tester) async {
      server.answers['PUT /couples/me/pin/reset'] = (204, null);
      await open(tester, SettingsCategory.security);
      await tapOn(tester, find.text('Change PIN'));
      await tapOn(tester, find.text('Forgot the PIN?'));
      await fill(tester, {
        'Your password': 'secret',
        'New PIN': '5678',
        'Repeat new PIN': '5678',
      });
      await tapOn(tester, button('Save PIN'));
      expect(server.sent('PUT /couples/me/pin/reset'),
          {'password': 'secret', 'new_pin_hash': pinHash('5678')});
    });
  });

  group('the password', () {
    Future<AccountApp> change(WidgetTester tester) async {
      final app = await open(tester, SettingsCategory.security);
      await tapOn(tester, find.text('Change password'));
      await fill(tester,
          {'Current password': 'secret', 'New password': 'long enough'});
      await tapOn(tester, button('Save'));
      return app;
    }

    testWidgets('changes, and this device and browser stay signed in',
        (tester) async {
      server.answers['PUT /auth/password'] =
          (200, session(code: 'ABCD-EFGH-JKLM-NPQR'));
      await change(tester);
      expect(server.sent('PUT /auth/password'),
          {'current_password': 'secret', 'new_password': 'long enough'});
      expect(find.text('Password changed.'), findsOneWidget);
      // Registered again, after the new tokens were kept.
      expect(push.loadedWith, ['new']);
      expect(find.text('ABCD-EFGH-JKLM-NPQR'), findsOneWidget);
    });

    testWidgets('that is wrong does not sign anyone out', (tester) async {
      server.answers['PUT /auth/password'] =
          (403, {'detail': 'Wrong password'});
      final app = await change(tester);
      expect(find.text('Wrong password'), findsOneWidget);
      expect(signedIn(app), isTrue);
      expect(push.loadedWith, isEmpty);
    });
  });

  group('the recovery code', () {
    testWidgets('is missing for older accounts, which can get one',
        (tester) async {
      server
        ..answers['GET /couples/me'] =
            (200, coupleJson(hasRecoveryCode: false))
        ..answers['POST /auth/recovery-code'] =
            (200, {'recovery_code': 'ABCD-EFGH-JKLM-NPQR'});
      await open(tester);
      expect(find.textContaining('You have no recovery code yet'),
          findsOneWidget);
      await tapOn(tester, find.text('Get a recovery code'));
      await fill(tester, {'Your password': 'secret'});
      server.answers['GET /couples/me'] = (200, coupleJson());
      await tapOn(tester, button('Show code'));
      expect(server.sent('POST /auth/recovery-code'), {'password': 'secret'});
      expect(find.text('ABCD-EFGH-JKLM-NPQR'), findsOneWidget);

      await tapOn(tester, find.text("I've saved it"));
      await tapOn(tester, find.text('Continue'));
      expect(find.text('Settings'), findsOneWidget);
      expect(find.textContaining('You have no recovery code yet'),
          findsNothing);
    });

    testWidgets('is not called missing by a server that doesn\'t know them',
        (tester) async {
      server.answers['GET /couples/me'] =
          (200, coupleJson(hasRecoveryCode: null));
      await open(tester);
      expect(find.textContaining('You have no recovery code yet'),
          findsNothing);
    });
  });

  group('a fingerprint or face', () {
    Finder row() =>
        find.widgetWithText(SwitchRow, 'Unlock with fingerprint or face');
    bool isOn(WidgetTester tester) => tester.widget<SwitchRow>(row()).value;

    testWidgets('is turned on only by passing, after the PIN', (tester) async {
      final app = await open(tester, SettingsCategory.security);
      await tapOn(tester, row());
      expect(finger.asked, 0);
      expect(find.textContaining('with your PIN once'), findsOneWidget);

      app.container.read(appLockProvider).unlock();
      finger.result = BiometricResult.dismissed;
      await tapOn(tester, row());
      expect(isOn(tester), isFalse);

      finger.result = BiometricResult.passed;
      await tapOn(tester, row());
      expect(isOn(tester), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt(biometricUserKey), 7);

      await tapOn(tester, row());
      expect(isOn(tester), isFalse);
      expect(prefs.getInt(biometricUserKey), isNull);
    });

    testWidgets('is hidden where there is none', (tester) async {
      finger = FakeBiometrics(present: false);
      await open(tester, SettingsCategory.security);
      expect(row(), findsNothing);
    });
  });

  testWidgets('the time until it locks can be chosen and is kept',
      (tester) async {
    final app = await open(tester, SettingsCategory.security);
    expect(find.text('2 minutes'), findsOneWidget);
    await tapOn(tester, find.text('Lock after'));
    await tapOn(tester, find.text('Immediately'));
    expect(app.container.read(appLockProvider).delay, Duration.zero);
    expect(find.text('Immediately'), findsOneWidget);
    expect(
        (await SharedPreferences.getInstance()).getInt('lock_after_minutes'),
        0);
  });

  testWidgets('the data is handed over as a file', (tester) async {
    server.answers['GET /auth/export'] = (200, {
      'notes': [
        {'title': 'Lagos'}
      ]
    });
    final app = await open(tester, SettingsCategory.account);
    await tapOn(tester, find.text('Download your data'));
    final shared = app.shared.single;
    expect(shared.fileNameOverrides, ['twofold-data.json']);
    final text = await tester
        .runAsync(() => shared.files!.single.readAsString());
    expect(jsonDecode(text!), {
      'notes': [
        {'title': 'Lagos'}
      ]
    });
  });

  testWidgets('logging out also stops browser reminders, even offline',
      (tester) async {
    final app = await open(tester);
    await app.container.read(biometricUnlockProvider.notifier).set(true);
    await tapOn(tester, find.text('Log out'));
    await tapOn(tester, button('Log out'));
    expect(push.disabled, isTrue);
    expect(signedIn(app), isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('refresh_token'), isNull);
    expect(prefs.getInt(biometricUserKey), isNull);
  });

  testWidgets('logging out warns about messages that were not sent',
      (tester) async {
    final app = await open(tester);
    await app.container.read(chatSyncProvider.future);
    final store = app.container.read(chatStoreProvider);
    for (final id in ['one', 'two']) {
      await store.addDraft({
        'client_id': id,
        'author_id': 7,
        'created_at': '2027-01-01T00:00:00Z',
        'content': id,
      }, const {});
    }
    await tapOn(tester, find.text('Log out'));
    expect(
        find.textContaining(
            '2 messages have not been sent yet and will be lost.'),
        findsOneWidget);
    await tapOn(tester, find.text('Cancel'));
    expect(signedIn(app), isTrue);
    expect(await store.unsentCount(), 2);
  });

  testWidgets('leaving says what stays, and forgets it here', (tester) async {
    server.answers['DELETE /couples/me'] = (204, null);
    final app = await open(tester, SettingsCategory.account);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('saved:7/calendar', '{}');
    app.container.read(appLockProvider).unlock();
    await tapOn(tester, find.text('Leave couple'));
    expect(find.textContaining('stays with Bob'), findsOneWidget);
    await tapOn(tester, button('Leave'));
    expect(server.calls, contains('DELETE /couples/me'));
    expect(prefs.getString('saved:7/calendar'), isNull);
    expect(app.container.read(appLockProvider).isUnlocked, isFalse);
    expect(signedIn(app), isTrue);
  });

  group('deleting the account', () {
    Future<AccountApp> delete(WidgetTester tester) async {
      final app = await open(tester, SettingsCategory.account);
      await tapOn(tester, find.text('Delete account'));
      expect(find.textContaining('“Deleted user”'), findsOneWidget);
      await fill(tester, {'Your password': 'secret'});
      await tapOn(tester, button('Delete account'));
      return app;
    }

    testWidgets('takes the password and signs out', (tester) async {
      server.answers['POST /auth/delete'] = (204, null);
      final app = await delete(tester);
      expect(server.sent('POST /auth/delete'), {'password': 'secret'});
      expect(signedIn(app), isFalse);
      expect(push.disabled, isTrue);
    });

    testWidgets('does nothing with a wrong one', (tester) async {
      server.answers['POST /auth/delete'] =
          (403, {'detail': 'Wrong password'});
      final app = await delete(tester);
      expect(find.text('Wrong password'), findsOneWidget);
      expect(signedIn(app), isTrue);
    });

    testWidgets('says that everything goes when nobody else is there',
        (tester) async {
      server.answers['GET /couples/me'] = (200, coupleJson(partner: null));
      await open(tester, SettingsCategory.account);
      await tapOn(tester, find.text('Delete account'));
      expect(
          find.text(
              'Your account and everything you wrote are deleted for good.'),
          findsOneWidget);
    });
  });
}
