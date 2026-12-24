import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/pinch_squish.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> classic(
    WidgetTester tester, [
    GameMode mode = GameMode.classic,
  ]) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: mode);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(bank: bank, mode: mode, random: Random(7)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  final strips = find.byWidgetPredicate(
    (w) => w is MarkTile && w.squished == true,
  );
  final open = find.byWidgetPredicate(
    (w) => w is MarkTile && w.squished == false,
  );

  /// Two fingers on the board, [from] apart, moved to [to] apart.
  Future<void> pinch(WidgetTester tester, double from, double to) async {
    final at = tester.getCenter(find.byKey(const ValueKey('boards-scroll')));
    final a = await tester.startGesture(at - Offset(from / 2, 0));
    final b = await tester.startGesture(at + Offset(from / 2, 0));
    await a.moveTo(at - Offset(to / 2, 0));
    await b.moveTo(at + Offset(to / 2, 0));
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
  }

  testWidgets('squish is per mode, and a pinch changes the board\'s', (
    tester,
  ) async {
    await classic(tester);
    expect(appState.squishIn(GameMode.quartet), isTrue);
    expect(appState.squishIn(GameMode.classic), isFalse);
    expect(strips, findsNothing);
    final tries = open.evaluate().length ~/ 5;

    // a small move is no pinch
    await pinch(tester, 200, 180);
    expect(appState.squishIn(GameMode.classic), isFalse);

    await pinch(tester, 200, 100);
    expect(appState.squishIn(GameMode.classic), isTrue);
    expect(appState.squishIn(GameMode.lockdown), isFalse);
    // every row but the one to type is a strip
    expect(open, findsNWidgets(5));
    expect(strips, findsNWidgets((tries - 1) * 5));
    expect(tester.getSize(strips.first).height, MarkTile.squishedHeight);
    expect(tester.takeException(), isNull);

    await pinch(tester, 100, 200);
    expect(appState.squishIn(GameMode.classic), isFalse);
    expect(strips, findsNothing);
    // the pinch is over with the last finger: it blocks no swipe elsewhere
    expect(PinchSquish.pinched, isFalse);
  });

  testWidgets('Ctrl and the wheel squish and open', (tester) async {
    await classic(tester);
    final at = tester.getCenter(find.byType(MarkTile).first);
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(at);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(appState.squishIn(GameMode.classic), isFalse);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(appState.squishIn(GameMode.classic), isTrue);
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -40)));
    await tester.pumpAndSettle();
    expect(appState.squishIn(GameMode.classic), isFalse);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  });

  testWidgets('a blind game on keeps its guessed rows to pencil', (
    tester,
  ) async {
    await classic(tester, GameMode.blind);
    appState.setSquishIn(GameMode.blind, true);
    await tester.pumpAndSettle();
    final rows = strips.evaluate().length ~/ 5;
    for (final k in 'crane'.split('')) {
      await tester.sendKeyEvent(LogicalKeyboardKey(k.codeUnitAt(0)));
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    // the guessed row is full (as is the row to type); the rest are strips
    expect(open, findsNWidgets(2 * 5));
    expect(strips, findsNWidgets((rows - 1) * 5));
    expect(tester.takeException(), isNull);
  });
}
