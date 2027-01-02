import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/core/network/api_client_provider.dart';
import 'package:ourhub/core/providers/live_changes.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';
import 'package:ourhub/features/journal/data/chat_providers.dart';
import 'package:ourhub/features/journal/data/chat_store.dart';
import 'package:ourhub/features/journal/domain/chat_message.dart';
import 'package:ourhub/features/wallpapers/data/wallpaper_providers.dart';
import 'package:ourhub/features/wallpapers/domain/wallpapers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../support/account_app.dart';
import '../../support/chat_overrides.dart';
import '../../support/chat_test_store.dart';
import '../../support/wallpaper_server.dart';

/// Takes uploads, except of files named "broken".
class _Uploads extends ChatApi {
  _Uploads() : super(Dio());

  int _count = 0;

  @override
  Future<String> upload(
    List<int> bytes, {
    required String name,
    required bool isImage,
    void Function(double progress)? onProgress,
  }) async {
    if (name == 'broken') throw Exception('no connection');
    return 'twofold/1/${++_count}';
  }
}

Future<Uint8List> _white() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  final image = await recorder.endRecording().toImage(8, 8);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AccountServer server;
  late ChatStore store;
  late DateTime now;

  ProviderContainer open() {
    final container = ProviderContainer(overrides: [
      ...chatOverrides(store: store),
      apiClientProvider.overrideWithValue(server.dio),
      chatApiProvider.overrideWithValue(_Uploads()),
      wallpaperClockProvider.overrideWithValue(() => now),
    ]);
    addTearDown(container.dispose);
    container.listen(currentWallpaperProvider, (_, _) {});
    return container;
  }

  Future<void> settle([int ms = 50]) =>
      Future<void>.delayed(Duration(milliseconds: ms));

  Future<void> waitForCall(String call) async {
    for (var i = 0; i < 100 && !server.calls.contains(call); i++) {
      await settle(10);
    }
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({'user_id': 7});
    server = AccountServer();
    store = memoryChatStore();
    now = DateTime.utc(2027, 1, 2, 12);
  });

  test('the picture changes when the time comes, without the server',
      () async {
    final change = now.add(const Duration(milliseconds: 200));
    server.hasGallery(
        galleryJson(current: 3, every: 'daily', changes: [change]));
    final container = open();
    await settle();
    expect(container.read(currentWallpaperProvider)?.id, 3);
    server.offline = true;
    now = change;
    await settle(300);
    expect(container.read(currentWallpaperProvider)?.id, 1);
  });

  test('the copy on the device is used while offline', () async {
    server.hasGallery(galleryJson(current: 2));
    open();
    await settle();
    server.offline = true;
    final later = open();
    await settle();
    expect(later.read(currentWallpaperProvider)?.id, 2);
  });

  test('the photo of tomorrow is fetched today, and may fail', () async {
    server.hasGallery(galleryJson(
      current: 1,
      every: 'daily',
      changes: [now.add(const Duration(hours: 5))],
      pictures: [pictureJson(1), pictureJson(2, ref: 'twofold/1/abc')],
    ));
    final container = open();
    await settle();
    await waitForCall('GET /journal/media/1/abc');
    expect(server.calls, contains('GET /journal/media/1/abc'));
    expect(container.read(currentWallpaperProvider)?.id, 1);
  });

  test('a change by the other one appears', () async {
    server.hasGallery(galleryJson(current: 1));
    final container = open();
    await settle();
    server.hasGallery(galleryJson(current: 2));
    container.read(liveChangesProvider).add(LiveArea.wallpaper);
    await settle(400);
    expect(container.read(currentWallpaperProvider)?.id, 2);
  });

  test('a choice shows at once, and goes back when it fails', () async {
    server.hasGallery(galleryJson(current: 1));
    final container = open();
    await settle();
    server.answers['PATCH /wallpapers'] = (500, null);
    final saving = container.read(wallpapersProvider.notifier).use(2);
    expect(container.read(wallpapersProvider).value!.currentId, 2);
    await expectLater(saving, throwsA(isA<DioException>()));
    expect(container.read(wallpapersProvider).value!.currentId, 1);
  });

  test('photos are uploaded, kept and added with what text needs', () async {
    server.hasGallery(galleryJson());
    final container = open();
    await settle();
    final bytes = await _white();
    Attachment photo(String name) =>
        Attachment.image(bytes, name: name, width: 8, height: 8);
    await expectLater(
      container.read(wallpapersProvider.notifier).addPhotos(
          [photo('a.jpg'), photo('broken'), photo('b.jpg')]),
      throwsException,
    );
    expect(jsonDecode(jsonEncode(server.wallpaperChanges.single[1])), {
      'pictures': [
        for (final n in [1, 2])
          {'ref': 'twofold/1/$n', 'min_dim': 73, 'min_dim_light': 40},
      ],
    });
    expect(await store.file(ChatStore.fileKey('twofold/1/1', 'original')),
        bytes);
  });

  test('what changes by itself is sent by name', () async {
    server.hasGallery(galleryJson());
    final container = open();
    await settle();
    final gallery = container.read(wallpapersProvider.notifier);
    await gallery.setEvery(WallpaperEvery.weekly);
    await gallery.use(null);
    expect(server.wallpaperChanges, [
      ['PATCH /wallpapers', {'every': 'weekly'}],
      ['PATCH /wallpapers', {'current_id': null}],
    ]);
  });
}
