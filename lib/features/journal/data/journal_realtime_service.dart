import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/api_client_provider.dart';
import '../../../core/providers/auth_provider.dart';

class JournalRealtimeEvent {
  const JournalRealtimeEvent({required this.type, this.entryId});

  /// `new_entry`, or `reconnected` when entries may have been missed.
  final String type;
  final int? entryId;
}

class JournalRealtimeService {
  JournalRealtimeService({
    required this.baseUrl,
    required this.readToken,
    required this.renewToken,
    this.firstDelay = const Duration(seconds: 1),
  });

  static const _tokenRefused = 4001;
  static const _noCouple = 4004;

  final String baseUrl;

  /// The current access token, or null once signed out.
  final Future<String?> Function() readToken;
  final Future<void> Function() renewToken;
  final Duration firstDelay;

  final _controller = StreamController<JournalRealtimeEvent>.broadcast();
  WebSocketChannel? _channel;
  Timer? _reconnectTimer;
  int _failures = 0;
  bool _wasConnected = false;
  bool _disposed = false;

  Stream<JournalRealtimeEvent> get events => _controller.stream;

  Future<void> connect() async {
    final token = await readToken();
    if (token == null || _disposed) return;

    final channel = WebSocketChannel.connect(
        Uri.parse('${baseUrl.replaceFirst('http', 'ws')}/ws/journal'));
    _channel = channel;
    try {
      await channel.ready;
    } catch (_) {
      return _scheduleReconnect();
    }
    if (_disposed) {
      channel.sink.close();
      return;
    }
    channel.stream.listen(
      _onMessage,
      onError: (_) {},
      onDone: () => _onClosed(channel.closeCode),
    );
    channel.sink.add(jsonEncode({'token': token}));
  }

  void _onMessage(dynamic data) {
    if (_disposed) return;
    final message = jsonDecode(data as String) as Map<String, dynamic>;
    switch (message['type']) {
      case 'ready':
        _failures = 0;
        if (_wasConnected) {
          _controller.add(const JournalRealtimeEvent(type: 'reconnected'));
        }
        _wasConnected = true;
      case 'new_entry':
        _controller.add(JournalRealtimeEvent(
            type: 'new_entry', entryId: message['entry_id'] as int));
    }
  }

  Future<void> _onClosed(int? code) async {
    if (_disposed || code == _noCouple) return;
    if (code == _tokenRefused) {
      try {
        await renewToken();
      } catch (_) {
        // The next attempt tries again.
      }
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(firstDelay * pow(2, min(_failures, 5)), connect);
    _failures++;
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _controller.close();
  }
}

final journalRealtimeProvider = StreamProvider<JournalRealtimeEvent>((ref) {
  final userId = ref.watch(authStateProvider.select((auth) => auth.userId));
  if (userId == null) return const Stream.empty();

  final service = JournalRealtimeService(
    baseUrl: AppConfig.apiBaseUrl,
    readToken: () async =>
        (await SharedPreferences.getInstance()).getString('access_token'),
    // Any request renews an expired token.
    renewToken: () => ref.read(apiClientProvider).get('/couples/me'),
  );
  ref.onDispose(service.dispose);
  service.connect();
  return service.events;
});
