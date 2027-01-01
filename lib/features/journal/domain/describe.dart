import 'chat_message.dart';
import 'moods.dart';

/// A short description of a message, for quotes, search results and
/// notifications.
String describe(ChatMessage message) => switch (message) {
      ChatMessage(text: != '') => message.text.replaceAll('\n', ' '),
      ChatMessage(voiceRef: != null) => 'Voice note',
      ChatMessage(imageRefs: [_, _, ...]) =>
        '${message.imageRefs.length} photos',
      ChatMessage(imageRefs: [_]) => 'Photo',
      _ => moods[message.mood]?.label ?? '',
    };
