import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/live_changes.dart';
import 'package:ourhub/core/providers/live_notifier.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/fake_server.dart';

final _numbers =
    StateNotifierProvider<_Numbers, AsyncValue<List<int>>>(_Numbers.new);

class _Numbers extends LiveNotifier<List<int>> {
  _Numbers(super.ref) : super(path: '/numbers', area: LiveArea.calendar);

  final confirmed = <List<int>>[];

  @override
  List<int> parse(Json json) => (json['numbers'] as List).cast<int>();

  @override
  void onConfirmed(List<int> value) => confirmed.add(value);

  Future<void> add(int n) => change<void>(
        now: (all) => [...all, n],
        send: () => ref
            .read(apiClientProvider)
            .post<void>('/numbers', data: {'n': n}),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeServer server;
  late List<int> stored;
  late ProviderContainer container;

  Future<void> settle([int ms = 30]) async {
    await Future<void>.delayed(Duration(milliseconds: ms));
    while (container.read(_numbers).isLoading) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  List<int>? shown() => container.read(_numbers).valueOrNull;

  setUp(() {
    SharedPreferences.setMockInitialValues({'user_id': 1});
    stored = [1];
    server = FakeServer({
      'GET /numbers': (_) => {'numbers': stored},
      'POST /numbers': (RequestOptions r) {
        stored = [...stored, (r.data as Map)['n'] as int];
        return {};
      },
    });
    container = ProviderContainer(
        overrides: [apiClientProvider.overrideWithValue(server.dio)]);
    addTearDown(container.dispose);
  });

  test('a change shows at once and stays', () async {
    container.read(_numbers);
    await settle();
    final saved = container.read(_numbers.notifier).add(2);
    expect(shown(), [1, 2]);
    await saved;
    expect(shown(), [1, 2]);
    expect(stored, [1, 2]);
  });

  test('a change that fails is taken back and throws', () async {
    container.read(_numbers);
    await settle();
    server.failing.add('POST /numbers');
    final saved = container.read(_numbers.notifier).add(2);
    expect(shown(), [1, 2]);
    await expectLater(saved, throwsA(isA<DioException>()));
    expect(shown(), [1]);
  });

  test('changes are sent in order, and a failed one takes only itself back',
      () async {
    container.read(_numbers);
    await settle();
    final notifier = container.read(_numbers.notifier);
    server.routes['POST /numbers'] = (RequestOptions r) {
      final n = (r.data as Map)['n'] as int;
      if (n == 3) server.failing.add('POST /numbers');
      stored = [...stored, n];
      return {};
    };
    final two = notifier.add(2), three = notifier.add(3);
    final four = notifier.add(4);
    expect(shown(), [1, 2, 3, 4]);
    await Future.wait([two, three]);
    await expectLater(four, throwsA(isA<DioException>()));
    expect(shown(), [1, 2, 3]);
  });

  test('a list that was asked for before a change does not undo it', () async {
    container.read(_numbers);
    await settle();
    final notifier = container.read(_numbers.notifier);
    final loading = notifier.load();
    final saving = notifier.add(2);
    await Future.wait([loading, saving]);
    expect(shown(), [1, 2]);
  });

  test('a list asked for between two changes does not undo the second',
      () async {
    container.read(_numbers);
    await settle();
    Future<void> wait(int ms) => Future.delayed(Duration(milliseconds: ms));
    server.routes['GET /numbers'] = (_) async {
      final now = stored;
      await wait(40);
      return {'numbers': now};
    };
    server.routes['POST /numbers'] = (RequestOptions r) async {
      await wait(10);
      stored = [...stored, (r.data as Map)['n'] as int];
      return {};
    };
    final notifier = container.read(_numbers.notifier);
    await Future.wait([notifier.add(2), notifier.load(), notifier.add(3)]);
    expect(shown(), [1, 2, 3]);
    expect(server.calls.where((call) => call == 'GET /numbers'), hasLength(2));
  });

  test('loads again when it was asked to while it was failing', () async {
    container.read(_numbers);
    await settle();
    final answer = server.routes['GET /numbers'];
    server.routes['GET /numbers'] = (_) async {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      throw StateError('cut off');
    };
    final notifier = container.read(_numbers.notifier);
    final failing = notifier.load();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    unawaited(notifier.load());
    server.routes['GET /numbers'] = answer;
    stored = [1, 5];
    await failing;
    await settle();
    expect(shown(), [1, 5]);
  });

  test('shows the copy of last time while the server is away', () async {
    SharedPreferences.setMockInitialValues({
      'saved:null/numbers': jsonEncode({
        'numbers': [7]
      }),
    });
    server.failing.add('GET /numbers');
    container.read(_numbers);
    await settle();
    expect(shown(), [7]);
    expect(container.read(_numbers.notifier).confirmed, isEmpty);

    server.failing.clear();
    await container.read(_numbers.notifier).refresh();
    expect(shown(), [1]);
  });

  test('pulling down says when it fails, and keeps what is shown', () async {
    container.read(_numbers);
    await settle();
    server.failing.add('GET /numbers');
    await expectLater(container.read(_numbers.notifier).refresh(),
        throwsA(isA<DioException>()));
    expect(shown(), [1]);
  });

  test('loads again when the other one changes something', () async {
    container.read(_numbers);
    await settle();
    stored = [1, 9];
    container.read(liveChangesProvider)
      ..add(LiveArea.prayer)
      ..add(LiveArea.calendar)
      ..add(LiveArea.calendar);
    await settle(400);
    expect(shown(), [1, 9]);
    expect(server.calls, ['GET /numbers', 'GET /numbers']);
  });

  test('signing out removes the copies', () async {
    container.read(_numbers);
    await settle();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys(), contains('saved:null/numbers'));
    await forgetSaved();
    expect(prefs.getKeys(), isNot(contains('saved:null/numbers')));
    expect(prefs.getInt('user_id'), 1);
  });
}
