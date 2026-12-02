import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Flips.instant = true);

  testWidgets('blind: every row has its two blank boxes from the start, and '
      'the counts flip like a tile, with the first letter tile', (
    tester,
  ) async {
    Flips.instant = false;
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: GameMode.blind);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          bank: bank,
          mode: GameMode.blind,
          practice: true,
          daily: const Daily('', 'prism', length: 5, tries: 6),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    Finder count(int r, String kind) => find.byKey(ValueKey('count-$r-$kind'));
    Finder number(int r, String kind) =>
        find.descendant(of: count(r, kind), matching: find.byType(Text));
    final tile = tester.getSize(find.byKey(const ValueKey('tile-0-0')));
    for (var r = 0; r < 6; r++) {
      for (final kind in ['g', 'y']) {
        expect(count(r, kind), findsOneWidget);
        expect(number(r, kind), findsNothing, reason: 'blank at the start');
        expect(tester.getSize(count(r, kind)), tile);
      }
    }
    // a double tap on the blank boxes does nothing (nothing to lock)
    expect(
      tester
          .widget<GestureDetector>(find.byKey(const ValueKey('counts-0')))
          .onDoubleTap,
      isNull,
    );
    // crane against prism: the r in place (1 green), nothing else (0 yellow)
    for (final ch in 'crane'.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    // at once, with the first tile: before the middle of the flip (125 ms)
    // the box is still blank
    await tester.pump(const Duration(milliseconds: 60));
    expect(number(0, 'g'), findsNothing);
    // past the middle the counts are there, both together
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<Text>(number(0, 'g')).data, '1');
    expect(tester.widget<Text>(number(0, 'y')).data, '0');
    // the rows to come keep their blank boxes, and the row is a row of counts
    expect(number(1, 'g'), findsNothing);
    expect(
      tester
          .widget<GestureDetector>(find.byKey(const ValueKey('counts-0')))
          .onDoubleTap,
      isNotNull,
    );
    // the whole row (and what waits for it) is over within half a second
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
