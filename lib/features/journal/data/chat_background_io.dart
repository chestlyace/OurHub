import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    hide NotificationVisibility;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/reminder_service.dart';
import '../../news/data/background_news.dart';
import '../../news/data/news_providers.dart' show newsSeenKey;
import '../../notes/data/background_notes.dart';
import '../../notes/data/notes_api.dart';
import '../../notes/domain/note_reminders.dart';
import 'background_chat.dart';
import 'chat_api.dart';
import 'chat_background.dart';
import 'journal_realtime_service.dart';

ChatBackground createChatBackground() => _AndroidBackground();

class _AndroidBackground implements ChatBackground {
  static const _serviceId = 2000;

  @override
  final supported = Platform.isAndroid;

  @override
  Future<void> start() async {
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'connection',
        channelName: 'Connection',
        channelDescription:
            'Shown while Twofold waits for messages. You can hide it.',
        channelImportance: NotificationChannelImportance.MIN,
        priority: NotificationPriority.MIN,
        visibility: NotificationVisibility.VISIBILITY_SECRET,
      ),
      iosNotificationOptions: const IOSNotificationOptions(),
      foregroundTaskOptions: ForegroundTaskOptions(
        // Only looks at the clock. The server keeps the connection alive, which
        // lets the phone sleep in between.
        eventAction: ForegroundTaskEventAction.repeat(60000),
        autoRunOnBoot: true,
        autoRunOnMyPackageReplaced: true,
        allowWakeLock: false,
      ),
    );
    if (await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.startService(
      serviceId: _serviceId,
      serviceTypes: [ForegroundServiceTypes.specialUse],
      notificationTitle: 'Connected',
      notificationText: 'Waiting for messages',
      notificationIcon: const NotificationIcon(metaDataName: 'notification_icon'),
      callback: runChatService,
    );
  }

  @override
  Future<void> stop() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }

  @override
  void setAppInFront(bool inFront) {
    if (supported) FlutterForegroundTask.sendDataToTask(inFront);
  }

  @override
  Future<bool> get isExemptFromBatterySaving =>
      FlutterForegroundTask.isIgnoringBatteryOptimizations;

  @override
  Future<void> askForExemption() =>
      FlutterForegroundTask.requestIgnoreBatteryOptimization();
}

@pragma('vm:entry-point')
void runChatService() =>
    FlutterForegroundTask.setTaskHandler(_ChatServiceHandler());

class _ChatServiceHandler extends TaskHandler {
  static const _channel = NotificationDetails(
    android: AndroidNotificationDetails(
      'messages',
      'Messages',
      channelDescription: 'New messages from your partner',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.message,
    ),
  );

  static const _notesChannel = NotificationDetails(
    android: AndroidNotificationDetails(
      'notes',
      'Notes',
      channelDescription: 'Tasks you are given, and replies to your comments',
    ),
  );

  static const _newsChannel = NotificationDetails(
    android: AndroidNotificationDetails(
      'news',
      'From your partner',
      channelDescription:
          'When your partner prays, adds an event or thinks of you',
    ),
  );

  final _notifications = FlutterLocalNotificationsPlugin();
  final _dio = createApiDio(onSessionExpired: () {});
  BackgroundChat? _chat;

  /// The app changes these outside this isolate.
  Future<SharedPreferences> _prefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    return prefs;
  }

  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {
    await _notifications.initialize(
        settings: const InitializationSettings(
            android: AndroidInitializationSettings('@drawable/ic_notification')));
    final prefs = await _prefs();
    final userId = prefs.getInt('user_id');
    if (userId == null) return;
    final newestKey = 'notified_$userId';
    Future<bool> showsText() async =>
        (await _prefs()).getBool(showTextKey) ?? false;
    _chat = BackgroundChat(
      api: ChatApi(_dio),
      myId: userId,
      createService: (onMessage) => JournalRealtimeService(
        baseUrl: AppConfig.apiBaseUrl,
        readToken: () async => (await _prefs()).getString('access_token'),
        // Every half hour, when the server ends the connection with the token.
        renewToken: () => _dio.get<void>('/couples/me'),
        onMessage: onMessage,
        maxDelay: const Duration(minutes: 4),
      ),
      showsText: showsText,
      show: (title, body) => _notifications.show(
        id: chatNotificationId,
        title: title,
        body: body,
        notificationDetails: _channel,
        payload: chatPayload,
      ),
      clear: () => _notifications.cancel(id: chatNotificationId),
      notes: BackgroundNotes(
        api: NotesApi(_dio),
        enabled: () async => (await _prefs()).getBool(notesKey) ?? true,
        showsText: showsText,
        lastSeen: () async => (await _prefs()).getInt(notesSeenKey(userId)),
        show: (alert, title, body) => _notifications.show(
          id: alertNotificationId(alert.rev),
          title: title,
          body: body,
          notificationDetails: _notesChannel,
          payload: notePayload(alert.pageId),
        ),
      ),
      news: BackgroundNews(
        dio: _dio,
        enabled: () async => (await _prefs()).getBool(newsKey) ?? true,
        showsText: showsText,
        lastSeen: () async => (await _prefs()).getInt(newsSeenKey(userId)),
        show: (news, text) => _notifications.show(
          id: newsNotificationId(news.id),
          title: 'Twofold',
          body: text,
          notificationDetails: _newsChannel,
          payload: news.tag,
        ),
      ),
      newest: prefs.getInt(newestKey),
      onNewest: (id) => prefs.setInt(newestKey, id),
    );
    await _checkApp();
  }

  /// In case the app was closed without saying so.
  Future<void> _checkApp() async =>
      _chat?.setAppInFront(await FlutterForegroundTask.isAppOnForeground);

  @override
  void onReceiveData(Object data) => _chat?.setAppInFront(data as bool);

  @override
  void onRepeatEvent(DateTime timestamp) => _checkApp();

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {
    _chat?.dispose();
    await _notifications.cancel(id: chatNotificationId);
  }
}
