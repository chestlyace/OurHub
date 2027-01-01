import 'push_browser.dart';

PushBrowser createPushBrowser() => _NoBrowser();

class _NoBrowser implements PushBrowser {
  @override
  bool get isBrowser => false;

  @override
  bool get supported => false;

  @override
  bool get blocked => false;

  @override
  Future<String?> current() async => null;

  @override
  Future<String?> subscribe(String publicKey) async => null;

  @override
  Future<void> unsubscribe() async {}

  @override
  void onTap(void Function(String tag) open) {}
}
