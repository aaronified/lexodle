import 'dart:async';

import 'package:http/http.dart' as http;

import 'app_log.dart';

/// Runs [run] again when the connection drops (a [http.ClientException], which
/// is what a refused, reset or lost socket becomes, or a [TimeoutException]),
/// up to [attempts] times in all, waiting [wait] before the second and twice as
/// long before the third. A reply of any status is an answer, not a drop: it is
/// never retried here. The error of the last attempt is thrown. Only the kind of
/// error is logged, never its text, which can carry a URL.
Future<T> retryDropped<T>(
  Future<T> Function() run, {
  String tag = 'net',
  int attempts = 3,
  Duration wait = const Duration(milliseconds: 700),
}) async {
  var pause = wait;
  for (var i = 1; ; i++) {
    try {
      return await run();
    } on http.ClientException catch (e) {
      if (i >= attempts) rethrow;
      appLog.w(
        tag,
        'connection dropped (${e.runtimeType}): try $i of $attempts',
      );
    } on TimeoutException catch (e) {
      if (i >= attempts) rethrow;
      appLog.w(
        tag,
        'connection timed out (${e.runtimeType}): try $i of $attempts',
      );
    }
    await Future<void>.delayed(pause);
    pause *= 2;
  }
}
