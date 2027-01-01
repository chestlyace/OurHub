import 'package:flutter_test/flutter_test.dart';
import 'package:ourhub/features/journal/data/chat_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Background implements ChatBackground {
  _Background({this.supported = true});

  @override
  final bool supported;
  bool running = false;
  bool exempt = false;

  @override
  Future<void> start() async => running = true;

  @override
  Future<void> stop() async => running = false;

  @override
  void setAppInFront(bool inFront) {}

  @override
  Future<bool> get isExemptFromBatterySaving async => exempt;

  @override
  Future<void> askForExemption() async => exempt = true;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('stays connected unless turned off, also after a restart', () async {
    final background = _Background();
    final settings = ChatNotifications(background);
    await settings.start();
    expect(background.running, isTrue);
    expect(settings.state.stayConnected, isTrue);

    await settings.setStayConnected(false);
    expect(background.running, isFalse);

    final restarted = ChatNotifications(background);
    await restarted.start();
    expect(background.running, isFalse);
    expect(restarted.state.stayConnected, isFalse);
  });

  test('asks about battery saving once, and only if it is in the way',
      () async {
    final background = _Background();
    final settings = ChatNotifications(background);
    expect(await settings.shouldAskAboutBattery(), isTrue);
    expect(await settings.shouldAskAboutBattery(), isFalse);
    expect(settings.state.batterySaved, isTrue);
    await settings.askForExemption();
    expect(settings.state.batterySaved, isFalse);
  });

  test('message text is hidden until the user wants it', () async {
    final settings = ChatNotifications(_Background());
    await settings.start();
    expect(settings.state.showText, isFalse);
    await settings.setShowText(true);
    expect(settings.state.showText, isTrue);
  });

  test('does nothing where there is no background connection', () async {
    final background = _Background(supported: false);
    final settings = ChatNotifications(background);
    await settings.start();
    expect(background.running, isFalse);
    expect(settings.state.stayConnected, isFalse);
    expect(await settings.shouldAskAboutBattery(), isFalse);
  });
}
