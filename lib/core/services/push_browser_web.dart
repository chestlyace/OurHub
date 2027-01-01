import 'dart:js_interop';

import 'push_browser.dart';

PushBrowser createPushBrowser() => _WebPushBrowser();

/// Defined in web/push.js.
@JS('twofoldPush')
external _TwofoldPush get _push;

extension type _TwofoldPush(JSObject _) implements JSObject {
  external bool get supported;
  external bool get blocked;
  external JSPromise<JSString?> current();
  external JSPromise<JSString?> subscribe(String publicKey);
  external JSPromise<JSAny?> unsubscribe();
  external void onChatTap(JSFunction open);
}

class _WebPushBrowser implements PushBrowser {
  @override
  bool get isBrowser => true;

  @override
  bool get supported => _push.supported;

  @override
  bool get blocked => _push.blocked;

  @override
  Future<String?> current() async => (await _push.current().toDart)?.toDart;

  @override
  Future<String?> subscribe(String publicKey) async =>
      (await _push.subscribe(publicKey).toDart)?.toDart;

  @override
  Future<void> unsubscribe() => _push.unsubscribe().toDart;

  @override
  void onChatTap(void Function() open) => _push.onChatTap(open.toJS);
}
