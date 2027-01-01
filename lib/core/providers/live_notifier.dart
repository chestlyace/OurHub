import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../network/api_client_provider.dart';
import 'auth_provider.dart';
import 'live_changes.dart';

typedef Json = Map<String, dynamic>;

/// Something of the couple that a screen shows.
///
/// It appears at once from the copy this device kept, then as the server has
/// it, and again whenever the other one changes it. A change you make shows
/// immediately; if it can't be saved it is taken back, and [change] throws so
/// that the screen can say so.
abstract class LiveNotifier<S> extends StateNotifier<AsyncValue<S>> {
  LiveNotifier(this.ref, {required this.path, required LiveArea area})
      : super(AsyncValue<S>.loading()) {
    _stopListening = ref.read(liveChangesProvider).listen(area, load);
    _start();
  }

  final Ref ref;
  final String path;
  late final void Function() _stopListening;

  S parse(Json json);

  /// What to ask for, where that isn't always the same.
  Json get query => const {};

  /// Whether this device keeps a copy.
  bool get keepsCopy => true;

  /// Called with everything the server confirmed, such as to set reminders.
  void onConfirmed(S value) {}

  S? _confirmed;
  final _pending = <S Function(S)>[];
  Future<void> _saving = Future.value();
  Future<void>? _loading;
  int _changes = 0;
  bool _again = false;

  Dio get _dio => ref.read(apiClientProvider);

  /// Keeps the person it was made for, whoever signs in meanwhile.
  late final _copyKey =
      '$savedPrefix${ref.read(authStateProvider).userId}$path';

  Future<void> _start() async {
    final key = _copyKey;
    unawaited(load());
    if (!keepsCopy) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || state.hasValue) return;
    final copy = prefs.getString(key);
    if (copy == null) return;
    try {
      _confirmed = parse(jsonDecode(copy) as Json);
      _show();
    } catch (_) {
      // Written by another version of the app.
      await prefs.remove(key);
    }
  }

  /// Asks the server again, quietly: what is shown stays until the answer.
  Future<void> load() {
    if (_loading case final loading?) {
      _again = true;
      return loading;
    }
    return _loading = _load().whenComplete(() {
      _loading = null;
      // Asked for after the last answer, or while one failed.
      if (_again && mounted) unawaited(load());
    });
  }

  /// The same, for someone who pulled the page down: throws when it fails.
  Future<void> refresh() async {
    await load();
    if (_failure case final failure?) throw failure;
  }

  Object? _failure;

  Future<void> _load() async {
    try {
      late Json json;
      int changes;
      // An answer from before a change would undo it on the screen.
      do {
        _again = false;
        // Another change may have been made while the first was being sent.
        while (_pending.isNotEmpty) {
          await _saving;
        }
        if (!mounted) return;
        changes = _changes;
        final response = await _dio.get(path, queryParameters: query);
        if (!mounted) return;
        json = Json.from(response.data as Map);
      } while (changes != _changes || _again);
      _failure = null;
      _confirm(parse(json));
      if (keepsCopy) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_copyKey, jsonEncode(json));
      }
    } catch (error, stack) {
      if (!mounted) return;
      _failure = error;
      if (!state.hasValue) state = AsyncValue.error(error, stack);
    }
  }

  /// Shows [now] at once and sends the change. [then] puts in what the server
  /// answered; without it, [now] was right. Changes are sent one by one, in
  /// the order they were made.
  @protected
  Future<R> change<R>({
    S Function(S value)? now,
    required Future<R> Function() send,
    S Function(S value, R answer)? then,
  }) async {
    _changes++;
    final pending = now ?? (S value) => value;
    _pending.add(pending);
    _show();
    final work = _saving.then((_) => send());
    _saving = work.then((_) {}, onError: (_) {});
    try {
      final answer = await work;
      _pending.remove(pending);
      if (_confirmed case final confirmed? when mounted) {
        _confirm(then == null ? pending(confirmed) : then(confirmed, answer));
      } else if (mounted) {
        unawaited(load());
      }
      return answer;
    } catch (_) {
      _pending.remove(pending);
      if (mounted) _show();
      rethrow;
    }
  }

  void _confirm(S value) {
    _confirmed = value;
    _show();
    onConfirmed(value);
  }

  void _show() {
    if (_confirmed case final confirmed?) {
      state = AsyncValue.data(
          _pending.fold(confirmed, (value, change) => change(value)));
    }
  }

  @override
  void dispose() {
    _stopListening();
    super.dispose();
  }
}

/// Of everything that [LiveNotifier] keeps on this device.
const savedPrefix = 'saved:';

Future<void> forgetSaved() async {
  final prefs = await SharedPreferences.getInstance();
  for (final key in prefs.getKeys().toList()) {
    if (key.startsWith(savedPrefix)) await prefs.remove(key);
  }
}
