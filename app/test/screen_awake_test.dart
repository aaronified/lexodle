import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/screen_awake.dart';

void main() {
  const channel = MethodChannel('io.github.aaronified.lexodle/keepalive');
  final calls = <String>[];

  setUp(() {
    calls.clear();
    ScreenAwake.enabled = true;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          return null;
        });
  });
  tearDown(() {
    ScreenAwake.release();
    ScreenAwake.enabled = false;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  testWidgets('the screen stays on for three minutes after the last move', (
    tester,
  ) async {
    ScreenAwake.poke();
    await tester.pump(const Duration(minutes: 2));
    ScreenAwake.poke(); // a move: three minutes from here
    await tester.pump(const Duration(minutes: 2, seconds: 59));
    expect(calls, ['screenOn'], reason: 'on once, still on');
    await tester.pump(const Duration(seconds: 2));
    expect(calls, ['screenOn', 'screenOff']);
  });

  testWidgets('releasing ends it at once, and twice does nothing more', (
    tester,
  ) async {
    ScreenAwake.poke();
    ScreenAwake.release();
    ScreenAwake.release();
    await tester.pump(const Duration(minutes: 4));
    expect(calls, ['screenOn', 'screenOff']);
  });
}
