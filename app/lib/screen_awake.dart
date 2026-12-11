import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';

/// Keeps the screen on while a game is going on. Each move [poke]s it: the
/// screen stays on for [hold] after the last one (a player thinking for less
/// than that never sees it dim), and then goes back to the system's own timeout,
/// so a game left on a table does not run the battery down. [release] ends it at
/// once (the game is over, or its page is left). Android only; elsewhere, and in
/// tests, it does nothing.
class ScreenAwake {
  static const _channel = MethodChannel(
    'io.github.aaronified.lexodle/keepalive',
  );

  /// How long the screen stays on after the last move.
  static const hold = Duration(minutes: 3);

  /// Off in tests (test/flutter_test_config.dart).
  static bool enabled = true;

  static bool get _android =>
      enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Timer? _timer;
  static bool _on = false;

  /// A move: the screen stays on for [hold] from now.
  static void poke() {
    if (!_android) return;
    _timer?.cancel();
    _timer = Timer(hold, release);
    if (!_on) {
      _on = true;
      _call('screenOn');
    }
  }

  /// The screen may sleep as the system says.
  static void release() {
    _timer?.cancel();
    _timer = null;
    if (!_on) return;
    _on = false;
    _call('screenOff');
  }

  static Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<void>(method);
    } catch (e) {
      appLog.w('screen', '$method did not go through: ${e.runtimeType}');
    }
  }
}
