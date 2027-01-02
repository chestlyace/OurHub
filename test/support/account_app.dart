import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/features/auth/data/biometrics.dart';
import 'package:ourhub/features/auth/presentation/widgets/code_card.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_overrides.dart';

String pinHash(String pin) => sha256.convert(utf8.encode(pin)).toString();

Map<String, Object?> coupleJson({
  String? partner = 'Bob',
  String role = 'owner',
  bool? hasRecoveryCode = true,
}) =>
    {
      'couple': {
        'id': 1,
        'invite_code': 'XK7PQ2',
        'accent_color': '#adc6ff',
        'created_at': '2026-01-01T00:00:00Z',
      },
      'user': {
        'id': 7,
        'name': 'Alicia',
        'role': role,
        'favorite_color': '#ff8a80',
      },
      'partner': partner == null
          ? null
          : {
              'id': 8,
              'name': partner,
              'role': 'partner',
              'favorite_color': '#80d8ff',
            },
      'has_recovery_code': ?hasRecoveryCode,
    };

Map<String, Object?> session({String? code}) => {
      'user_id': 7,
      'access_token': 'new',
      'refresh_token': 'new-refresh',
      'recovery_code': ?code,
    };

/// Answers each "METHOD /path" with a status and a body. Everything else is a
/// 404, and nothing answers while [offline].
class AccountServer implements HttpClientAdapter {
  final answers = <String, (int, Object?)>{
    'GET /couples/me': (200, coupleJson()),
    'GET /questions/today': (404, null),
  };
  final requests = <RequestOptions>[];
  bool offline = false;

  Dio get dio => Dio()..httpClientAdapter = this;

  List<String> get calls =>
      [for (final r in requests) '${r.method} ${r.path}'];

  /// What was sent with the last "METHOD /path", or null without one.
  Object? sent(String request) => requests
      .where((r) => '${r.method} ${r.path}' == request)
      .lastOrNull
      ?.data;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    if (offline) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    requests.add(options);
    final (status, body) =
        answers['${options.method} ${options.path}'] ?? (404, null);
    return ResponseBody.fromString(
        body == null ? '' : jsonEncode(body), status,
        headers: {
          if (body != null)
            Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

class FakeBiometrics implements Biometrics {
  FakeBiometrics({this.present = true});

  final bool present;
  BiometricResult result = BiometricResult.passed;
  int asked = 0;

  @override
  Future<bool> get available async => present;

  @override
  Future<BiometricResult> check() async {
    asked++;
    return result;
  }
}

/// The test font is twice as wide as the app's own.
Future<void> loadInter() async {
  final loader = FontLoader('Inter');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    final file = File('assets/fonts/Inter-$weight.ttf');
    loader.addFont(file.readAsBytes().then(ByteData.sublistView));
  }
  await loader.load();
}

class AccountApp {
  AccountApp(this.container, this.router, this.shared);

  final ProviderContainer container;
  final GoRouter router;
  final List<ShareParams> shared;

  String get location => router.routeInformationProvider.value.uri.toString();
}

/// Lets requests be answered, also those that nothing on screen moves for.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
  await tester.pumpAndSettle();
}

/// Scrolls to [target] and taps it.
Future<void> tapOn(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await settle(tester);
}

/// Shows [screen] like the app does. Every other address is an empty page.
Future<AccountApp> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  required AccountServer server,
  Size size = const Size(360, 740),
  double textScale = 1,
  bool still = false,
  bool canShare = true,
  Biometrics? biometrics,
  Map<String, Object> saved = const {
    'access_token': 'a',
    'refresh_token': 'r',
    'user_id': 7,
  },
  List<Override> overrides = const [],
}) async {
  SharedPreferences.setMockInitialValues({...saved});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final shared = <ShareParams>[];
  final container = ProviderContainer(overrides: [
    ...chatOverrides(),
    apiClientProvider.overrideWithValue(server.dio),
    biometricsProvider
        .overrideWithValue(biometrics ?? FakeBiometrics(present: false)),
    shareProvider.overrideWithValue((params) async {
      if (!canShare) throw Exception('Navigator.canShare() is false');
      shared.add(params);
    }),
    ...overrides,
  ]);
  addTearDown(container.dispose);
  final router = GoRouter(
    routes: [GoRoute(path: '/', builder: (_, _) => screen)],
    errorBuilder: (_, state) => Scaffold(body: Text('at ${state.uri}')),
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      theme: AppTheme.current,
      routerConfig: router,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: still,
        ),
        child: child!,
      ),
    ),
  ));
  await settle(tester);
  return AccountApp(container, router, shared);
}

/// Scrolls through everything, so that what overflows is noticed anywhere.
Future<void> expectFits(WidgetTester tester) async {
  expect(tester.takeException(), isNull);
  final scrollables = find.byType(Scrollable).evaluate().toList();
  for (final element in scrollables) {
    if (!element.mounted) continue;
    final position =
        ((element as StatefulElement).state as ScrollableState).position;
    if (position.axis != Axis.vertical) continue;
    while (position.pixels < position.maxScrollExtent) {
      position.jumpTo((position.pixels + 300).clamp(0, position.maxScrollExtent));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    position.jumpTo(0);
  }
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> expectAccessible(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  await tester.pump();
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  semantics.dispose();
}
