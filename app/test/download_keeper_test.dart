import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/download_keeper.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('io.github.aaronified.lexodle/keepalive');
  final calls = <String>[];

  setUp(() {
    calls.clear();
    DownloadKeeper.enabled = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(
            call.method == 'progress'
                ? 'progress ${call.arguments['percent']}'
                : call.method,
          );
          return null;
        });
  });
  tearDown(() {
    DownloadKeeper.enabled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('it asks to show notifications once the service starts', () async {
    var asked = 0;
    final answer = Completer<bool>();
    final was = DownloadKeeper.askToNotify;
    DownloadKeeper.askToNotify = () {
      asked++;
      return answer.future;
    };
    addTearDown(() => DownloadKeeper.askToNotify = was);
    var started = false;
    final run = DownloadKeeper.run('a', () async => started = true);
    await Future<void>.delayed(Duration.zero);
    // nothing is downloaded while the question is on the screen
    expect(started, isFalse);
    answer.completeError(StateError('no'));
    await run;
    expect(started, isTrue);
    expect(asked, 1);
  });

  test('the service is up for the job and down when it ends', () async {
    final r = await DownloadKeeper.run('downloading', () async {
      await DownloadKeeper.progress(0.5);
      return 7;
    });
    expect(r, 7);
    expect(calls, ['start', 'progress 50', 'stop']);
  });

  test(
    'it is down after a job that throws, and two jobs share one service',
    () async {
      await expectLater(
        DownloadKeeper.run('a', () async => throw StateError('x')),
        throwsStateError,
      );
      expect(calls, ['start', 'stop']);
      calls.clear();
      await DownloadKeeper.run('a', () => DownloadKeeper.run('b', () async {}));
      expect(calls, ['start', 'stop']);
    },
  );

  test('a service that cannot start does not stop the job', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'no');
        });
    expect(await DownloadKeeper.run('a', () async => 1), 1);
  });
}
