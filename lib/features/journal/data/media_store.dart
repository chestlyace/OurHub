import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/api_client.dart';
import '../../../core/network/api_client_provider.dart';
import 'chat_providers.dart';
import 'chat_store.dart';

/// Forms in which the server gives out a file.
enum MediaVariant { original, preview, audio }

/// Photos and voice notes, kept on this device after the first download.
class MediaStore {
  MediaStore(this._store, this._dio, {Dio? publicFiles})
      : _public = publicFiles ?? createFileDio();

  final ChatStore _store;
  final Dio _dio;

  /// For files from before uploads were private. Those need no access token.
  final Dio _public;
  final _loading = <String, Future<Uint8List>>{};

  Future<Uint8List> load(String ref, MediaVariant variant) {
    final key = ChatStore.fileKey(ref, variant.name);
    return _loading[key] ??= _load(ref, variant, key).whenComplete(() {
      // Returning what this removes would make the download wait for itself.
      _loading.remove(key);
    });
  }

  Future<Uint8List> _load(String ref, MediaVariant variant, String key) async {
    final stored = await _store.file(key) ??
        // What was sent from this device needs no download.
        await _store.file(ChatStore.fileKey(ref, 'original'));
    if (stored != null) return stored;

    final options = Options(responseType: ResponseType.bytes);
    final response = ref.startsWith('https://')
        ? await _public.get<List<int>>(_publicUrl(ref, variant),
            options: options)
        : await _dio.get<List<int>>(
            '/journal/media/${ref.substring(ref.indexOf('/') + 1)}',
            queryParameters: {'variant': variant.name},
            options: options,
          );
    final bytes = Uint8List.fromList(response.data!);
    await _store.saveFile(key, bytes);
    return bytes;
  }

  static String _publicUrl(String url, MediaVariant variant) =>
      variant == MediaVariant.preview
          ? url.replaceFirst('/upload/', '/upload/c_limit,w_640,q_auto:low/')
          : url;
}

final mediaStoreProvider = Provider<MediaStore>((ref) =>
    MediaStore(ref.watch(chatStoreProvider), ref.watch(apiClientProvider)));

/// A photo of the chat, kept in Flutter's image cache like any other.
@immutable
class ChatImage extends ImageProvider<ChatImage> {
  const ChatImage(this.media, this.ref, this.variant, {this.covers});

  final MediaStore media;
  final String ref;
  final MediaVariant variant;

  /// It is made smaller only as long as both sides stay this long, in pixels.
  final int? covers;

  /// Photos from before sizes were limited can be very large.
  static const _maxPixels = {MediaVariant.preview: 960};

  @override
  Future<ChatImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(ChatImage key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _load(decode), scale: 1);

  Future<ui.Codec> _load(ImageDecoderCallback decode) async {
    try {
      final bytes = await media.load(ref, variant);
      final limit = _maxPixels[variant];
      return await decode(
        await ui.ImmutableBuffer.fromUint8List(bytes),
        getTargetSize: (width, height) {
          if (covers case final side? when side < min(width, height)) {
            return width < height
                ? ui.TargetImageSize(width: side)
                : ui.TargetImageSize(height: side);
          }
          return ui.TargetImageSize(
              width: limit != null && width > limit ? limit : null);
        },
      );
    } catch (_) {
      // Otherwise the failure would be remembered and never tried again.
      scheduleMicrotask(
          () => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ChatImage &&
      other.media == media &&
      other.ref == ref &&
      other.variant == variant &&
      other.covers == covers;

  @override
  int get hashCode => Object.hash(media, ref, variant, covers);
}
