import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

class MediaCacheService {
  MediaCacheService(this._dio, {this.hasFileSystem = !kIsWeb});

  final Dio _dio;

  /// False in browsers, which cache media themselves and play it from its URL.
  final bool hasFileSystem;
  Directory? _cacheDir;

  Future<Directory> _getCacheDir() async {
    if (_cacheDir != null) return _cacheDir!;
    final appDir = await getApplicationDocumentsDirectory();
    _cacheDir = Directory('${appDir.path}/media_cache');
    if (!await _cacheDir!.exists()) {
      await _cacheDir!.create(recursive: true);
    }
    return _cacheDir!;
  }

  String _urlHash(String url) {
    return md5.convert(utf8.encode(url)).toString();
  }

  String _extensionFromUrl(String url) {
    final path = Uri.parse(url).path.toLowerCase();
    if (path.endsWith('.m4a') || path.endsWith('.aac') || path.endsWith('.mp4')) {
      return '.m4a';
    }
    if (path.endsWith('.webp')) return '.webp';
    if (path.endsWith('.png')) return '.png';
    return '.jpg';
  }

  Future<bool> isCached(String url) async {
    if (!hasFileSystem) return true;
    final dir = await _getCacheDir();
    final ext = _extensionFromUrl(url);
    final file = File('${dir.path}/${_urlHash(url)}$ext');
    return file.existsSync();
  }

  Future<String?> getLocalPath(String url) async {
    if (!hasFileSystem) return null;
    final dir = await _getCacheDir();
    final ext = _extensionFromUrl(url);
    final file = File('${dir.path}/${_urlHash(url)}$ext');
    if (file.existsSync()) return file.path;
    return null;
  }

  /// Returns file size in bytes via HEAD request, or null on failure.
  Future<int?> getFileSize(String url) async {
    try {
      final response = await _dio.head(url);
      final contentLength = response.headers.value('content-length');
      if (contentLength != null) {
        return int.tryParse(contentLength);
      }
    } catch (_) {}
    return null;
  }

  /// Downloads file to local cache. Returns local file path.
  Future<String> download(
    String url, {
    void Function(double progress)? onProgress,
  }) async {
    final dir = await _getCacheDir();
    final ext = _extensionFromUrl(url);
    final file = File('${dir.path}/${_urlHash(url)}$ext');

    if (file.existsSync()) return file.path;

    await _dio.download(
      url,
      file.path,
      onReceiveProgress: (received, total) {
        if (onProgress != null && total > 0) {
          onProgress(received / total);
        }
      },
    );

    return file.path;
  }

  /// Clear all cached media files.
  Future<void> clearCache() async {
    final dir = await _getCacheDir();
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }
}

String formatFileSize(int? bytes) {
  if (bytes == null || bytes <= 0) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

final mediaCacheServiceProvider = Provider<MediaCacheService>((ref) {
  final dio = Dio();
  return MediaCacheService(dio);
});
