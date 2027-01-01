import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

/// Gives [bytes] an address the audio player can open.
Future<Uri> playableAudio(Uint8List bytes) async {
  // One file is enough, because only one voice note plays at a time. The
  // player needs a new name to notice new content.
  final dir = Directory('${(await getTemporaryDirectory()).path}/voice');
  if (await dir.exists()) await dir.delete(recursive: true);
  await dir.create(recursive: true);
  final file = File('${dir.path}/${DateTime.now().microsecondsSinceEpoch}.m4a');
  await file.writeAsBytes(bytes);
  return file.uri;
}
