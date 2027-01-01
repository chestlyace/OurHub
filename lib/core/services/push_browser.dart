import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'push_browser_stub.dart'
    if (dart.library.js_interop) 'push_browser_web.dart';

/// Push notification support of the browser the app runs in. Subscriptions are
/// JSON strings in the form `POST /push/subscriptions` expects.
abstract interface class PushBrowser {
  /// False in the phone app, which uses local notifications instead.
  bool get isBrowser;

  bool get supported;

  /// The user refused notifications; only browser settings can undo that.
  bool get blocked;

  Future<String?> current();

  /// Must be called straight from a tap, or iPhones refuse to ask for
  /// permission. Null when the user doesn't allow notifications.
  Future<String?> subscribe(String publicKey);

  Future<void> unsubscribe();

  /// Calls [open] with the tag of a notification that the user taps.
  void onTap(void Function(String tag) open);
}

final pushBrowserProvider = Provider<PushBrowser>((ref) => createPushBrowser());
