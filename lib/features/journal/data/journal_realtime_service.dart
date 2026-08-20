import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import '../../../core/config/app_config.dart';

class JournalRealtimeEvent {
  const JournalRealtimeEvent({
    required this.type,
    required this.entryId,
    required this.authorId,
    required this.createdAt,
  });

  final String type;
  final int entryId;
  final int authorId;
  final String createdAt;

  factory JournalRealtimeEvent.fromJson(Map<String, dynamic> json) {
    return JournalRealtimeEvent(
      type: json['type'] as String,
      entryId: json['entry_id'] as int,
      authorId: json['author_id'] as int,
      createdAt: json['created_at'] as String,
    );
  }
}

class JournalRealtimeService {
  JournalRealtimeService({required this.token})
      : _baseUrl = AppConfig.apiBaseUrl;

  final String token;
  final String _baseUrl;

  WebSocketChannel? _channel;
  Timer? _reconnectTimer;
  int _reconnectAttempts = 0;
  static const int _maxReconnectDelay = 32;
  final StreamController<JournalRealtimeEvent> _controller =
      StreamController<JournalRealtimeEvent>.broadcast();

  Stream<JournalRealtimeEvent> get events => _controller.stream;

  void connect() {
    final wsUrl = _baseUrl.replaceFirst('http', 'ws');
    final uri = Uri.parse('$wsUrl/ws/journal?token=$token');

    _channel = WebSocketChannel.connect(uri);

    _channel!.stream.listen(
      (data) {
        _reconnectAttempts = 0;
        try {
          final json = jsonDecode(data as String) as Map<String, dynamic>;
          final event = JournalRealtimeEvent.fromJson(json);
          _controller.add(event);
        } catch (_) {
          // Ignore malformed messages
        }
      },
      onError: (_) => _scheduleReconnect(),
      onDone: _scheduleReconnect,
    );
  }

  void _scheduleReconnect() {
    final delay = Duration(
      seconds: (1 << _reconnectAttempts).clamp(1, _maxReconnectDelay),
    );
    _reconnectAttempts++;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(delay, connect);
  }

  void dispose() {
    _reconnectTimer?.cancel();
    _channel?.sink.close();
    _controller.close();
  }
}

final journalRealtimeProvider = StreamProvider<JournalRealtimeEvent>((ref) async* {
  final prefs = await SharedPreferences.getInstance();
  final token = prefs.getString('access_token');
  if (token == null) return;

  final service = JournalRealtimeService(token: token);
  service.connect();

  ref.onDispose(service.dispose);

  yield* service.events;
});
