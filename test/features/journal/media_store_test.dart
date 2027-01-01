import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';
import 'package:ourhub/features/journal/data/media_store.dart';

import '../../support/chat_test_store.dart';

class _Files implements HttpClientAdapter {
  final requests = <String>[];
  bool offline = false;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options.uri.toString());
    if (offline) {
      throw DioException.connectionError(
          requestOptions: options, reason: 'offline');
    }
    return ResponseBody.fromBytes([1, 2, 3], 200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late ChatStore store;
  late _Files files;
  late MediaStore media;

  setUp(() {
    store = memoryChatStore();
    files = _Files();
    final dio = Dio(BaseOptions(baseUrl: 'http://api'))
      ..httpClientAdapter = files;
    media = MediaStore(store, dio, publicFiles: dio);
  });

  Future<Uint8List> load(String ref, [variant = MediaVariant.preview]) =>
      media.load(ref, variant).timeout(const Duration(seconds: 2));

  test('downloads a file once, also when asked twice at the same time',
      () async {
    final both =
        await Future.wait([load('twofold/1/a'), load('twofold/1/a')]);
    expect(both, [
      [1, 2, 3],
      [1, 2, 3]
    ]);
    expect(await load('twofold/1/a'), [1, 2, 3]);
    expect(files.requests, ['http://api/journal/media/1/a?variant=preview']);
  });

  test('a failed download is tried again the next time', () async {
    files.offline = true;
    await expectLater(load('twofold/1/a'), throwsA(isA<DioException>()));
    files.offline = false;
    expect(await load('twofold/1/a'), [1, 2, 3]);
  });

  test('what was sent from this device is not downloaded', () async {
    await store.saveFile(
        ChatStore.fileKey('twofold/1/mine', 'original'), [9]);
    expect(await load('twofold/1/mine', MediaVariant.audio), [9]);
    expect(files.requests, isEmpty);
  });

  test('photos from before uploads were private get a small version',
      () async {
    await load('https://res.cloudinary.com/demo/image/upload/v1/old.jpg');
    expect(files.requests.single, contains('/upload/c_limit,w_640'));
  });
}
