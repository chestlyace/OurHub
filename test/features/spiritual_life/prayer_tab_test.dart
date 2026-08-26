import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/features/spiritual_life/presentation/spiritual_life_screen.dart';

/// Returns 200 with an empty list for every spiritual-life endpoint so the
/// providers render their loading/empty states without hitting the network.
class _EmptyAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromBytes(
        utf8.encode(json.encode(_empty(options.path))),
        200,
        headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
      );

  Map<String, dynamic> _empty(String path) {
    if (path.contains('/prayer/points')) return {'points': []};
    if (path.contains('/prayer/schedules')) return {'schedules': []};
    if (path.contains('/reading/plans')) return {'plans': []};
    return {};
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  final dio = Dio()..httpClientAdapter = _EmptyAdapter();

  Widget _app() => ProviderScope(
        overrides: [apiClientProvider.overrideWithValue(dio)],
        child: const MaterialApp(home: SpiritualLifeScreen()),
      );

  testWidgets('Spiritual screen shows Prayer and Reading tabs', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    expect(find.text('Prayer'), findsWidgets);
    expect(find.text('Reading'), findsWidgets);
  });

  testWidgets('tapping Reading tab switches to reading content', (tester) async {
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();
    // DefaultTabController starts on the Prayer tab (index 0).
    expect(find.text('Prayer Points'), findsWidgets);

    await tester.tap(find.text('Reading').first);
    await tester.pumpAndSettle();

    expect(find.text('Reading Plans'), findsWidgets);
  });
}
