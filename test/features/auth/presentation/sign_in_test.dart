import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/features/auth/presentation/auth_gate.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/neu_button.dart';

import '../../../support/account_app.dart';

const _code = 'ABCD-EFGH-JKLM-NPQR';

void main() {
  late AccountServer server;

  setUpAll(loadInter);
  setUp(() => server = AccountServer());

  Future<AccountApp> open(WidgetTester tester,
          {Size size = const Size(360, 740), double textScale = 1}) =>
      pumpScreen(tester, const AuthGate(),
          server: server, saved: {}, size: size, textScale: textScale);

  Finder field(String label) => find.widgetWithText(TextField, label);

  Future<void> fill(WidgetTester tester, Map<String, String> values) async {
    for (final MapEntry(:key, :value) in values.entries) {
      await tester.enterText(field(key), value);
    }
  }

  Future<void> tap(WidgetTester tester, String text) =>
      tapOn(tester, find.text(text).last);

  Future<void> expectCodeThenOn(WidgetTester tester, AccountApp app) async {
    expect(find.text('Keep this code'), findsOneWidget);
    expect(find.text(_code), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tap(tester, 'Continue');
    expect(find.text('Keep this code'), findsOneWidget);

    await tap(tester, "I've saved it");
    await tap(tester, 'Continue');
    expect(app.location, '/pin-lock');
  }

  testWidgets('signing up shows the recovery code before anything else',
      (tester) async {
    server.answers['POST /auth/register'] = (201, session(code: _code));
    final app = await open(tester);
    await tap(tester, "I'm new here");
    await fill(
        tester, {'Email': ' ana@example.com ', 'Password': 'long enough'});
    await tap(tester, 'Create account');

    expect(server.sent('POST /auth/register'),
        {'email': 'ana@example.com', 'password': 'long enough'});
    await expectCodeThenOn(tester, app);
  });

  testWidgets('a code or password is never kept on the device',
      (tester) async {
    server.answers['POST /auth/register'] = (201, session(code: _code));
    await open(tester);
    await tap(tester, "I'm new here");
    await fill(tester, {'Email': 'ana@example.com', 'Password': 'long enough'});
    await tap(tester, 'Create account');
    final prefs = await SharedPreferences.getInstance();
    final kept = [for (final key in prefs.getKeys()) '${prefs.get(key)}'];
    expect(kept.join(), isNot(contains('ABCD')));
    expect(kept.join(), isNot(contains('long enough')));
    expect(prefs.getString('access_token'), 'new');
  });

  testWidgets('the recovery code can be copied and shared', (tester) async {
    server.answers['POST /auth/register'] = (201, session(code: _code));
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map)['text'] as String;
      }
      return null;
    });
    final app = await open(tester);
    await tap(tester, "I'm new here");
    await fill(tester, {'Email': 'ana@example.com', 'Password': 'long enough'});
    await tap(tester, 'Create account');
    await tap(tester, 'Share');
    expect(app.shared.single.text, contains(_code));
    await tap(tester, 'Copy');
    expect(copied, _code);
    expect(find.text('Recovery code copied'), findsOneWidget);
  });

  testWidgets('an older server without codes signs up as before',
      (tester) async {
    server.answers['POST /auth/register'] = (201, session());
    final app = await open(tester);
    await tap(tester, "I'm new here");
    await fill(tester, {'Email': 'ana@example.com', 'Password': 'long enough'});
    await tap(tester, 'Create account');
    expect(app.location, '/pin-lock');
  });

  testWidgets('a forgotten password is replaced with the recovery code',
      (tester) async {
    server.answers['POST /auth/reset'] = (200, session(code: _code));
    final app = await open(tester);
    await fill(tester, {'Email': 'ana@example.com'});
    await tap(tester, 'Forgot password?');
    expect(find.text('ana@example.com'), findsOneWidget);
    await fill(tester, {
      'Recovery code': 'old1-old2-old3-old4',
      'New password': 'long enough',
    });
    await tap(tester, 'Save and sign in');
    expect(server.sent('POST /auth/reset'), {
      'email': 'ana@example.com',
      'recovery_code': 'old1-old2-old3-old4',
      'new_password': 'long enough',
    });
    await expectCodeThenOn(tester, app);
  });

  testWidgets('a wrong recovery code is explained and nothing is lost',
      (tester) async {
    server.answers['POST /auth/reset'] =
        (400, {'detail': "That email and recovery code don't match."});
    await open(tester);
    await tap(tester, 'Forgot password?');
    await fill(tester, {
      'Email': 'ana@example.com',
      'Recovery code': 'nope',
      'New password': 'long enough',
    });
    await tap(tester, 'Save and sign in');
    expect(find.text("That email and recovery code don't match."),
        findsOneWidget);
    expect(find.text('nope'), findsOneWidget);
  });

  testWidgets('a wrong password is said aloud without moving anything',
      (tester) async {
    server.answers['POST /auth/login'] =
        (401, {'detail': 'Invalid credentials'});
    await open(tester);
    await fill(tester, {'Email': 'ana@example.com', 'Password': 'x'});
    final before = tester.getRect(find.byType(MainButton));
    final semantics = tester.ensureSemantics();
    await tap(tester, 'Sign in');
    final error = find.text("That email and password don't match.");
    expect(tester.getSemantics(error).flagsCollection.isLiveRegion, isTrue);
    expect(tester.widget<Text>(error).style?.color, NeuColors.error);
    expect(tester.getRect(find.byType(MainButton)), before);
    semantics.dispose();
  });

  testWidgets('the keyboard goes from field to field and sends the form',
      (tester) async {
    server.answers['POST /auth/login'] = (200, session());
    final app = await open(tester);
    await tester.showKeyboard(field('Email'));
    tester.testTextInput.enterText('ana@example.com');
    await tester.testTextInput.receiveAction(TextInputAction.next);
    await tester.pump();
    tester.testTextInput.enterText('secret');
    expect(
        tester.widget<TextField>(field('Password')).controller?.text, 'secret');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(app.location, '/pin-lock');
  });

  testWidgets('the password can be shown, and managers know both fields',
      (tester) async {
    await open(tester);
    TextField password() => tester.widget<TextField>(field('Password'));
    expect(password().obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(password().obscureText, isFalse);
    expect(find.byTooltip('Hide password'), findsOneWidget);

    expect(password().autofillHints, [AutofillHints.password]);
    expect(tester.widget<TextField>(field('Email')).autofillHints,
        [AutofillHints.email]);
    expect(find.byType(AutofillGroup), findsOneWidget);
    await tap(tester, "I'm new here");
    expect(password().autofillHints, [AutofillHints.newPassword]);
  });

  testWidgets('everything fits a small phone with larger text and is named',
      (tester) async {
    server.answers['POST /auth/register'] = (201, session(code: _code));
    await open(tester, size: const Size(320, 480), textScale: 1.3);
    await expectFits(tester);
    await tap(tester, 'Forgot password?');
    await expectFits(tester);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, "I'm new here");
    await expectFits(tester);
    await fill(tester, {'Email': 'ana@example.com', 'Password': 'long enough'});
    await tap(tester, 'Create account');
    await expectFits(tester);
  });

  testWidgets('targets are big enough', (tester) async {
    server.answers['POST /auth/register'] = (201, session(code: _code));
    await open(tester);
    await expectAccessible(tester);
    await tap(tester, "I'm new here");
    await fill(tester, {'Email': 'ana@example.com', 'Password': 'long enough'});
    await tap(tester, 'Create account');
    await expectAccessible(tester);
  });
}
