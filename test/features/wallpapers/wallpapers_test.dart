import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/wallpapers/domain/readable_dim.dart';
import 'package:ourhub/features/wallpapers/domain/wallpapers.dart';

void main() {
  DateTime jan(int day) => DateTime.utc(2027, 1, day);

  Wallpapers daily(List<int> ids, {int? current, List<DateTime>? changes}) =>
      Wallpapers(
        currentId: current,
        every: WallpaperEvery.daily,
        changes: changes ?? [jan(3), jan(4), jan(5)],
        pictures: [
          for (final id in ids) Wallpaper(id: id, ref: 'builtin:dusk')
        ],
      );

  List<int> ids(Wallpapers value) => [for (final p in value.pictures) p.id];

  test('counts the changes that have passed, and starts again after the last',
      () {
    final gallery = daily([1, 2, 3], current: 2);
    final before = jan(3).subtract(const Duration(seconds: 1));
    expect(gallery.at(before)!.id, 2);
    expect(gallery.next(before)!.id, 3);
    expect(gallery.at(jan(3))!.id, 3);
    expect(gallery.at(jan(4))!.id, 1);
    expect(gallery.nextChange(jan(4)), jan(5));
    expect(gallery.nextChange(jan(5)), isNull);
    expect(gallery.next(jan(5)), isNull);
  });

  test('without a picture there is a plain background', () {
    expect(daily([1]).at(jan(3)), isNull);
    expect(daily([]).at(jan(3)), isNull);
  });

  test('changing the gallery later in the day keeps the picture of the day',
      () {
    final gallery = daily([1, 2, 3], current: 1).from(jan(3));
    expect(gallery.currentId, 2);
    expect(gallery.changes, [jan(4), jan(5)]);
    expect(gallery.ordered([3, 2, 1]).at(jan(3))!.id, 2);
    expect(gallery.ordered([3, 2, 1]).at(jan(4))!.id, 1);
  });

  test('an order that leaves one out keeps it at the end', () {
    expect(ids(daily([1, 2, 3]).ordered([9, 3, 1])), [3, 1, 2]);
  });

  test('removing the picture of the day shows the next one', () {
    final removed = daily([1, 2, 3], current: 3).without(3);
    expect(removed.currentId, 1);
    expect(ids(removed), [1, 2]);
    expect(daily([1, 2], current: 1).without(2).currentId, 1);
    expect(daily([1], current: 1).without(1).currentId, isNull);
  });

  test('changing by itself begins with the first picture', () {
    final plain = daily([4, 5], changes: []);
    expect(plain.changing(WallpaperEvery.weekly).currentId, 4);
    expect(plain.changing(WallpaperEvery.never).currentId, isNull);
  });

  test('outside the Journal it is never below the readable level', () {
    Wallpaper picture(int dim) => Wallpaper(
        id: 1, ref: 'twofold/1/a', dim: dim, minDim: 73, minDimLight: 50);
    expect(picture(20).dimFor(journal: true, light: false), 20);
    expect(picture(20).dimFor(journal: false, light: false), 73);
    expect(picture(20).dimFor(journal: false, light: true), 50);
    expect(picture(85).dimFor(journal: false, light: false), 85);
  });

  group('the readable level', () {
    Uint8List pixels(double white) => Uint8List.fromList([
          for (var i = 0; i < 1000; i++)
            ...i < white * 1000 ? [255, 255, 255, 255] : [0, 0, 0, 255],
        ]);

    test('covers white in the dark theme and black in the light one', () {
      expect(readableDim(pixels(1)), (dark: 73, light: 40));
      expect(readableDim(pixels(0)), (dark: 40, light: 89));
    });

    test('ignores a few bright or dark spots', () {
      expect(readableDim(pixels(0.10)), (dark: 73, light: 89));
      expect(readableDim(pixels(0.01)), (dark: 40, light: 89));
      expect(readableDim(pixels(0.99)), (dark: 73, light: 40));
    });
  });
}
