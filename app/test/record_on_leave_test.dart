// A finished game is written only once its guesses have been analysed, which
// waits for the row to turn: leaving the page, or starting another game,
// before then loses nothing.

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/background.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late WordBank bank;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    analyseWhilePlaying = true;
    addTearDown(() {
      analyseWhilePlaying = false;
      Flips.instant = true;
    });
  });

  Future<void> start(WidgetTester tester, {required int tries}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await appState.load();
    appState.history = History();
    appState.setup(lang: 'fr', length: 4, tries: tries);
    bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
      ),
    ))!;
  }

  Future<void> show(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      MaterialApp(home: page, onGenerateRoute: onGenerateRoute),
    );
    await tester.pump();
  }

  Future<void> enter(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  String classicAnswer() => chooseWord(
    bank.answers(4),
    bank.drawWeights(4, appState.draw),
    Random(7),
  );

  Future<void> leave(WidgetTester tester) async {
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('a game left while its last row turns is recorded', (
    tester,
  ) async {
    await start(tester, tries: 3);
    Flips.instant = false;
    final answer = classicAnswer();
    await show(tester, GamePage(bank: bank, random: Random(7)));
    await enter(tester, bank.answers(4).firstWhere((w) => w != answer));
    await tester.pump(const Duration(seconds: 2));
    await enter(tester, answer);
    await tester.pump(const Duration(milliseconds: 100));
    expect(appState.history.games, isEmpty, reason: 'the row still turns');

    await leave(tester);
    expect(appState.history.games.length, 1);
    final row = appState.history.games.first;
    expect(row.won, isTrue);
    expect(appState.history.guessesOf(row.id).length, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a quartet left while its last row turns is recorded', (
    tester,
  ) async {
    await start(tester, tries: 6);
    Flips.instant = false;
    appState.mode = GameMode.quartet;
    addTearDown(() => appState.mode = GameMode.classic);
    await show(tester, MultiGamePage(bank: bank, random: Random(7)));
    final words = bank.answers(4).take(20).iterator;
    // until the tries run out
    for (var i = 0; i < triesFor(GameMode.quartet, 6); i++) {
      words.moveNext();
      await enter(tester, words.current);
      if (i < triesFor(GameMode.quartet, 6) - 1) {
        await tester.pump(const Duration(seconds: 2));
      }
    }
    expect(appState.history.games, isEmpty, reason: 'the row still turns');

    await leave(tester);
    expect(appState.history.games.length, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a replay before the analysis is done keeps the game', (
    tester,
  ) async {
    await start(tester, tries: 3);
    final answer = classicAnswer();
    await show(tester, GamePage(bank: bank, random: Random(7)));
    await enter(tester, answer);
    expect(appState.history.games, isEmpty, reason: 'still being analysed');

    // (called, not tapped: the panel is still sliding in, and pumping it there
    // would let the analysis run on)
    tester
        .widget<ButtonStyleButton>(
          find.ancestor(
            of: find.text(tr.gameReplay),
            matching: find.bySubtype<ButtonStyleButton>(),
          ),
        )
        .onPressed!();
    await tester.pump();
    expect(appState.history.games.length, 1);
    await leave(tester);
    expect(appState.history.games.length, 1, reason: 'recorded once');
    expect(tester.takeException(), isNull);
  });
}
