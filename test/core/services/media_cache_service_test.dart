import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ourhub/core/services/media_cache_service.dart';

void main() {
  const url = 'https://res.cloudinary.com/demo/video/upload/note.m4a';

  test('in a browser, media is playable from its URL without a local file',
      () async {
    final cache = MediaCacheService(Dio(), hasFileSystem: false);
    expect(await cache.isCached(url), isTrue);
    expect(await cache.getLocalPath(url), isNull);
  });
}
