import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart' show Options;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client_provider.dart';
import '../../../core/providers/live_changes.dart';
import '../../../core/providers/live_notifier.dart';
import '../../journal/data/chat_providers.dart';
import '../../journal/data/chat_store.dart' show ChatStore;
import '../../journal/data/media_store.dart';
import '../../journal/domain/chat_message.dart' show Attachment;
import '../domain/readable_dim.dart';
import '../domain/wallpapers.dart';

final wallpapersProvider =
    StateNotifierProvider<WallpapersNotifier, AsyncValue<Wallpapers>>(
        WallpapersNotifier.new);

final wallpaperClockProvider =
    Provider<DateTime Function()>((ref) => DateTime.now);

/// The picture of today, or null for a plain background.
final currentWallpaperProvider = Provider<Wallpaper?>((ref) {
  final wallpapers = ref.watch(wallpapersProvider).valueOrNull;
  if (wallpapers == null) return null;
  final now = ref.watch(wallpaperClockProvider)();
  if (wallpapers.nextChange(now) case final change?) {
    final wait = change.difference(now);
    const longest = Duration(days: 1);
    final timer =
        Timer(wait < longest ? wait : longest, ref.invalidateSelf);
    // Timers stand still while the device sleeps.
    final lifecycle = AppLifecycleListener(onShow: ref.invalidateSelf);
    ref.onDispose(() {
      timer.cancel();
      lifecycle.dispose();
    });
    final next = wallpapers.next(now);
    if (next != null && !next.isBuiltIn) {
      // So that it is there at midnight, also offline.
      ref
          .read(mediaStoreProvider)
          .load(next.ref, MediaVariant.original)
          .ignore();
    }
  }
  return wallpapers.at(now);
});

class WallpapersNotifier extends LiveNotifier<Wallpapers> {
  WallpapersNotifier(super.ref)
      : super(path: '/wallpapers', area: LiveArea.wallpaper);

  @override
  Wallpapers parse(Json json) => Wallpapers.fromJson(json);

  Future<void> _change(
    String method,
    String path, {
    Object? data,
    Wallpapers Function(Wallpapers value)? now,
  }) {
    final clock = ref.read(wallpaperClockProvider);
    return change<Wallpapers>(
      now: now == null ? null : (value) => now(value.from(clock())),
      send: () async {
        final response = await ref
            .read(apiClientProvider)
            .request<Json>(path, data: data, options: Options(method: method));
        return parse(response.data!);
      },
      then: (_, saved) => saved,
    );
  }

  Future<void> use(int? id) => _change('PATCH', path,
      data: {'current_id': id}, now: (value) => value.using(id));

  Future<void> setEvery(WallpaperEvery every) => _change('PATCH', path,
      data: {'every': every.name}, now: (value) => value.changing(every));

  Future<void> reorder(List<int> ids) => _change('PUT', '$path/order',
      data: {'ids': ids}, now: (value) => value.ordered(ids));

  Future<void> remove(int id) =>
      _change('DELETE', '$path/$id', now: (value) => value.without(id));

  Future<void> adjust(Wallpaper adjusted) => _change(
        'PATCH',
        '$path/${adjusted.id}',
        data: {
          'dim': adjusted.dim,
          'focus_x': adjusted.focusX,
          'focus_y': adjusted.focusY,
        },
        now: (value) => value.withPictures([
          for (final picture in value.pictures)
            picture.id == adjusted.id ? adjusted : picture
        ]),
      );

  /// Adds those that could be uploaded, and throws if one couldn't.
  Future<void> addPhotos(List<Attachment> photos) async {
    final api = ref.read(chatApiProvider);
    final store = ref.read(chatStoreProvider);
    final added = <Json>[];
    (Object, StackTrace)? failure;
    for (final photo in photos) {
      try {
        final needed = readableDim(await _small(photo.bytes));
        final uploaded =
            await api.upload(photo.bytes, name: photo.name, isImage: true);
        await store.saveFile(
            ChatStore.fileKey(uploaded, MediaVariant.original.name),
            photo.bytes);
        added.add({
          'ref': uploaded,
          'min_dim': needed.dark,
          'min_dim_light': needed.light,
        });
      } catch (error, stack) {
        failure ??= (error, stack);
      }
    }
    if (added.isNotEmpty && mounted) {
      await _change('POST', path, data: {'pictures': added});
    }
    if (failure case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
  }

  static Future<Uint8List> _small(List<int> bytes) async {
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes),
        targetWidth: 32, targetHeight: 32);
    final image = (await codec.getNextFrame()).image;
    final pixels = await image.toByteData();
    image.dispose();
    codec.dispose();
    return pixels!.buffer.asUint8List();
  }
}
