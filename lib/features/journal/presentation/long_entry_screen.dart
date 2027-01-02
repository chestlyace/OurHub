import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/theme/app_theme.dart';
import '../../../shared/widgets/neu_button.dart';
import '../../../shared/widgets/neu_well.dart';
import '../data/chat_providers.dart';
import '../data/photo_picker.dart';
import '../domain/chat_message.dart';
import '../../../shared/dates.dart';
import '../../wallpapers/presentation/wallpaper_backdrop.dart';
import 'widgets/composer.dart';
import 'widgets/emoji_text.dart';
import 'widgets/mood_chips.dart';

/// A whole page for longer writing. It becomes a message like any other.
class LongEntryScreen extends ConsumerStatefulWidget {
  const LongEntryScreen({super.key});

  @override
  ConsumerState<LongEntryScreen> createState() => _LongEntryScreenState();
}

class _LongEntryScreenState extends ConsumerState<LongEntryScreen> {
  final _text = EmojiEditingController();
  final _photos = <Attachment>[];
  Attachment? _voice;
  String? _mood;
  bool _sending = false;

  bool get _isEmpty =>
      Draft(text: _text.text, mood: _mood, images: _photos, voice: _voice)
          .isEmpty;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _addPhotos() async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final photos = await ref.read(photoPickerProvider).choose();
      if (!mounted) return;
      setState(() => _photos.addAll(photos.take(maxPhotos - _photos.length)));
    } catch (e) {
      debugPrint('Could not add photos: $e');
      messenger.showSnackBar(
          const SnackBar(content: Text('Could not open that photo.')));
    }
  }

  Future<void> _send() async {
    if (_isEmpty || _sending) return;
    _sending = true;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final sync = await ref.read(chatSyncProvider.future);
      await sync!.send(Draft(
          text: _text.text, mood: _mood, images: _photos, voice: _voice));
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      debugPrint('Could not save an entry: $e');
      messenger.showSnackBar(const SnackBar(
          content: Text('Could not save this entry on your device.')));
    } finally {
      _sending = false;
    }
  }

  Future<void> _close() async {
    if (_isEmpty) return Navigator.of(context).pop();
    final discard = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: NeuColors.surfaceContainerHigh,
        title: const Text('Discard this entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep writing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Discard',
                style: TextStyle(color: NeuColors.error)),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: WallpaperBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          NeuButton(
                            onTap: _close,
                            label: 'Close',
                            child: Icon(Icons.close,
                                color: NeuColors.onSurface),
                          ),
                          const SizedBox(width: 16),
                          Text('Long entry',
                              style: AppTextStyles.headlineLgMobile
                                  .copyWith(color: NeuColors.onSurface)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      MoodChips(
                        selected: _mood,
                        onChanged: (mood) => setState(() => _mood = mood),
                      ),
                      const SizedBox(height: 12),
                      Expanded(
                        child: NeuWell(
                          borderRadius: 24,
                          padding: const EdgeInsets.all(20),
                          child: TextField(
                            controller: _text,
                            autofocus: true,
                            maxLines: null,
                            expands: true,
                            textAlignVertical: TextAlignVertical.top,
                            textCapitalization: TextCapitalization.sentences,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(maxMessageLength),
                            ],
                            onChanged: (_) => setState(() {}),
                            style: AppTextStyles.bodyLg
                                .copyWith(color: NeuColors.onSurface),
                            decoration: InputDecoration.collapsed(
                              hintText: "What's on your mind?",
                              hintStyle: AppTextStyles.bodyLg
                                  .copyWith(color: NeuColors.onSurfaceVariant),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_photos.isNotEmpty)
                        PhotoStrip(
                          photos: _photos,
                          onRemove: (i) => setState(() => _photos.removeAt(i)),
                        ),
                      RecordingBar(
                        onRecorded: (voice) => setState(() => _voice = voice),
                        showMic: _isEmpty || _voice == null && _text.text.isEmpty,
                        action: SendButton(onTap: _send),
                        child: Row(
                          children: [
                            IconButton(
                              onPressed: _addPhotos,
                              tooltip: 'Add photos',
                              icon: const Icon(Icons.image_outlined),
                            ),
                            if (_voice case final voice?)
                              InputChip(
                                avatar: const Icon(Icons.mic, size: 16),
                                label: Text(
                                    'Voice note ${formatLength(voice.voice!.duration)}'),
                                onDeleted: () => setState(() => _voice = null),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
