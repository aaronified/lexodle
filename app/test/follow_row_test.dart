// The row being typed stays in view above what floats over the foot of the
// boards (#399), the hint tray keeps its way back on screen (#401) and a share
// waits for the scores (#402), on a 360 by 640 phone between Android's bars.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/analysis_worker.dart';
import 'package:lexodle/background.dart';
import 'package:lexodle/follow_row.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/lex_widgets.dart' show HintBar;
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui_kit.dart' show BoardFloat;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/system_bars.dart';

Future<ByteData> _bytes(String path) async =>
    ByteData.view((await File(path).readAsBytes()).buffer);

final _scroll = find.byKey(const ValueKey('boards-scroll'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader('JetBrainsMono')
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Regular.ttf'))
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Bold.ttf')))
        .load();
  });

  Future<WordBank> open(WidgetTester tester, {GameMode? multi}) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    tester.view.padding = const FakeViewPadding(
      top: systemBarTop,
      bottom: systemBarBottom,
    );
    addTearDown(tester.view.reset);
    await appState.load();
    appState.lex.veteran = true;
    appState.lex.balance = 100;
    appState.setup(
      lang: 'en',
      length: 5,
      tries: 6,
      mode: multi ?? GameMode.classic,
    );
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(fontFamily: 'JetBrainsMono'),
        home: multi == null
            ? GamePage(bank: bank, random: Random(7))
            : MultiGamePage(bank: bank, random: Random(7)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();
    return bank;
  }

  Future<void> type(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: ch);
    }
    await tester.pumpAndSettle();
  }

  Future<void> enter(WidgetTester tester) async {
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
  }

  /// The words without a 'z' (the letter the tests type to find the row).
  Iterable<String> words(WordBank bank) =>
      bank.guessable(5).where((w) => !w.contains('z'));

  testWidgets('the row being typed stays above the tries left and the pills', (
    tester,
  ) async {
    final bank = await open(tester);
    for (final w in words(bank).take(5)) {
      await type(tester, w);
      await enter(tester);
    }
    await type(tester, 'z');
    final tile = find.byKey(const ValueKey('tile-5-0'));
    expect(
      tester.getBottomLeft(tile).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(BoardFloat)).dy),
    );
    expect(
      tester.getTopLeft(tile).dy,
      greaterThanOrEqualTo(tester.getTopLeft(_scroll).dy),
    );
    // scrolled by hand, the board stays until something changes
    final shown = tester.getTopLeft(tile).dy;
    await tester.dragFrom(
      tester.getTopLeft(_scroll) + const Offset(40, 40),
      const Offset(0, 120),
    );
    await tester.pumpAndSettle();
    final dragged = tester.getTopLeft(tile).dy;
    expect(dragged, greaterThan(shown));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.getTopLeft(tile).dy, dragged);
    await type(tester, 'z');
    expect(
      tester.getBottomLeft(tile).dy,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(BoardFloat)).dy),
    );
  });

  testWidgets('a quartet keeps the upper rows being typed in view', (
    tester,
  ) async {
    final bank = await open(tester, multi: GameMode.quartet);
    for (final w in words(bank).take(6)) {
      await type(tester, w);
      await enter(tester);
    }
    await type(tester, 'z');
    final typed = find.descendant(of: _scroll, matching: find.text('z'));
    expect(typed, findsWidgets);
    final highest = [
      for (final e in typed.evaluate()) tester.getRect(find.byWidget(e.widget)),
    ].reduce((a, b) => a.top < b.top ? a : b);
    expect(
      highest.bottom,
      lessThanOrEqualTo(tester.getTopLeft(find.byType(BoardFloat)).dy),
    );
    expect(highest.top, greaterThanOrEqualTo(tester.getTopLeft(_scroll).dy));
  });

  testWidgets('a quartet of full rows does not jump to the lower boards', (
    tester,
  ) async {
    final bank = await open(tester, multi: GameMode.quartet);
    appState.setSquishIn(GameMode.quartet, false);
    addTearDown(() => appState.setSquishIn(GameMode.quartet, true));
    await tester.pumpAndSettle();
    await type(tester, words(bank).first);
    await enter(tester);
    final view = tester.widget<SingleChildScrollView>(_scroll);
    expect(view.controller!.offset, 0);
  });

  testWidgets('a guess flips before the view moves', (tester) async {
    final scroll = ScrollController();
    final follower = RowFollower(scroll);
    addTearDown(follower.dispose);
    final row = GlobalKey();
    const hold = Duration(milliseconds: 500);
    Future<void> pump(int turn, String typed) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Builder(
          builder: (context) {
            follower.follow(
              (turn, typed),
              rows: () => [if (turn > 0) row],
              cover: 0,
              animate: false,
              turn: turn,
              typed: typed,
              hold: turn > 0 ? hold : Duration.zero,
            );
            return SingleChildScrollView(
              controller: scroll,
              child: Column(
                children: [
                  const SizedBox(height: 1000),
                  SizedBox(key: row, height: 40),
                ],
              ),
            );
          },
        ),
      ),
    );
    await pump(0, '');
    await pump(1, '');
    await tester.pump(const Duration(milliseconds: 400));
    expect(scroll.offset, 0);
    await tester.pump(const Duration(milliseconds: 150));
    await tester.pump();
    expect(scroll.offset, greaterThan(0));
    // a letter typed during the wait moves the view at once
    scroll.jumpTo(0);
    await pump(2, '');
    expect(scroll.offset, 0);
    await pump(2, 'a');
    await tester.pump();
    expect(scroll.offset, greaterThan(0));
  });

  testWidgets('the hint tray keeps its way back on screen', (tester) async {
    await open(tester);
    await tester.tap(find.byType(HintBar));
    await tester.pumpAndSettle();
    final back = find.text('back to the keyboard');
    expect(back.hitTestable(), findsOneWidget);
    expect(
      tester.getBottomLeft(back).dy,
      lessThanOrEqualTo(640 - systemBarBottom),
    );
    await tester.tap(back);
    await tester.pumpAndSettle();
    expect(back, findsNothing);
  });

  testWidgets('a share waits for the scores', (tester) async {
    final bank = await open(tester);
    // the analysis never ends on the test's clock
    analyseWhilePlaying = true;
    analyseOffMainThread = true;
    addTearDown(() {
      analyseWhilePlaying = false;
      analyseOffMainThread = false;
    });
    final words0 = words(bank).take(6).toList();
    for (final w in words0) {
      await type(tester, w);
      await enter(tester);
    }
    await tester.tap(find.byKey(const ValueKey('header-share')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('still working out the skill'), findsOneWidget);
    expect(find.text('what is sent'), findsNothing);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });
}
