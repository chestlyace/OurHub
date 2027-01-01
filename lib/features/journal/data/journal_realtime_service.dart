import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// The live connection to the server. It reconnects by itself.
class JournalRealtimeService {
  JournalRealtimeService({
    required this.baseUrl,
    required this.readToken,
    required this.renewToken,
    required this.onMessage,
    this.firstDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(seconds: 30),
  });

  static const _tokenRefused = 4001;
  static const _noCouple = 4004;
  static const _typingInterval = Duration(seconds: 3);

  // The server asks for a sign of life every 25 seconds while the app is in
  // front, and every 4 minutes otherwise.
  static const _activeSilence = Duration(seconds: 45);
  static const _idleSilence = Duration(minutes: 9);

  final String baseUrl;

  /// The current access token, or null once signed out.
  final Future<String?> Function() readToken;
  final Future<void> Function() renewToken;

  /// Gets every message, starting with `ready` after each (re)connection.
  final void Function(Map<String, dynamic> message) onMessage;
  final Duration firstDelay;

  /// The longest time between two attempts.
  final Duration maxDelay;

  final connected = ValueNotifier(false);

  WebSocketChannel? _channel;
  Timer? _reconnectTimer;
  Timer? _silenceTimer;
  DateTime _heardAt = DateTime(0);
  int _failures = 0;
  bool _connecting = false;
  bool _disposed = false;
  bool _active = false;
  DateTime? _typingSent;
  Map<String, dynamic>? _note;

  /// Connects now, unless it is connected or about to be.
  Future<void> connect() async {
    if (_disposed || _connecting || _channel != null) return;
    _reconnectTimer?.cancel();
    _connecting = true;
    try {
      final token = await readToken();
      if (token == null || _disposed) return;
      final channel = WebSocketChannel.connect(
          Uri.parse('${baseUrl.replaceFirst('http', 'ws')}/ws/journal'));
      try {
        await channel.ready.timeout(const Duration(seconds: 10));
      } catch (_) {
        channel.sink.close().ignore();
        return _scheduleReconnect();
      }
      if (_disposed) {
        channel.sink.close();
        return;
      }
      _channel = channel;
      _heardAt = DateTime.now();
      _silenceTimer ??=
          Timer.periodic(const Duration(seconds: 10), (_) => _checkSilence());
      channel.stream.listen(
        (data) {
          if (channel == _channel) _onMessage(data);
        },
        onError: (_) {},
        onDone: () {
          if (channel == _channel) _onClosed(channel.closeCode);
        },
      );
      channel.sink.add(jsonEncode({'token': token}));
    } finally {
      _connecting = false;
    }
  }

  /// Replaces a connection that may have been cut without notice.
  Future<void> reconnect() async {
    disconnect();
    await connect();
  }

  /// Closes the connection until the next [connect].
  void disconnect() {
    _reconnectTimer?.cancel();
    _silenceTimer?.cancel();
    _silenceTimer = null;
    _failures = 0;
    final channel = _channel;
    if (channel == null) return;
    _channel = null;
    connected.value = false;
    channel.sink.close().ignore();
  }

  void _checkSilence() {
    final silence = DateTime.now().difference(_heardAt);
    if (_channel != null &&
        silence > (_active ? _activeSilence : _idleSilence)) {
      reconnect();
    }
  }

  /// Whether the app is open in front of the user.
  void setActive(bool active) {
    _active = active;
    if (connected.value) _send({'active': active});
  }

  /// Call on every key press. Most calls are not passed on.
  void typing() {
    final now = DateTime.now();
    final last = _typingSent;
    if (!connected.value ||
        (last != null && now.difference(last) < _typingInterval)) {
      return;
    }
    _typingSent = now;
    _send({'typing': true});
  }

  /// Says which note is open. Said again after each new connection.
  void showNote(Map<String, dynamic>? note) {
    _note = note;
    if (connected.value) _send({'note': note});
  }

  void _send(Map<String, Object?> message) =>
      _channel?.sink.add(jsonEncode(message));

  void _onMessage(dynamic data) {
    if (_disposed) return;
    _heardAt = DateTime.now();
    final message = jsonDecode(data as String) as Map<String, dynamic>;
    if (message['type'] == 'ping') return _send({'pong': true});
    if (message['type'] == 'ready') {
      _failures = 0;
      connected.value = true;
      if (_active) _send({'active': true});
      if (_note != null) _send({'note': _note});
    }
    onMessage(message);
  }

  Future<void> _onClosed(int? code) async {
    _channel = null;
    if (_disposed) return;
    connected.value = false;
    if (code == _noCouple) return;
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
    final delay = firstDelay * pow(2, min(_failures, 10));
    _reconnectTimer = Timer(delay < maxDelay ? delay : maxDelay, connect);
    _failures++;
  }

  void dispose() {
    _disposed = true;
    _reconnectTimer?.cancel();
    _silenceTimer?.cancel();
    _channel?.sink.close();
    connected.dispose();
  }
}
