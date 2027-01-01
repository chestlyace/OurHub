import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../data/chat_providers.dart';
import '../../data/media_store.dart';
import '../../domain/chat_message.dart';
import 'photo_viewer.dart';

/// One photo that fills its box. Tries again when it could not be loaded and
/// the connection returns, or on a tap.
class ChatPhoto extends ConsumerStatefulWidget {
  const ChatPhoto({
    super.key,
    required this.photoRef,
    this.variant = MediaVariant.preview,
    this.fit = BoxFit.cover,
    this.onTap,
  });

  final String photoRef;
  final MediaVariant variant;
  final BoxFit fit;
  final VoidCallback? onTap;

  @override
  ConsumerState<ChatPhoto> createState() => _ChatPhotoState();
}

class _ChatPhotoState extends ConsumerState<ChatPhoto> {
  int _attempt = 0;
  bool _failed = false;

  void _retry() => setState(() {
        _attempt++;
        _failed = false;
      });

  @override
  Widget build(BuildContext context) {
    ref.listen(chatConnectionProvider.select((c) => c.connected),
        (_, connected) {
      if (connected && _failed) _retry();
    });
    return GestureDetector(
      onTap: () => _failed ? _retry() : widget.onTap?.call(),
      child: ColoredBox(
        color: widget.variant == MediaVariant.preview
            ? NeuColors.surfaceContainerLow
            : Colors.transparent,
        child: Image(
          key: ValueKey(_attempt),
          image: ChatImage(
              ref.watch(mediaStoreProvider), widget.photoRef, widget.variant),
          fit: widget.fit,
          width: double.infinity,
          height: double.infinity,
          gaplessPlayback: true,
          semanticLabel: 'Photo',
          errorBuilder: (_, _, _) {
            _failed = true;
            return const Center(
              child: Icon(Icons.refresh,
                  color: NeuColors.onSurfaceVariant,
                  semanticLabel: 'Load the photo again'),
            );
          },
        ),
      ),
    );
  }
}

/// The photos of a message. Their size is known before they are loaded, so
/// nothing moves when they appear.
class MessagePhotos extends ConsumerWidget {
  const MessagePhotos({super.key, required this.message});

  final ChatMessage message;

  static const _shown = 4;
  static const _gap = 2.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photos = message.imageRefs;
    void open(int index) =>
        PhotoViewer.show(context, photos: photos, initialIndex: index);

    final Widget content;
    if (photos.length == 1) {
      final size = message.imageSizes.firstOrNull;
      content = AspectRatio(
        aspectRatio: size == null || size.height == 0
            ? 4 / 3
            : (size.width / size.height).clamp(0.7, 1.8),
        child: ChatPhoto(photoRef: photos.single, onTap: () => open(0)),
      );
    } else {
      final rows = (photos.length.clamp(0, _shown) + 1) ~/ 2;
      content = Column(
        children: [
          for (var row = 0; row < rows; row++)
            Padding(
              padding: EdgeInsets.only(top: row == 0 ? 0 : _gap),
              child: AspectRatio(
                // A last photo without a neighbor gets the whole row.
                aspectRatio: 2,
                child: Row(
                  children: [
                    for (var i = row * 2;
                        i < row * 2 + 2 && i < photos.length;
                        i++) ...[
                      if (i.isOdd) const SizedBox(width: _gap),
                      Expanded(
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            ChatPhoto(
                                photoRef: photos[i], onTap: () => open(i)),
                            if (i == _shown - 1 && photos.length > _shown)
                              IgnorePointer(
                                child: ColoredBox(
                                  color: Colors.black54,
                                  child: Center(
                                    child: Text(
                                      '+${photos.length - _shown}',
                                      style: AppTextStyles.headlineMd
                                          .copyWith(color: Colors.white),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Stack(
        children: [
          content,
          if (message.isPending)
            Positioned.fill(child: _UploadProgress(localId: message.localId)),
        ],
      ),
    );
  }
}

class _UploadProgress extends ConsumerWidget {
  const _UploadProgress({required this.localId});

  final String localId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(chatSyncProvider).valueOrNull;
    if (sync == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: sync.uploads,
      builder: (context, uploads, _) => switch (uploads[localId]) {
        null => const SizedBox.shrink(),
        final progress => Center(
            child: Container(
              width: 44,
              height: 44,
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(
                  color: Colors.black54, shape: BoxShape.circle),
              child: CircularProgressIndicator(
                value: progress,
                strokeWidth: 2.5,
                color: Colors.white,
                semanticsLabel: 'Sending',
              ),
            ),
          ),
      },
    );
  }
}
