import 'package:record/record.dart';

/// AAC plays everywhere, but some browsers (such as Firefox) only record Opus.
Future<AudioEncoder> pickVoiceEncoder(
  Future<bool> Function(AudioEncoder) isSupported,
) async =>
    await isSupported(AudioEncoder.aacLc)
        ? AudioEncoder.aacLc
        : AudioEncoder.opus;

/// Cloudinary converts on delivery when the extension changes. Browser
/// recordings arrive as WebM, which some Apple devices cannot play.
String playableVoiceUrl(String url) => url.endsWith('.webm')
    ? '${url.substring(0, url.length - '.webm'.length)}.m4a'
    : url;
