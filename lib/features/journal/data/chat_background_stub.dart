import 'chat_background.dart';

ChatBackground createChatBackground() => const _NoBackground();

class _NoBackground implements ChatBackground {
  const _NoBackground();

  @override
  bool get supported => false;

  @override
  Future<void> start() async {}

  @override
  Future<void> stop() async {}

  @override
  void setAppInFront(bool inFront) {}

  @override
  Future<bool> get isExemptFromBatterySaving async => true;

  @override
  Future<void> askForExemption() async {}
}
