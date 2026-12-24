import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'l10n/tr.dart';
import 'reminders.dart' show Reminders;

/// Keeps the app running while a download goes on after the player leaves it.
/// On Android that is a foreground service (a notification with the progress);
/// everywhere else, and in tests, it does nothing. A failure to start it is
/// logged and the download goes on as before, for as long as the system lets it.
class DownloadKeeper {
  static const _channel = MethodChannel(
    'io.github.aaronified.lexodle/keepalive',
  );

  /// Off in tests (test/flutter_test_config.dart), which run as Android by
  /// default but have no service to start.
  static bool enabled = true;

  static bool get _android =>
      enabled && !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Asks to show notifications: from Android 13 the progress is hidden until
  /// that is allowed. A test gives its own.
  static Future<bool> Function() askToNotify = Reminders.askPermission;

  /// How many jobs run now: the service stops when the last one ends.
  static int _jobs = 0;

  /// Runs [job] with the service up. [title] is what the notification says.
  static Future<T> run<T>(String title, Future<T> Function() job) {
    // not on Android: the job starts at once, as if this were not here
    if (!_android) return job();
    return _hold(title, job);
  }

  static Future<T> _hold<T>(String title, Future<T> Function() job) async {
    if (_jobs++ == 0) {
      await _call('start', {
        'title': title,
        'channel': tr.restDownloadsChannel,
      });
      // waited for, so the answer is in before the job starts: ota_update takes
      // any permission answer that reaches it for a refusal of its own
      await _ask();
    }
    try {
      return await job();
    } finally {
      if (--_jobs == 0) await _call('stop');
    }
  }

  static Future<void> _ask() async {
    try {
      await askToNotify();
    } catch (e) {
      appLog.w('keepalive', 'could not ask to notify: ${e.runtimeType}');
    }
  }

  /// The share done, 0 to 1, for the notification.
  static Future<void> progress(double done) =>
      _call('progress', {'percent': (done.clamp(0, 1) * 100).round()});

  static Future<void> _call(String method, [Map<String, Object?>? args]) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (e) {
      appLog.w('keepalive', '$method did not go through: ${e.runtimeType}');
    }
  }
}
