import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/motion.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Flips.instant = true);

  testWidgets('a row at rest is waited for, however its flip ends', (
    tester,
  ) async {
    final flip = RowFlip();
    var rested = 0, told = 0;
    void wait() => flip.rest().then((_) => rested++);
    flip.addListener(() => told++);

    // with no row turning, at once
    wait();
    await tester.pump();
    expect(rested, 1);

    // when the row is done, and not before; told at each tile and at the end
    flip.start(0, 5, onChange: () {});
    wait();
    await tester.pump(Flips.rowTime(5) - const Duration(milliseconds: 1));
    expect(rested, 1);
    await tester.pump(const Duration(milliseconds: 1));
    expect(rested, 2);
    expect(told, 6);

    // cut short
    flip.start(1, 5, onChange: () {});
    wait();
    flip.stop();
    await tester.pump();
    expect(rested, 3);

    // cut short by the next guess: its row is waited for too
    flip.start(1, 5, onChange: () {});
    wait();
    await tester.pump(const Duration(milliseconds: 100));
    flip.start(2, 5, onChange: () {});
    await tester.pump();
    expect(rested, 3);
    await tester.pump(Flips.rowTime(5));
    expect(rested, 4);
  });

  Widget app(ValueNotifier<List<String>> v, List<int> delays) => MaterialApp(
    home: Scaffold(
      body: ValueListenableBuilder<List<String>>(
        valueListenable: v,
        builder: (_, faces, _) => Row(
          children: [
            for (var i = 0; i < faces.length; i++)
              FlipReveal(
                key: ValueKey('t$i'),
                value: faces[i],
                delay: Duration(milliseconds: delays[i]),
                builder: (_, f) => SizedBox(width: 40, child: Text('$f')),
              ),
          ],
        ),
      ),
    ),
  );

  testWidgets('a tile shows the old face, then the new one at the middle, and '
      'every tile takes the same time', (tester) async {
    Flips.instant = false;
    // a row of five: 250 ms a tile, 45 ms apart, 430 ms in all
    expect(Flips.tile, const Duration(milliseconds: 250));
    expect(Flips.staggerOf(5), const Duration(milliseconds: 45));
    expect(Flips.rowTime(5), const Duration(milliseconds: 430));
    final v = ValueNotifier(['a', 'a', 'a', 'a', 'a']);
    final delays = [
      for (var i = 0; i < 5; i++) Flips.delayOf(i, 5).inMilliseconds,
    ];
    await tester.pumpWidget(app(v, delays));
    v.value = ['b', 'b', 'b', 'b', 'b'];
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('a'), findsNWidgets(5));
    // 130 ms in: the first tile is past its middle (125), the rest are not
    await tester.pump(const Duration(milliseconds: 30));
    expect(find.text('b'), findsOneWidget);
    // the last tile (delay 180, 250 long) turns at 305 and is done at 430
    await tester.pump(const Duration(milliseconds: 170));
    expect(find.text('b'), findsNWidgets(4));
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.text('b'), findsNWidgets(5));
    await tester.pump(const Duration(milliseconds: 110));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 20));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
  });

  test('a long row is still over within the longest a row takes', () {
    for (var n = 1; n <= 12; n++) {
      expect(Flips.rowTime(n) <= Flips.rowMax, isTrue, reason: '$n tiles');
      expect(Flips.staggerOf(n) <= Flips.stagger, isTrue);
    }
  });

  testWidgets('a rebuild in mid-flip with another delay does not change the '
      'flip, and a new epoch ends it at once', (tester) async {
    Flips.instant = false;
    final v = ValueNotifier(('a', 100, 0));
    await tester.pumpWidget(
      MaterialApp(
        home: ValueListenableBuilder<(String, int, int)>(
          valueListenable: v,
          builder: (_, x, _) => FlipReveal(
            value: x.$1,
            delay: Duration(milliseconds: x.$2),
            epoch: x.$3,
            builder: (_, f) => Text('$f'),
          ),
        ),
      ),
    );
    v.value = ('b', 100, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 150));
    // the page rebuilds the tile with no delay: it keeps the one it began with
    v.value = ('b', 0, 0);
    await tester.pump();
    expect(find.text('a'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.text('b'), findsOneWidget);
    expect(tester.hasRunningAnimations, isTrue);
    // a new guess: the flip is over
    v.value = ('b', 0, 1);
    await tester.pump();
    expect(find.text('b'), findsOneWidget);
    expect(find.byType(Transform), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a row flip counts its tiles as they turn, and ends', (
    tester,
  ) async {
    final flip = RowFlip();
    var calls = 0;
    flip.start(2, 5, onChange: () => calls++);
    expect(flip.running, isTrue);
    expect(flip.row, 2);
    await tester.pump(const Duration(milliseconds: 124));
    expect(flip.turned, 0);
    await tester.pump(const Duration(milliseconds: 2));
    expect(flip.turned, 1);
    // the last tile shows its colour at 180 + 125
    await tester.pump(const Duration(milliseconds: 45));
    await tester.pump(const Duration(milliseconds: 45));
    await tester.pump(const Duration(milliseconds: 45));
    await tester.pump(const Duration(milliseconds: 45));
    expect(flip.turned, 5);
    expect(flip.running, isTrue);
    // and the row is done at 430
    await tester.pump(const Duration(milliseconds: 125));
    expect(flip.running, isFalse);
    expect(calls, 6);
    // one that is stopped leaves no timer (the test would fail on one)
    flip.start(0, 5, onChange: () => calls++);
    flip.stop();
    expect(flip.running, isFalse);
  });

  testWidgets('a flip is over at once when flips are instant', (tester) async {
    Flips.instant = true;
    final v = ValueNotifier(['a']);
    await tester.pumpWidget(app(v, [0]));
    v.value = ['b'];
    await tester.pump();
    expect(find.text('b'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a typed word that is not in the list goes red once every '
      'letter is in', (tester) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.classic);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(bank: bank, random: Random(3)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    final bad = find.byWidgetPredicate((w) => w is MarkTile && w.bad);
    Future<void> type(String w) async {
      for (final ch in w.split('')) {
        await tester.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
        await tester.pump();
      }
    }

    await type('zzzz');
    expect(bad, findsNothing);
    await type('z');
    expect(bad, findsNWidgets(5));
    for (var i = 0; i < 5; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
    }
    await type('crane');
    expect(bad, findsNothing);
  });

  testWidgets('in a quartet only the row to type is full size', (tester) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 8, mode: GameMode.quartet);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: MultiGamePage(bank: bank, random: Random(7)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    final tiles = find.byType(MarkTile);
    final heights = {
      for (final e in tiles.evaluate())
        tester.getSize(find.byWidget(e.widget)).height,
    };
    // the strips (15) and the tiles of the rows to type (bigger)
    expect(heights.contains(MarkTile.squishedHeight), isTrue);
    expect(heights.any((h) => h > 25), isTrue);
    final strips = find.byWidgetPredicate(
      (w) => w is MarkTile && w.squished == true,
    );
    final open = find.byWidgetPredicate(
      (w) => w is MarkTile && w.squished == false,
    );
    // four boards: one row to type each, the rest strips
    expect(open, findsNWidgets(4 * 5));
    expect(strips, findsNWidgets(tiles.evaluate().length - 4 * 5));
  });

  Future<void> classic(WidgetTester tester, {int tries = 6}) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          bank: bank,
          mode: GameMode.classic,
          practice: true,
          daily: Daily('', 'crane', length: 5, tries: tries),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
  }

  Future<void> keys(WidgetTester tester, String w) async {
    for (final ch in w.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump();
    }
  }

  MarkTile tileAt(WidgetTester tester, int r, int i) =>
      tester.widget<MarkTile>(find.byKey(ValueKey('tile-$r-$i')));

  testWidgets('the end panel comes when the last tile is round, and no later', (
    tester,
  ) async {
    Flips.instant = false;
    await classic(tester, tries: 1);
    await keys(tester, 'stare');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    final panel = find.byKey(const ValueKey('over-panel'));
    // the last tile starts at 180 and is round at 430: no panel before
    await tester.pump(const Duration(milliseconds: 420));
    expect(panel, findsNothing);
    // 250 ms after the last tile started to turn the panel is there
    await tester.pump(const Duration(milliseconds: 15));
    expect(panel, findsOneWidget);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('the word was'), findsWidgets);
  });

  testWidgets('every row flips, the second as the first', (tester) async {
    Flips.instant = false;
    await classic(tester);
    for (final (r, w) in ['stare', 'cloud'].indexed) {
      await keys(tester, w);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // the row is turning: its tiles still show their old face
      expect(tester.hasRunningAnimations, isTrue, reason: w);
      expect(tileAt(tester, r, 0).mark, isNull);
      expect(tileAt(tester, r, 4).mark, isNull);
      // the first tile is past its middle at 125, the last at 305
      await tester.pump(const Duration(milliseconds: 80));
      expect(tileAt(tester, r, 0).mark, isNotNull);
      expect(tileAt(tester, r, 4).mark, isNull);
      await tester.pump(const Duration(milliseconds: 300));
      expect(tileAt(tester, r, 4).mark, isNotNull);
      expect(tester.hasRunningAnimations, isFalse);
    }
  });

  testWidgets('the keys take their colours tile by tile, as each tile turns', (
    tester,
  ) async {
    Flips.instant = false;
    await classic(tester);
    await keys(tester, 'stare');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    Map<String, Mark> marks() =>
        tester.widget<LetterKeyboard>(find.byType(LetterKeyboard)).marks;
    expect(marks(), isEmpty);
    // the first tile shows its colour at 125, the second at 170
    await tester.pump(const Duration(milliseconds: 130));
    expect(marks(), {'s': Mark.absent});
    await tester.pump(const Duration(milliseconds: 45));
    expect(marks(), {'s': Mark.absent, 't': Mark.absent});
    // the last at 305, before the row is done
    await tester.pump(const Duration(milliseconds: 135));
    expect(marks(), {
      's': Mark.absent,
      't': Mark.absent,
      'a': Mark.correct,
      'r': Mark.present,
      'e': Mark.correct,
    });
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('letters are typed while a row flips, and a new guess ends the '
      'flips still running', (tester) async {
    Flips.instant = false;
    await classic(tester);
    await keys(tester, 'stare');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 30));
    // the first row is still turning, and the next word goes in
    expect(tileAt(tester, 0, 0).mark, isNull);
    await keys(tester, 'cloud');
    expect(tileAt(tester, 1, 0).ch, 'c');
    expect(tileAt(tester, 1, 4).ch, 'd');
    expect(tileAt(tester, 0, 4).mark, isNull);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    // the first row is over at once, with its colours on the tiles and keys
    for (var i = 0; i < 5; i++) {
      expect(tileAt(tester, 0, i).mark, isNotNull);
    }
    final marks = tester
        .widget<LetterKeyboard>(find.byType(LetterKeyboard))
        .marks;
    expect(marks.keys.toSet(), {'s', 't', 'a', 'r', 'e'});
    // and the second is turning, in its own time
    expect(tileAt(tester, 1, 0).mark, isNull);
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 440));
    expect(tileAt(tester, 1, 4).mark, isNotNull);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a typed letter pops its tile, and is over in 120 ms', (
    tester,
  ) async {
    Flips.instant = false;
    await classic(tester);
    await keys(tester, 's');
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 60));
    final scale = tester
        .widget<Transform>(
          find
              .ancestor(
                of: find.byKey(const ValueKey('tile-0-0')),
                matching: find.byType(Transform),
              )
              .first,
        )
        .transform
        .getMaxScaleOnAxis();
    expect(scale, closeTo(Motion.popScale, .02));
    await tester.pump(const Duration(milliseconds: 70));
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a quartet row flips on its four boards, the keys follow tile by '
      'tile and the next word is typed meanwhile', (tester) async {
    Flips.instant = false;
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 8, mode: GameMode.quartet);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: MultiGamePage(
          bank: bank,
          // (draws none of the words played here, before 2027-01-05 or after)
          random: Random(3),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    final coloured = find.byWidgetPredicate(
      (w) => w is MarkTile && w.mark != null,
    );
    Map<String, List<Mark?>> quad() =>
        tester.widget<LetterKeyboard>(find.byType(LetterKeyboard)).quadMarks;
    for (final w in ['stare', 'cloud']) {
      final before = coloured.evaluate().length;
      final keysBefore = quad().length;
      await keys(tester, w);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      // the four rows are turning: no new colour on show yet, on tile or key
      expect(tester.hasRunningAnimations, isTrue, reason: w);
      expect(coloured.evaluate().length, before);
      expect(quad().length, keysBefore);
      // the next letter goes in while they turn
      await keys(tester, 'p');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.pump();
      // the first tile of each board is past its middle at 125: one key
      await tester.pump(const Duration(milliseconds: 80));
      expect(coloured.evaluate().length, before + 4);
      expect(quad().length, keysBefore + 1);
      await tester.pump(const Duration(milliseconds: 320));
      expect(coloured.evaluate().length, before + 20);
      expect(quad().length, keysBefore + 5);
      expect(tester.hasRunningAnimations, isFalse);
    }
  });
}
