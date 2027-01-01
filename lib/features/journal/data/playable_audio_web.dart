import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart';

String? _last;

/// Gives [bytes] an address the audio player can open.
Future<Uri> playableAudio(Uint8List bytes) async {
  if (_last case final last?) URL.revokeObjectURL(last);
  // WebM files start with these bytes; anything else is AAC.
  final webm = bytes.length > 3 && bytes[0] == 0x1A && bytes[1] == 0x45;
  final blob = Blob([bytes.toJS].toJS,
      BlobPropertyBag(type: webm ? 'audio/webm' : 'audio/mp4'));
  return Uri.parse(_last = URL.createObjectURL(blob));
}
