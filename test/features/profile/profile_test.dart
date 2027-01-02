import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_api.dart';
import 'package:ourhub/features/journal/data/chat_providers.dart';
import 'package:ourhub/features/journal/data/photo_picker.dart';
import 'package:ourhub/features/journal/domain/chat_message.dart';
import 'package:ourhub/features/journal/presentation/widgets/stored_photo.dart';
import 'package:ourhub/features/profile/presentation/crop_photo_screen.dart';
import 'package:ourhub/features/profile/presentation/profile_screen.dart';
import 'package:ourhub/features/settings/presentation/edit_profile_sheet.dart';

import '../../support/account_app.dart';

class _Picker implements PhotoPicker {
  _Picker(this.bytes);

  final Uint8List? bytes;

  @override
  Future<Attachment?> one({required bool camera}) async => switch (bytes) {
        final bytes? =>
          Attachment.image(bytes, name: 'a.png', width: 40, height: 20),
        null => throw Exception('not a photo'),
      };

  @override
  Future<List<Attachment>> choose() => throw UnimplementedError();

  @override
  Future<List<Attachment>> take() => throw UnimplementedError();
}

class _Uploads extends ChatApi {
  _Uploads() : super(Dio());

  final sent = <List<int>>[];

  @override
  Future<String> upload(
    List<int> bytes, {
    required String name,
    required bool isImage,
    void Function(double progress)? onProgress,
  }) async {
    sent.add(bytes);
    return 'twofold/1/${sent.length}';
  }
}

/// Red, green and blue beside each other, twice as wide as high.
Future<Uint8List> _stripes() async {
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  for (final (i, color) in [
    const Color(0xFFFF0000),
    const Color(0xFF00FF00),
    const Color(0xFF00FF00),
    const Color(0xFF0000FF),
  ].indexed) {
    canvas.drawRect(Rect.fromLTWH(i * 10, 0, 10, 20), Paint()..color = color);
  }
  final image = await recorder.endRecording().toImage(40, 20);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  return png!.buffer.asUint8List();
}

void main() {
  late AccountServer server;
  late _Uploads uploads;

  setUpAll(loadInter);
  setUp(() {
    server = AccountServer();
    uploads = _Uploads();
  });

  Map<String, Object?> withProfile({String? photo, String? about}) {
    final couple = coupleJson();
    return {
      ...couple,
      'user': {
        ...couple['user']! as Map<String, Object?>,
        'photo_ref': photo,
        'about': about,
      },
    };
  }

  Future<AccountApp> open(WidgetTester tester, int id, {Uint8List? picked}) =>
      pumpScreen(tester, ProfileScreen(id: id), server: server, overrides: [
        photoPickerProvider.overrideWithValue(_Picker(picked)),
        chatApiProvider.overrideWithValue(uploads),
      ]);

  /// Images are decoded and encoded in real time.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 100 && !done(); i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue);
  }

  Future<void> choosePhoto(WidgetTester tester) async {
    await tapOn(tester, find.text('Edit'));
    await tester.tap(find.text('Choose photo'));
    await until(tester, () => find.byType(RawImage).evaluate().isNotEmpty);
    await settle(tester);
    await tester.tap(find.text('Use photo'));
    await until(tester, () => find.byType(CropPhotoScreen).evaluate().isEmpty);
    await settle(tester);
  }

  /// A photo listens to the connection, which has a timer.
  Future<void> close(WidgetTester tester, AccountApp app) async {
    await tester.pumpWidget(const SizedBox());
    app.container.dispose();
  }

  testWidgets('you can edit only your own', (tester) async {
    await open(tester, 7);
    expect(find.text('Alicia'), findsOneWidget);
    expect(find.text('Say something about yourself.'), findsOneWidget);
    expect(find.text('Edit'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await open(tester, 8);
    expect(find.text('Bob'), findsOneWidget);
    expect(find.text('Say something about yourself.'), findsNothing);
    expect(find.text('Edit'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await open(tester, 9);
    expect(find.text('This profile isn’t here anymore.'), findsOneWidget);
  });

  testWidgets('the initial shows while the photo can not be loaded',
      (tester) async {
    server.answers['GET /couples/me'] =
        (200, withProfile(photo: 'twofold/1/a', about: 'Coffee first.'));
    final app = await open(tester, 7);
    expect(find.byType(StoredPhoto), findsOneWidget);
    expect(find.text('A'), findsOneWidget);
    expect(find.text('Coffee first.'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await close(tester, app);
  });

  testWidgets('saving only the text leaves the photo out', (tester) async {
    server.answers['GET /couples/me'] =
        (200, withProfile(photo: 'twofold/1/a', about: 'Old'));
    server.answers['PATCH /couples/me/profile'] = (200, coupleJson());
    final app = await open(tester, 7);
    await tapOn(tester, find.text('Edit'));
    await tester.enterText(find.widgetWithText(TextField, 'Old'), ' New ');
    await tapOn(tester, find.text('Save'));
    expect(server.sent('PATCH /couples/me/profile'),
        {'name': 'Alicia', 'favorite_color': '#ff8a80', 'about': 'New'});
    await close(tester, app);
  });

  testWidgets('a photo can be removed', (tester) async {
    server.answers['GET /couples/me'] =
        (200, withProfile(photo: 'twofold/1/a'));
    server.answers['PATCH /couples/me/profile'] = (200, coupleJson());
    final app = await open(tester, 7);
    await tapOn(tester, find.text('Edit'));
    await tapOn(tester, find.text('Remove photo'));
    expect(find.text('Remove photo'), findsNothing);
    await tapOn(tester, find.text('Save'));
    final sent = server.sent('PATCH /couples/me/profile')! as Map;
    expect(sent.containsKey('photo_ref'), isTrue);
    expect(sent['photo_ref'], isNull);
    expect(sent.containsKey('about'), isFalse);
    await close(tester, app);
  });

  testWidgets('a photo that may have been saved can still be removed',
      (tester) async {
    final photo = await tester.runAsync(_stripes);
    await open(tester, 7, picked: photo);
    await choosePhoto(tester);
    server.answers['PATCH /couples/me/profile'] = (500, null);
    await tapOn(tester, find.text('Save'));
    server.answers['PATCH /couples/me/profile'] = (200, coupleJson());
    await tapOn(tester, find.text('Remove photo'));
    await tapOn(tester, find.text('Save'));
    final sent = server.sent('PATCH /couples/me/profile')! as Map;
    expect(sent.containsKey('photo_ref'), isTrue);
    expect(sent['photo_ref'], isNull);
  });

  testWidgets('the middle of a chosen photo is uploaded once', (tester) async {
    final photo = await tester.runAsync(_stripes);
    await open(tester, 7, picked: photo);
    await choosePhoto(tester);
    expect(find.byType(EditProfileSheet), findsOneWidget);
    expect(uploads.sent, isEmpty);

    // The first try fails after the upload.
    server.answers['PATCH /couples/me/profile'] = (500, null);
    await tapOn(tester, find.text('Save'));
    expect(find.byType(EditProfileSheet), findsOneWidget);
    server.answers['PATCH /couples/me/profile'] = (200, coupleJson());
    await tapOn(tester, find.text('Save'));
    expect(find.byType(EditProfileSheet), findsNothing);
    final sent = server.sent('PATCH /couples/me/profile')! as Map;
    expect(sent['photo_ref'], 'twofold/1/1');

    final pixels = await tester.runAsync(() async {
      final codec = await ui
          .instantiateImageCodec(Uint8List.fromList(uploads.sent.single));
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (640, 640));
      return image.toByteData();
    });
    for (final x in [40, 320, 600]) {
      final at = (320 * 640 + x) * 4;
      expect([for (var i = 0; i < 3; i++) pixels!.getUint8(at + i)],
          [0, 255, 0]);
    }
  });

  testWidgets('a file that is no photo is explained', (tester) async {
    await open(tester, 7);
    await tapOn(tester, find.text('Edit'));
    await tapOn(tester, find.text('Choose photo'));
    expect(find.text('Could not open that photo.'), findsOneWidget);
  });

  testWidgets('everything fits and is named', (tester) async {
    server.answers['GET /couples/me'] = (
      200,
      withProfile(photo: 'twofold/1/a', about: 'A long line about me. ' * 6)
    );
    final app = await pumpScreen(tester, const ProfileScreen(id: 7),
        server: server, size: const Size(320, 560), textScale: 1.3);
    await expectFits(tester);
    await tapOn(tester, find.text('Edit'));
    await expectFits(tester);
    await expectAccessible(tester);
    await close(tester, app);
  });
}
