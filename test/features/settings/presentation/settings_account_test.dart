import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/auth_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/services/push_browser.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/features/auth/domain/models.dart';
import 'package:ourhub/features/settings/presentation/settings_screen.dart';

import '../../../support/chat_overrides.dart';

class _Server implements HttpClientAdapter {
  int status = 204;
  final requests = <String>[];
  Object? lastBody;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add('${options.method} ${options.path}');
    lastBody = options.data;
    return ResponseBody.fromString('', status);
  }

  @override
  void close({bool force = false}) {}
}

class _Push extends PushRemindersNotifier {
  _Push(super.browser, super.dio) {
    state = PushStatus.on;
  }
  bool disabled = false;

  @override
  Future<void> disable() async {
    disabled = true;
    throw Exception('server down');
  }
}

String _hash(String pin) => sha256.convert(utf8.encode(pin)).toString();

void main() {
  late _Server server;
  late _Push push;
  late ProviderContainer container;

  Future<void> pump(WidgetTester tester) async {
    server = _Server();
    SharedPreferences.setMockInitialValues(
        {'access_token': 'a', 'refresh_token': 'r', 'user_id': 7});
    tester.view.physicalSize = const Size(1080, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final dio = Dio()..httpClientAdapter = server;
    container = ProviderContainer(overrides: [
      ...chatOverrides(),
      apiClientProvider.overrideWithValue(dio),
      pushRemindersProvider.overrideWith(
          (ref) => push = _Push(ref.watch(pushBrowserProvider), dio)),
      coupleWithUserProvider.overrideWith((ref) async => CoupleWithUser(
            couple: Couple(
              id: 1,
              inviteCode: 'ABC123',
              accentColor: '#adc6ff',
              createdAt: DateTime.utc(2026),
            ),
            user: const OurUser(id: 7, name: 'Alicia', role: 'owner'),
            partner: const OurUser(id: 8, name: 'Bob', role: 'partner'),
          )),
    ]);
    addTearDown(container.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: SettingsScreen()),
    ));
    await tester.pumpAndSettle();
  }

  Future<void> changePin(
      WidgetTester tester, String current, String next, String repeat) async {
    await tester.tap(find.text('CHANGE'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Current PIN'), current);
    await tester.enterText(find.widgetWithText(TextField, 'New PIN'), next);
    await tester.enterText(
        find.widgetWithText(TextField, 'Repeat new PIN'), repeat);
    await tester.tap(find.text('Change PIN').last);
    await tester.pumpAndSettle();
  }

  testWidgets('changing the PIN sends both hashes', (tester) async {
    await pump(tester);
    await changePin(tester, '1234', '5678', '5678');
    expect(server.requests, ['PUT /couples/me/pin']);
    expect(server.lastBody,
        {'current_pin_hash': _hash('1234'), 'new_pin_hash': _hash('5678')});
    expect(find.text('PIN changed. Tell Bob the new one.'), findsOneWidget);
  });

  testWidgets('a wrong current PIN keeps the dialog open', (tester) async {
    await pump(tester);
    server.status = 403;
    await changePin(tester, '0000', '5678', '5678');
    expect(find.text('Incorrect PIN'), findsOneWidget);
    expect(find.text('Repeat new PIN'), findsOneWidget);
  });

  testWidgets('a new PIN must be four digits, entered twice', (tester) async {
    await pump(tester);
    await changePin(tester, '1234', '5678', '5679');
    expect(find.text("The new PINs don't match"), findsOneWidget);
    expect(server.requests, isEmpty);
  });

  testWidgets('no approval is claimed for a PIN change', (tester) async {
    await pump(tester);
    expect(find.textContaining('approval'), findsNothing);
  });

  testWidgets('logging out also stops browser reminders, even offline',
      (tester) async {
    await pump(tester);
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out').last);
    await tester.pumpAndSettle();
    expect(push.disabled, isTrue);
    expect(container.read(authStateProvider).isAuthenticated, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('refresh_token'), isNull);
  });

  testWidgets('a failed save is explained', (tester) async {
    await pump(tester);
    server.status = 500;
    await tester.tap(find.text('Edit').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Something went wrong. Try again.'), findsOneWidget);
  });
}
