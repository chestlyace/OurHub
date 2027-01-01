import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum OfflinePinResult { correct, wrong, unavailable }

/// Checks the PIN on this device while the server can't be reached.
///
/// Four digits can be guessed by anyone who copies the stored value, however
/// slow the check is. It keeps out someone holding the phone, for whom the
/// number of tries is limited; the server stays the judge whenever it answers.
class OfflinePin {
  static const _key = 'offline_pin';
  static const _tries = 5;
  static const _rounds = 10000;

  /// Keeps [pin] after the server accepted it, and allows all tries again.
  Future<void> remember(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final random = Random.secure();
    final salt = List.generate(16, (_) => random.nextInt(256));
    await prefs.setString(
      _key,
      jsonEncode({
        'user': prefs.getInt('user_id'),
        'salt': base64Encode(salt),
        'hash': base64Encode(_derive(pin, salt)),
        'tries': _tries,
      }),
    );
  }

  /// Whether this person has entered the PIN on this device before.
  Future<bool> get isKnown async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    return stored != null &&
        (jsonDecode(stored) as Map)['user'] == prefs.getInt('user_id');
  }

  Future<OfflinePinResult> check(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_key);
    if (stored == null) return OfflinePinResult.unavailable;
    final data = jsonDecode(stored) as Map<String, dynamic>;
    final tries = data['tries'] as int;
    if (tries <= 0 || data['user'] != prefs.getInt('user_id')) {
      return OfflinePinResult.unavailable;
    }
    // Counted first, so closing the app in between doesn't save a try.
    await prefs.setString(_key, jsonEncode({...data, 'tries': tries - 1}));
    final hash = _derive(pin, base64Decode(data['salt'] as String));
    if (base64Encode(hash) != data['hash']) return OfflinePinResult.wrong;
    await prefs.setString(_key, jsonEncode({...data, 'tries': _tries}));
    return OfflinePinResult.correct;
  }

  Future<void> forget() async =>
      (await SharedPreferences.getInstance()).remove(_key);

  /// PBKDF2 with HMAC-SHA256 and one block of output.
  static Uint8List _derive(String pin, List<int> salt) {
    final hmac = Hmac(sha256, utf8.encode(pin));
    var round = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final result = Uint8List.fromList(round);
    for (var i = 1; i < _rounds; i++) {
      round = hmac.convert(round).bytes;
      for (var j = 0; j < result.length; j++) {
        result[j] ^= round[j];
      }
    }
    return result;
  }
}

final offlinePinProvider = Provider<OfflinePin>((ref) => OfflinePin());
