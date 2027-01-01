import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/journal/data/chat_background.dart' 
    show newsKey, notesKey, promptsKey, showTextKey;
import '../network/api_client_provider.dart';
import '../providers/couple_provider.dart';
import 'push_browser.dart';
import 'reminder_service.dart';

enum PushStatus {
  /// Phone app, still loading, or not set up on the server.
  hidden,
  unsupported,
  blocked,
  off,
  on,
}

/// Whether reminders can reach this device, so their controls make sense.
final remindersAvailableProvider = Provider<bool>((ref) =>
    ref.watch(reminderServiceProvider).supported ||
    ref.watch(pushRemindersProvider) == PushStatus.on);

final pushRemindersProvider =
    StateNotifierProvider<PushRemindersNotifier, PushStatus>((ref) {
  final browser = ref.watch(pushBrowserProvider);
  final notifier = PushRemindersNotifier(browser, ref.watch(apiClientProvider));
  // Reload per user, so a shared browser never keeps the last user's reminders.
  if (browser.isBrowser &&
      ref.watch(currentUserProvider.select((user) => user?.id)) != null) {
    notifier.load();
  }
  return notifier;
});

class PushRemindersNotifier extends StateNotifier<PushStatus> {
  PushRemindersNotifier(this._browser, this._dio) : super(PushStatus.hidden);

  final PushBrowser _browser;
  final Dio _dio;
  String? _publicKey;

  Future<void> load() async {
    try {
      final res = await _dio.get('/push/key');
      _publicKey = (res.data as Map<String, dynamic>)['public_key'] as String?;
      if (_publicKey == null) return;
      if (!_browser.supported) return _set(PushStatus.unsupported);
      if (_browser.blocked) return _set(PushStatus.blocked);

      final subscription = await _browser.current();
      if (subscription == null) return _set(PushStatus.off);
      await _save(subscription);
      _set(PushStatus.on);
    } catch (_) {
      // Stays hidden; the next start tries again.
    }
  }

  Future<void> enable() async {
    final subscription = await _browser.subscribe(_publicKey!);
    if (subscription == null) {
      return _set(_browser.blocked ? PushStatus.blocked : PushStatus.off);
    }
    try {
      await _save(subscription);
    } catch (_) {
      await _browser.unsubscribe();
      rethrow;
    }
    _set(PushStatus.on);
  }

  Future<void> disable() async {
    final subscription = await _browser.current();
    await _browser.unsubscribe();
    _set(PushStatus.off);
    if (subscription == null) return;
    await _dio.delete('/push/subscriptions',
        data: {'endpoint': (jsonDecode(subscription) as Map)['endpoint']});
  }

  Future<void> _save(String subscription) async {
    final prefs = await SharedPreferences.getInstance();
    await _dio.post('/push/subscriptions', data: {
      ...jsonDecode(subscription) as Map<String, dynamic>,
      'show_text': prefs.getBool(showTextKey) ?? false,
      'notes': prefs.getBool(notesKey) ?? true,
      'news': prefs.getBool(newsKey) ?? true,
      'prompts': prefs.getBool(promptsKey) ?? true,
    });
  }

  void _set(PushStatus status) {
    if (mounted) state = status;
  }
}
