import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// Answers requests from [routes], keyed by "METHOD /path". A value may be a
/// JSON body or a function of the request. [failing] keys answer 500.
class FakeServer implements HttpClientAdapter {
  FakeServer(this.routes);

  final Map<String, Object?> routes;
  final failing = <String>{};
  final requests = <RequestOptions>[];

  Dio get dio => Dio()..httpClientAdapter = this;

  List<String> get calls =>
      [for (final r in requests) '${r.method} ${r.path}'];

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final key = '${options.method} ${options.path}';
    if (failing.contains(key)) return _json(500, {});
    if (!routes.containsKey(key)) return _json(404, {'detail': 'No $key'});
    final route = routes[key];
    return _json(200, route is Function ? await route(options) : route);
  }

  ResponseBody _json(int status, Object? body) =>
      ResponseBody.fromString(jsonEncode(body), status, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });

  @override
  void close({bool force = false}) {}
}
