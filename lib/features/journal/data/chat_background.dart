import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers/auth_provider.dart';
import 'chat_background_stub.dart'
    if (dart.library.io) 'chat_background_io.dart';
import 'chat_providers.dart';

const showTextKey = 'notify_show_text';
const notesKey = 'notify_notes';
const newsKey = 'notify_news';
const promptsKey = 'notify_prompts';

/// Where the app notes the last change it had of the notes.
String notesSeenKey(int userId) => 'notes_seen_$userId';
const _stayConnectedKey = 'notify_stay_connected';
const _batteryAskedKey = 'notify_battery_asked';

/// The connection that stays open while the app is closed, for notifications
/// without Google's service. Only Android allows it.
abstract interface class ChatBackground {
  bool get supported;

  Future<void> start();

  Future<void> stop();

  /// Only one of the two connects: the app while it is in front, or this.
  void setAppInFront(bool inFront);

  /// Whether battery saving leaves the connection alone.
  Future<bool> get isExemptFromBatterySaving;

  Future<void> askForExemption();
}

final chatBackgroundProvider =
    Provider<ChatBackground>((ref) => createChatBackground());

class ChatNotificationSettings {
  const ChatNotificationSettings({
    this.showText = false,
    this.notes = true,
    this.news = true,
    this.prompts = true,
    this.stayConnected = false,
    this.batterySaved = false,
  });

  final bool showText;

  /// Tasks the user is given, and replies to their comments.
  final bool notes;

  /// What the partner does in the other parts of the app.
  final bool news;

  /// The question of the day, each morning.
  final bool prompts;

  /// False where it is not supported.
  final bool stayConnected;

  /// Battery saving may delay messages.
  final bool batterySaved;
}

final chatNotificationsProvider =
    StateNotifierProvider<ChatNotifications, ChatNotificationSettings>((ref) {
  final auth = ref.watch(authStateProvider);
  final signedIn =
      ref.watch(chatSyncProvider.select((sync) => sync.valueOrNull != null));
  final notifications = ChatNotifications(ref.watch(chatBackgroundProvider));
  if (signedIn) {
    notifications.start();
  } else if (!auth.isLoading && !auth.isAuthenticated) {
    notifications.stop();
  }
  return notifications;
});

class ChatNotifications extends StateNotifier<ChatNotificationSettings> {
  ChatNotifications(this._background) : super(const ChatNotificationSettings());

  final ChatBackground _background;

  bool get canStayConnected => _background.supported;

  Future<void> start() async {
    await refresh();
    if (mounted && state.stayConnected) await _background.start();
  }

  Future<void> stop() async {
    if (_background.supported) await _background.stop();
  }

  /// Also after the user comes back from the system's settings.
  Future<void> refresh() async {
    final prefs = await SharedPreferences.getInstance();
    final stays =
        _background.supported && (prefs.getBool(_stayConnectedKey) ?? true);
    final saved = stays && !await _background.isExemptFromBatterySaving;
    if (!mounted) return;
    state = ChatNotificationSettings(
      showText: prefs.getBool(showTextKey) ?? false,
      notes: prefs.getBool(notesKey) ?? true,
      news: prefs.getBool(newsKey) ?? true,
      prompts: prefs.getBool(promptsKey) ?? true,
      stayConnected: stays,
      batterySaved: saved,
    );
  }

  Future<void> setShowText(bool value) => _set(showTextKey, value);

  Future<void> setNotes(bool value) => _set(notesKey, value);

  Future<void> setNews(bool value) => _set(newsKey, value);

  Future<void> setPrompts(bool value) => _set(promptsKey, value);

  Future<void> setStayConnected(bool value) async {
    await _set(_stayConnectedKey, value);
    await (value ? _background.start() : _background.stop());
  }

  Future<void> _set(String key, bool value) async {
    await (await SharedPreferences.getInstance()).setBool(key, value);
    await refresh();
  }

  /// True once, if battery saving is in the way.
  Future<bool> shouldAskAboutBattery() async {
    await refresh();
    if (!mounted || !state.batterySaved) return false;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_batteryAskedKey) ?? false) return false;
    return prefs.setBool(_batteryAskedKey, true);
  }

  Future<void> askForExemption() async {
    await _background.askForExemption();
    await refresh();
  }
}
