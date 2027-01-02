import 'dart:ui' as ui;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../routing/app_lock.dart';
import '../domain/chat_message.dart';

/// The server accepts this many photos in a message.
const maxPhotos = 10;

/// Lets the user choose or take photos, made small enough to send.
class PhotoPicker {
  const PhotoPicker(this._lock);

  final AppLock _lock;

  static const _maxSide = 2048.0;
  static const _quality = 80;

  Future<List<Attachment>> choose() async {
    final files = await _lock.errand(() => ImagePicker().pickMultiImage(
        maxWidth: _maxSide, maxHeight: _maxSide, imageQuality: _quality));
    return Future.wait(files.take(maxPhotos).map(_read));
  }

  Future<List<Attachment>> take() async =>
      [?await one(camera: true)];

  Future<Attachment?> one({required bool camera}) async {
    final file = await _lock.errand(() => ImagePicker().pickImage(
        source: camera ? ImageSource.camera : ImageSource.gallery,
        maxWidth: _maxSide,
        maxHeight: _maxSide,
        imageQuality: _quality));
    return file == null ? null : _read(file);
  }

  static Future<Attachment> _read(XFile file) async {
    final bytes = await file.readAsBytes();
    // Decoded and not only read from the header, which ignores rotation.
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    final photo = Attachment.image(bytes,
        name: file.name, width: image.width, height: image.height);
    image.dispose();
    codec.dispose();
    return photo;
  }
}

final photoPickerProvider =
    Provider<PhotoPicker>((ref) => PhotoPicker(ref.watch(appLockProvider)));
