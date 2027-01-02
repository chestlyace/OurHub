import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/chat_providers.dart';

/// Fills its box with a photo, and shows nothing without it. It tries again when
/// the connection returns or the app is opened again.
class StoredPhoto extends ConsumerStatefulWidget {
  const StoredPhoto({
    super.key,
    required this.image,
    this.alignment = Alignment.center,
  });

  final ImageProvider image;
  final Alignment alignment;

  @override
  ConsumerState<StoredPhoto> createState() => _StoredPhotoState();
}

class _StoredPhotoState extends ConsumerState<StoredPhoto> {
  int _attempt = 0;
  bool _failed = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onShow: _retry);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _retry() {
    if (!_failed) return;
    setState(() {
      _attempt++;
      _failed = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(chatConnectionProvider.select((c) => c.connected),
        (_, connected) {
      if (connected) _retry();
    });
    return Image(
      key: ValueKey(_attempt),
      image: widget.image,
      fit: BoxFit.cover,
      alignment: widget.alignment,
      gaplessPlayback: true,
      excludeFromSemantics: true,
      errorBuilder: (_, _, _) {
        _failed = true;
        return const SizedBox.expand();
      },
    );
  }
}
