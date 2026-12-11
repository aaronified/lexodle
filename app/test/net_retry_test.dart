import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:lexodle/net_retry.dart';

void main() {
  const wait = Duration(milliseconds: 1);

  test(
    'a dropped connection is tried again and the next try answers',
    () async {
      var calls = 0;
      final r = await retryDropped(() async {
        if (++calls < 3) throw http.ClientException('reset');
        return 'ok';
      }, wait: wait);
      expect(r, 'ok');
      expect(calls, 3);
    },
  );

  test('a timeout is tried again too', () async {
    var calls = 0;
    final r = await retryDropped(() async {
      if (++calls < 2) throw TimeoutException('slow');
      return calls;
    }, wait: wait);
    expect(r, 2);
  });

  test('after the last try the error is thrown', () async {
    var calls = 0;
    await expectLater(
      retryDropped<int>(() async {
        calls++;
        throw http.ClientException('gone');
      }, wait: wait),
      throwsA(isA<http.ClientException>()),
    );
    expect(calls, 3);
  });

  test('any other error is thrown at once, with no second try', () async {
    var calls = 0;
    await expectLater(
      retryDropped<int>(() async {
        calls++;
        throw const FormatException('bad');
      }, wait: wait),
      throwsA(isA<FormatException>()),
    );
    expect(calls, 1);
  });
}
