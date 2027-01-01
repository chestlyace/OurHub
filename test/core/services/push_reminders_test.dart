import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/couple_provider.dart';
import 'package:ourhub/core/services/push_browser.dart';
import 'package:ourhub/core/services/push_reminders.dart';
import 'package:ourhub/core/services/reminder_service.dart';
import 'package:ourhub/features/auth/domain/models.dart';

const _subscription =
    '{"endpoint":"https://push","p256dh":"k","auth":"a","timezone":"Africa/Lagos"}';

class _FakeBrowser implements PushBrowser {
  _FakeBrowser({
    this.isBrowser = true,
    this.supported = true,
    this.blocked = false,
    this.subscription,
  });

  @override
  final bool isBrowser;
  @override
  final bool supported;
  @override
  bool blocked;
  String? subscription;
  bool allow = true;

  @override
  Future<String?> current() async => subscription;

  @override
  Future<String?> subscribe(String publicKey) async {
    if (!allow) {
      blocked = true;
      return null;
    }
    return subscription = _subscription;
  }

  @override
  Future<void> unsubscribe() async => subscription = null;

  @override
  void onTap(void Function(String tag) open) {}
}

class _Server implements HttpClientAdapter {
  _Server({this.key = 'public'});

  final String? key;
  bool failSubscribe = false;
  final requests = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final data = options.data as Map<String, dynamic>?;
    requests.add('${options.method} ${options.path}'
        '${data == null ? '' : ' ${data['timezone'] ?? data['endpoint']}'}');
    final status = failSubscribe && options.method == 'POST' ? 500 : 200;
    return ResponseBody.fromString(jsonEncode({'public_key': key}), status,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        });
  }

  @override
  void close({bool force = false}) {}
}

final _couple = CoupleWithUser.fromJson({
  'couple': {
    'id': 1,
    'invite_code': 'ABC123',
    'accent_color': '#adc6ff',
    'created_at': '2026-12-31T12:00:00Z',
  },
  'user': {'id': 1, 'name': 'Alice', 'role': 'owner'},
  'partner': null,
});

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<ProviderContainer> start(_FakeBrowser browser, _Server server,
      {bool localReminders = false}) async {
    final container = ProviderContainer(overrides: [
      pushBrowserProvider.overrideWithValue(browser),
      apiClientProvider.overrideWithValue(Dio()..httpClientAdapter = server),
      coupleWithUserProvider.overrideWith((ref) async => _couple),
      reminderServiceProvider
          .overrideWithValue(LocalReminderService(supported: localReminders)),
    ]);
    addTearDown(container.dispose);
    container.listen(pushRemindersProvider, (_, _) {});
    await container.read(coupleWithUserProvider.future);
    await pumpEventQueue();
    return container;
  }

  test('the phone app never offers push or calls the server', () async {
    final server = _Server();
    final c = await start(_FakeBrowser(isBrowser: false), server,
        localReminders: true);
    expect(c.read(pushRemindersProvider), PushStatus.hidden);
    expect(server.requests, isEmpty);
    expect(c.read(remindersAvailableProvider), isTrue);
  });

  test('hidden while the server has no push key', () async {
    final c = await start(_FakeBrowser(), _Server(key: null));
    expect(c.read(pushRemindersProvider), PushStatus.hidden);
  });

  test('says so when the browser cannot show notifications', () async {
    final c = await start(_FakeBrowser(supported: false), _Server());
    expect(c.read(pushRemindersProvider), PushStatus.unsupported);
  });

  test('says so when notifications are blocked', () async {
    final c = await start(_FakeBrowser(blocked: true), _Server());
    expect(c.read(pushRemindersProvider), PushStatus.blocked);
  });

  test('turning on subscribes and unlocks reminder controls', () async {
    final server = _Server();
    final c = await start(_FakeBrowser(), server);
    expect(c.read(pushRemindersProvider), PushStatus.off);
    expect(c.read(remindersAvailableProvider), isFalse);

    await c.read(pushRemindersProvider.notifier).enable();

    expect(c.read(pushRemindersProvider), PushStatus.on);
    expect(c.read(remindersAvailableProvider), isTrue);
    expect(server.requests.last, 'POST /push/subscriptions Africa/Lagos');
  });

  test('refusing the permission prompt shows as blocked', () async {
    final server = _Server();
    final c = await start(_FakeBrowser()..allow = false, server);
    await c.read(pushRemindersProvider.notifier).enable();
    expect(c.read(pushRemindersProvider), PushStatus.blocked);
    expect(server.requests, ['GET /push/key']);
  });

  test('stays off when the server cannot save the subscription', () async {
    final browser = _FakeBrowser();
    final c = await start(browser, _Server()..failSubscribe = true);
    await expectLater(c.read(pushRemindersProvider.notifier).enable(),
        throwsA(isA<DioException>()));
    expect(c.read(pushRemindersProvider), PushStatus.off);
    expect(browser.subscription, isNull);
  });

  test('an existing subscription is sent again to refresh its timezone',
      () async {
    final server = _Server();
    final c = await start(_FakeBrowser(subscription: _subscription), server);
    expect(c.read(pushRemindersProvider), PushStatus.on);
    expect(server.requests.last, 'POST /push/subscriptions Africa/Lagos');
  });

  test('turning off removes the subscription everywhere', () async {
    final browser = _FakeBrowser(subscription: _subscription);
    final server = _Server();
    final c = await start(browser, server);
    await c.read(pushRemindersProvider.notifier).disable();
    expect(c.read(pushRemindersProvider), PushStatus.off);
    expect(browser.subscription, isNull);
    expect(server.requests.last, 'DELETE /push/subscriptions https://push');
  });
}
