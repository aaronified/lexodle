import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What one typed letter builds again: the keyboard and the app bar draw
/// nothing that a letter changes, so none of their widgets may be rebuilt,
/// and of the tiles only those the letter changes are.
/// Counted with [debugOnRebuildDirtyWidget], which sees every element built in
/// a frame.
void main() {
  Future<void> run(
    WidgetTester t,
    GameMode mode,
    Widget Function(WordBank) page, {
    required int most,
  }) async {
    t.view.physicalSize = const Size(824, 1720);
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(
      lang: 'en',
      length: 5,
      tries: 6,
      mode: mode,
      helper: Helper.full,
    );
    final langs = (await t.runAsync(WordBank.languages))!;
    final bank = (await t.runAsync(
      () => WordBank.load(langs.firstWhere((l) => l.code == 'en')),
    ))!;
    await t.pumpWidget(
      MaterialApp(theme: buildTheme(Brightness.dark), home: page(bank)),
    );
    await t.pump();
    await t.pump(const Duration(seconds: 1));

    // (the first key of a hardware keyboard turns the focus highlights on,
    // which builds every ink well of the page once: not counted)
    await t.sendKeyEvent(LogicalKeyboardKey.keyS, character: 's');
    await t.pump();

    var all = 0, keyboard = 0, bar = 0;
    final worst = <int>[];
    debugOnRebuildDirtyWidget = (e, _) {
      all++;
      if (e.widget is LetterKeyboard ||
          e.findAncestorWidgetOfExactType<LetterKeyboard>() != null) {
        keyboard++;
      }
      if (e.widget is AppBar ||
          e.findAncestorWidgetOfExactType<AppBar>() != null) {
        bar++;
      }
    };
    try {
      for (final ch in ['c', 'r', 'a', 'n']) {
        all = 0;
        await t.sendKeyEvent(
          LogicalKeyboardKey(ch.codeUnitAt(0)),
          character: ch,
        );
        await t.pump();
        worst.add(all);
      }
    } finally {
      debugOnRebuildDirtyWidget = null;
    }
    expect(keyboard, 0, reason: 'a typed letter rebuilt the keyboard');
    expect(bar, 0, reason: 'a typed letter rebuilt the app bar');
    // (room for the page to change a little: the tiles of the board alone
    // are over 400, the keyboard 500)
    expect(worst.reduce(max), lessThan(most));

    // the keys still take their colours once the row is in
    expect(
      t.widget<LetterKeyboard>(find.byType(LetterKeyboard)).marks,
      isEmpty,
    );
    expect(
      t.widget<LetterKeyboard>(find.byType(LetterKeyboard)).quadMarks,
      isEmpty,
    );
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(seconds: 5));
    final after = t.widget<LetterKeyboard>(find.byType(LetterKeyboard));
    expect(after.marks.isNotEmpty || after.quadMarks.isNotEmpty, isTrue);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  }

  testWidgets(
    'a typed letter rebuilds neither the keyboard nor the bar',
    (t) => run(
      t,
      GameMode.classic,
      (b) => GamePage(bank: b, random: Random(3)),
      most: 200,
    ),
  );

  testWidgets(
    'nor in a quartet',
    (t) => run(
      t,
      GameMode.quartet,
      (b) => MultiGamePage(bank: b, random: Random(11)),
      most: 250,
    ),
  );
}
