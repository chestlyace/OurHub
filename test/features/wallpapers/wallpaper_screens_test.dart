import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/app.dart';
import 'package:ourhub/core/providers/navigation.dart';
import 'package:ourhub/features/journal/data/photo_picker.dart';
import 'package:ourhub/features/journal/domain/chat_message.dart';
import 'package:ourhub/features/wallpapers/data/wallpaper_providers.dart';
import 'package:ourhub/features/wallpapers/presentation/wallpaper_gallery_screen.dart';
import 'package:ourhub/features/wallpapers/presentation/wallpaper_picture.dart';
import 'package:ourhub/features/wallpapers/presentation/wallpaper_preview_screen.dart';
import 'package:ourhub/shared/theme/app_theme.dart';
import 'package:ourhub/shared/widgets/app_page.dart';

import '../../support/account_app.dart';
import '../../support/wallpaper_server.dart';

class _Picker implements PhotoPicker {
  @override
  Future<List<Attachment>> choose() async => const [
        Attachment.image([1], name: 'a.jpg', width: 1, height: 1)
      ];

  @override
  Future<List<Attachment>> take() => throw UnimplementedError();

  @override
  Future<Attachment?> one({required bool camera}) =>
      throw UnimplementedError();
}

class _Gallery extends WallpapersNotifier {
  _Gallery(super.ref);

  int? added;

  @override
  Future<void> addPhotos(List<Attachment> photos) async =>
      added = photos.length;
}

void main() {
  late AccountServer server;

  setUpAll(loadInter);
  setUp(() => server = AccountServer());

  /// The color over the picture that is shown.
  Color dimming(WidgetTester tester) => tester
      .widget<ColoredBox>(find
          .descendant(
              of: find.byType(DimmedWallpaper),
              matching: find.byType(ColoredBox))
          .first)
      .color;

  group('behind the app', () {
    testWidgets('the Journal shows it more clearly than the other tabs',
        (tester) async {
      server.hasGallery(galleryJson(current: 1));
      final app = await pumpScreen(tester, const HomeShell(), server: server);
      expect(find.byType(DimmedWallpaper), findsOneWidget);
      expect(dimming(tester), NeuColors.background.withValues(alpha: 0.4));
      app.container.read(homeTabProvider.notifier).state = HomeTab.journal;
      await settle(tester);
      expect(dimming(tester), NeuColors.background.withValues(alpha: 0.2));
      await tester.pumpWidget(const SizedBox());
      app.container.dispose();
    });

    testWidgets('a screen on its own has one too', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      await pumpScreen(
          tester, const AppPage(isTab: false, title: 'Page', slivers: []),
          server: server);
      expect(find.byType(DimmedWallpaper), findsOneWidget);
    });

    testWidgets('without one there is the plain background', (tester) async {
      await pumpScreen(
          tester, const AppPage(isTab: false, title: 'Page', slivers: []),
          server: server);
      expect(find.byType(DimmedWallpaper), findsNothing);
      expect(find.text('Page'), findsOneWidget);
    });
  });

  group('the gallery', () {
    Future<AccountApp> open(WidgetTester tester,
            {Size size = const Size(360, 1400), double textScale = 1}) =>
        pumpScreen(tester, const WallpaperGalleryScreen(),
            server: server, size: size, textScale: textScale);

    testWidgets('marks the picture of today and the next', (tester) async {
      final semantics = tester.ensureSemantics();
      server.hasGallery(galleryJson(
        current: 1,
        every: 'daily',
        changes: [DateTime.now().add(const Duration(hours: 5))],
        pictures: [
          pictureJson(1),
          pictureJson(2, addedBy: 8),
          pictureJson(3, addedBy: 7),
        ],
      ));
      final app = await open(tester);
      expect(find.text('Every day'), findsOneWidget);
      expect(find.bySemanticsLabel('Ocean, today'), findsOneWidget);
      expect(find.bySemanticsLabel('Forest by Bob, next'), findsOneWidget);
      expect(find.bySemanticsLabel('Dusk by you'), findsOneWidget);
      semantics.dispose();
      // Its timer waits for the next picture.
      await tester.pumpWidget(const SizedBox());
      app.container.dispose();
    });

    testWidgets('nothing is next while it does not change', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      await open(tester);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Next'), findsNothing);
    });

    testWidgets('the plain background can be chosen', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      await open(tester);
      await tapOn(tester, find.text('Plain'));
      expect(server.wallpaperChanges.single,
          ['PATCH /wallpapers', {'current_id': null}]);
    });

    testWidgets('how often it changes is chosen from a list', (tester) async {
      server.hasGallery(galleryJson());
      await open(tester);
      await tapOn(tester, find.text('Changes'));
      await tapOn(tester, find.text('Every week'));
      expect(server.wallpaperChanges.single,
          ['PATCH /wallpapers', {'every': 'weekly'}]);
    });

    testWidgets('a picture is held and dropped on the place it gets',
        (tester) async {
      server.hasGallery(galleryJson());
      await open(tester);
      final tiles = find.byType(WallpaperPicture);
      final finger = await tester.startGesture(tester.getCenter(tiles.at(0)));
      await tester.pump(const Duration(seconds: 1));
      await finger.moveTo(tester.getCenter(tiles.at(2)));
      await tester.pump();
      await finger.up();
      await settle(tester);
      expect(server.wallpaperChanges.single, [
        'PUT /wallpapers/order',
        {
          'ids': [2, 3, 1]
        }
      ]);
    });

    testWidgets('screen readers can move one too', (tester) async {
      final semantics = tester.ensureSemantics();
      server.hasGallery(galleryJson());
      await open(tester);
      tester.semantics.customAction(
          find.semantics.byPredicate((node) {
            final data = node.getSemanticsData();
            return data.label == 'Forest' &&
                data.hasAction(SemanticsAction.customAction);
          }),
          const CustomSemanticsAction(label: 'Move earlier'));
      await settle(tester);
      expect(server.wallpaperChanges.single[1], {
        'ids': [2, 1, 3]
      });
      semantics.dispose();
    });

    testWidgets('shuffling keeps every picture', (tester) async {
      server.hasGallery(galleryJson());
      await open(tester);
      await tapOn(tester, find.text('Shuffle'));
      final sent = server.wallpaperChanges.single[1]! as Map;
      expect(sent['ids'], unorderedEquals([1, 2, 3]));
    });

    testWidgets('photos can be added until it is full', (tester) async {
      server.hasGallery(galleryJson());
      late _Gallery gallery;
      await pumpScreen(tester, const WallpaperGalleryScreen(),
          server: server,
          overrides: [
            photoPickerProvider.overrideWithValue(_Picker()),
            wallpapersProvider.overrideWith((ref) => gallery = _Gallery(ref)),
          ]);
      await tapOn(tester, find.text('Add photos'));
      expect(gallery.added, 1);
      await tester.pumpWidget(const SizedBox());

      server.hasGallery(galleryJson(
          pictures: [for (var i = 1; i <= 30; i++) pictureJson(i)]));
      await open(tester);
      expect(find.text('Add photos'), findsNothing);
      expect(find.text('The gallery is full. Remove a picture to add another.'),
          findsOneWidget);
    });

    testWidgets('fits a small phone, and everything is named', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      await open(tester, size: const Size(320, 560), textScale: 1.3);
      await expectFits(tester);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await expectAccessible(tester);
    });
  });

  group('the preview', () {
    Future<AccountApp> open(WidgetTester tester,
            {int? id = 2,
            Size size = const Size(360, 740),
            double textScale = 1}) =>
        pumpScreen(tester, WallpaperPreviewScreen(id: id),
            server: server, size: size, textScale: textScale);

    Future<void> dimTo(WidgetTester tester, double value) async {
      tester.widget<Slider>(find.byType(Slider)).onChanged!(value);
      await tester.pump();
    }

    testWidgets('changes nothing until it is used', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      await open(tester);
      await dimTo(tester, 55);
      expect(dimming(tester), NeuColors.background.withValues(alpha: 0.55));
      expect(server.wallpaperChanges, isEmpty);

      await tapOn(tester, find.text('Use today'));
      expect(server.wallpaperChanges, [
        [
          'PATCH /wallpapers/2',
          {'dim': 55, 'focus_x': 0.0, 'focus_y': 0.0}
        ],
        ['PATCH /wallpapers', {'current_id': 2}],
      ]);
      expect(find.text('at /settings/theme/wallpaper'), findsOneWidget);
    });

    testWidgets('the picture of today can only be adjusted', (tester) async {
      server.hasGallery(galleryJson(current: 2));
      await open(tester);
      expect(find.text('Use today'), findsNothing);
      await dimTo(tester, 30);
      await tapOn(tester, find.text('Save'));
      expect(server.wallpaperChanges.single[0], 'PATCH /wallpapers/2');
    });

    testWidgets('stays open when it can not be saved', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      server.answers['PATCH /wallpapers'] = (500, null);
      await open(tester);
      await tapOn(tester, find.text('Use today'));
      expect(find.text('Something went wrong. Try again.'), findsOneWidget);
      expect(find.byType(WallpaperPreviewScreen), findsOneWidget);
    });

    testWidgets('removing asks first', (tester) async {
      server.hasGallery(galleryJson());
      await open(tester);
      await tapOn(tester, find.text('Remove'));
      expect(find.text('It goes away for both of you.'), findsOneWidget);
      await tapOn(tester, find.text('Cancel'));
      expect(server.wallpaperChanges, isEmpty);
      await tapOn(tester, find.text('Remove'));
      await tapOn(tester, find.widgetWithText(FilledButton, 'Remove'));
      expect(server.wallpaperChanges.single[0], 'DELETE /wallpapers/2');
    });

    testWidgets('says when the picture is gone', (tester) async {
      server.hasGallery(galleryJson());
      await open(tester, id: 99);
      expect(find.text('This picture was removed.'), findsOneWidget);
      await tapOn(tester, find.text('See all pictures'));
      expect(find.text('at /settings/theme/wallpaper'), findsOneWidget);
    });

    testWidgets('fits a small phone, and everything is named', (tester) async {
      server.hasGallery(galleryJson(current: 1));
      await open(tester, size: const Size(320, 560), textScale: 1.3);
      await expectFits(tester);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      await expectAccessible(tester);
    });
  });
}
