import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Flips.instant = true);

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
    final v = ValueNotifier(['a', 'a', 'a', 'a', 'a']);
    final delays = [for (var i = 0; i < 5; i++) i * 260];
    await tester.pumpWidget(app(v, delays));
    v.value = ['b', 'b', 'b', 'b', 'b'];
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('a'), findsNWidgets(5));
    // 300 ms in: the first tile is past its middle (260), the rest are not
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('b'), findsOneWidget);
    // the last tile (delay 1040, 520 long) turns at 1300 and is done at 1560
    await tester.pump(const Duration(milliseconds: 990));
    expect(find.text('b'), findsNWidgets(4));
    await tester.pump(const Duration(milliseconds: 20));
    expect(find.text('b'), findsNWidgets(5));
    await tester.pump(const Duration(milliseconds: 200));
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.hasRunningAnimations, isFalse);
    await tester.pumpAndSettle();
    expect(tester.hasRunningAnimations, isFalse);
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

  testWidgets('the end panel waits for the last tile of the last row', (
    tester,
  ) async {
    Flips.instant = false;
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
          daily: const Daily('', 'crane', length: 5, tries: 1),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    for (final ch in 'stare'.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    // the row is flipping: no panel yet, even past the first tiles
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.textContaining('the word was'), findsNothing);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('the word was'), findsWidgets);
  });
}
