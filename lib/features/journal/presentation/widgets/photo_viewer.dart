import 'package:flutter/material.dart';

import '../../../../shared/theme/app_theme.dart';
import '../../../../shared/theme/motion.dart';
import '../../data/media_store.dart';
import 'chat_photos.dart';

/// Shows photos on the whole screen, with zoom.
class PhotoViewer extends StatefulWidget {
  const PhotoViewer({
    super.key,
    required this.photos,
    required this.initialIndex,
  });

  final List<String> photos;
  final int initialIndex;

  static void show(
    BuildContext context, {
    required List<String> photos,
    required int initialIndex,
  }) {
    Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder(
        opaque: false,
        barrierColor: Colors.black,
        transitionDuration: Motion.of(context, Motion.open),
        pageBuilder: (_, _, _) =>
            PhotoViewer(photos: photos, initialIndex: initialIndex),
        transitionsBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<PhotoViewer> createState() => _PhotoViewerState();
}

class _PhotoViewerState extends State<PhotoViewer> {
  late final _controller = PageController(initialPage: widget.initialIndex);
  late int _index = widget.initialIndex;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion(
      value: systemBars(Colors.black),
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            PageView.builder(
              controller: _controller,
              itemCount: widget.photos.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => InteractiveViewer(
                maxScale: 4,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Already here, and shown until the large one is.
                    ChatPhoto(photoRef: widget.photos[i], fit: BoxFit.contain),
                    ChatPhoto(
                      photoRef: widget.photos[i],
                      variant: MediaVariant.original,
                      fit: BoxFit.contain,
                    ),
                  ],
                ),
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      tooltip: 'Close',
                      style: IconButton.styleFrom(
                          backgroundColor: Colors.black45),
                      icon: const Icon(Icons.close, color: Colors.white),
                    ),
                    if (widget.photos.length > 1)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.black45,
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          '${_index + 1} / ${widget.photos.length}',
                          style:
                              const TextStyle(color: Colors.white, fontSize: 14),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
