import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the server says has changed for the couple, by either of them.
enum LiveArea {
  calendar,
  prayer,
  reading,
  couple,
  question,
  wallpaper,

  /// The connection was lost for a while, so anything may have.
  everything,
}

final liveChangesProvider = Provider<LiveChanges>((ref) {
  final changes = LiveChanges();
  ref.onDispose(changes._controller.close);
  return changes;
});

class LiveChanges {
  final _controller = StreamController<LiveArea>.broadcast();

  void add(LiveArea area) => _controller.add(area);

  /// Calls [reload] when [area] changed, once for changes close together.
  void Function() listen(LiveArea area, void Function() reload) {
    Timer? wait;
    final subscription = _controller.stream.listen((changed) {
      if (changed != area && changed != LiveArea.everything) return;
      wait?.cancel();
      wait = Timer(const Duration(milliseconds: 250), reload);
    });
    return () {
      wait?.cancel();
      subscription.cancel();
    };
  }
}

extension LiveRef on Ref {
  /// Loads this provider again when [area] changed.
  void reloadOn(LiveArea area) =>
      onDispose(read(liveChangesProvider).listen(area, invalidateSelf));
}
