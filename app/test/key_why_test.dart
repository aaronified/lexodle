// A long press on a key (#281): what the boards already say of its letter, and
// in a blind game how the app worked its colour out. Never a count of the words
// that fit, nor a chance.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_pencil.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/gesture_tips.dart';
import 'package:lexodle/hint_pick.dart';
import 'package:lexodle/key_why.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _why = find.byKey(const ValueKey('key-why'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('what a board says', () {
    List<String> say(
      String ch,
      String answer,
      List<String> guesses, {
      List<HintPick> hints = const [],
      bool ruled = false,
      bool equation = false,
    }) => keyLines(
      ch,
      guesses,
      [for (final g in guesses) evaluate(answer, g)],
      hints: hints,
      ruled: ruled,
      equation: equation,
    );

    test('each colour, by guess and place', () {
      expect(say('e', 'eagle', ['crane', 'melon']), [
        'right place: guess 1, place 5',
        'wrong place: guess 2, place 2',
      ]);
      expect(say('e', 'enjoy', ['crane', 'melon']), [
        'wrong place: guess 1, place 5; guess 2, place 2',
      ]);
      expect(say('c', 'eagle', ['crane']), ['not in the word: guess 1']);
      expect(say('z', 'eagle', ['crane']), isEmpty);
    });

    test('a grey copy beside a coloured one is a copy too many', () {
      expect(say('e', 'crane', ['geese']), [
        'right place: guess 1, place 5',
        'a copy too many: guess 1, place 2; guess 1, place 3',
      ]);
      expect(say('l', 'crane', ['llama']), ['not in the word: guess 1']);
    });

    test('a hint, and the letters left once all are found', () {
      expect(
        say('e', 'eagle', [], hints: const [HintPick(HintKind.green, 'e', 4)]),
        ['right place: place 5, a hint'],
      );
      expect(
        say('g', 'eagle', [], hints: const [HintPick(HintKind.yellow, 'g')]),
        ['in the word: a hint'],
      );
      expect(
        say('z', 'eagle', [], hints: const [HintPick(HintKind.grey, 'z')]),
        ['not in the word: a hint'],
      );
      expect(say('z', 'crane', ['nacre'], ruled: true), [
        'not in the word: all its letters are found',
      ]);
      expect(say('9', '1+2=3', ['2+1=3'], ruled: true, equation: true), [
        'not in the equation: all its digits and signs are found',
      ]);
    });
  });

  group('a blind game', () {
    String say(
      String ch,
      List<BlindRow> rows, {
      BlindPencil? pencil,
      bool assist = true,
    }) => blindKeyWhy(
      ch,
      [for (final r in rows) r.word],
      assist
          ? BlindLogic.settle(
              rows,
              alphabet: 'abcdefghijklmnopqrstuvwxyz'.split(''),
              level: BlindLevel.obvious,
            )
          : BlindFacts.none,
      (r, i) => pencil?.own(rows[r].word, r, i),
    );

    test('a letter out: the rule applied to the counts', () {
      expect(
        say('c', const [BlindRow('crane', 0, 0)]),
        'not in the word\nworked out from the counts: guess 1 scored 0 and 0, '
        'so none of its letters is in the word.',
      );
      // a letter no guess has, out by guesses added together
      expect(
        say('z', const [BlindRow('abcde', 0, 3), BlindRow('fghij', 0, 2)]),
        'not in the word\nworked out from the counts: guesses 1 and 2 share no '
        'letter and have 5 right letters together, as many as the word has '
        'letters: z is not among them, so it is out.',
      );
    });

    test('a letter in, its tile settled or not', () {
      expect(
        say('a', const [BlindRow('abcde', 2, 3)]),
        'in the word\nworked out from the counts: guess 1 has 5 right letters '
        'and only a, b, c, d and e are left, so all are in the word.\n\n'
        'no colour yet: guess 1, place 1',
      );
      expect(
        say('a', const [BlindRow('abcde', 0, 5)]),
        startsWith(
          'wrong place: guess 1, place 1\n'
          'worked out from the counts: guess 1 has 5 right letters',
        ),
      );
    });

    test('the player\'s own marks are said to be theirs', () {
      const rows = [BlindRow('crane', 1, 1)];
      final pencil = BlindPencil(5)..put('crane', 0, 1, Mark.present);
      expect(
        say('r', rows, pencil: pencil),
        'you marked it wrong place: guess 1, place 2',
      );
      expect(
        say('r', rows, pencil: pencil, assist: false),
        'you marked it wrong place: guess 1, place 2',
      );
      expect(say('c', rows), 'no colour yet: guess 1, place 1');
      expect(say('z', rows), 'not guessed yet');
    });

    test('every key the app colours has its rule, and no key a leak', () {
      final rnd = Random(3);
      const words = ['crane', 'geese', 'llama', 'eagle', 'melon', 'vouch'];
      final abc = 'abcdefghijklmnopqrstuvwxyz'.split('');
      for (var n = 0; n < 200; n++) {
        final secret = words[rnd.nextInt(words.length)];
        final rows = [
          for (var k = 0; k < 4; k++)
            () {
              final g = words[rnd.nextInt(words.length)];
              final m = evaluate(secret, g);
              return BlindRow(
                g,
                m.where((x) => x == Mark.correct).length,
                m.where((x) => x == Mark.present).length,
              );
            }(),
        ];
        final facts = BlindLogic.settle(
          rows,
          alphabet: abc,
          level: BlindLevel.obvious,
        );
        final keys = BlindPencil(5).keyboard(facts);
        for (final ch in abc) {
          final text = say(ch, rows);
          if (keys[ch] != null) {
            expect(text, contains('worked out from the counts'), reason: ch);
          }
          expect(text, isNot(matches(RegExp('green|yellow|words that|%'))));
        }
      }
    });
  });

  Future<void> open(WidgetTester tester, GameMode mode) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 8, mode: mode);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: mode.multi
            ? MultiGamePage(bank: bank, random: Random(7))
            : GamePage(bank: bank, mode: mode, random: Random(7)),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> play(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  Finder key(String ch) =>
      find.descendant(of: find.byType(LetterKeyboard), matching: find.text(ch));

  Future<String> press(WidgetTester tester, String ch) async {
    await tester.longPress(key(ch));
    await tester.pumpAndSettle();
    expect(find.text('$ch · the key'), findsOneWidget);
    final text = tester.widget<Text>(_why).data!;
    await tester.tap(find.byKey(const ValueKey('dialog-close')));
    await tester.pumpAndSettle();
    return text;
  }

  for (final mode in [GameMode.classic, GameMode.lockdown, GameMode.blind]) {
    testWidgets('${mode.name}: a long press says why, types nothing and counts '
        'as used', (tester) async {
      await open(tester, mode);
      expect(await press(tester, 'c'), 'not guessed yet');
      expect(appState.gestureTips.counts[Gesture.longPressKey]!.lastUsed, 0);
      final state = tester.state(find.byType(GamePage)) as dynamic;
      expect((state.input.slots as List).every((s) => s == ''), isTrue);
      state.answer = 'eagle';
      await play(tester, 'crane');
      // pressed while the row still turns: the whole row is told
      final text = await press(tester, 'e');
      expect(
        text,
        mode == GameMode.blind
            ? 'no colour yet: guess 1, place 5'
            : 'right place: guess 1, place 5',
      );
      expect(tester.takeException(), isNull);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('quartet: each board in turn, on the split key', (tester) async {
    await open(tester, GameMode.quartet);
    await play(tester, 'crane');
    await tester.pumpAndSettle();
    final game = (tester.state(find.byType(MultiGamePage)) as dynamic).game;
    expect(find.byKey(const ValueKey('quad-e')), findsOneWidget);
    expect(
      await press(tester, 'e'),
      [
        for (var b = 0; b < 4; b++)
          'board ${b + 1} · ${switch (evaluate(game.boards[b].answer as String, 'crane')[4]) {
            Mark.correct => 'right place: guess 1, place 5',
            Mark.present => 'wrong place: guess 1, place 5',
            Mark.absent => 'not in the word: guess 1',
          }}',
      ].join('\n'),
    );
    expect(await press(tester, 'z'), 'not guessed yet');
    // a board found has no more to say
    await play(tester, game.boards[1].answer as String);
    await tester.pumpAndSettle();
    expect(await press(tester, 'e'), contains('board 2 · solved'));
  });

  testWidgets('relay race: the word that is on', (tester) async {
    await open(tester, GameMode.relay);
    await play(tester, 'crane');
    await tester.pumpAndSettle();
    expect(await press(tester, 'e'), startsWith('word 1 · '));
  });

  testWidgets('a screen reader has it as the long press of the key', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await open(tester, GameMode.quartet);
    await play(tester, 'crane');
    await tester.pumpAndSettle();
    final node = tester.getSemantics(
      find.bySemanticsLabel(RegExp('^e, board 1 ')),
    );
    tester.binding.performSemanticsAction(
      SemanticsActionEvent(
        type: SemanticsAction.longPress,
        viewId: tester.view.viewId,
        nodeId: node.id,
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(_why).data, startsWith('board 1 · '));
    handle.dispose();
  });

  testWidgets('the number pad gives the sign, not its face', (tester) async {
    String? asked;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LetterKeyboard(
            letters: const {},
            numberPad: true,
            onInfo: (ch) => asked = ch,
            onLetter: (_) {},
            onEnter: () {},
            onBack: () {},
            onBlank: () {},
          ),
        ),
      ),
    );
    await tester.longPress(find.text('×'));
    expect(asked, '*');
    asked = null;
    await tester.longPress(find.text('⌫'));
    expect(asked, isNull);
  });

  testWidgets('its tip comes once a key has a colour, and goes when used', (
    tester,
  ) async {
    await open(tester, GameMode.classic);
    final tips = appState.gestureTips;
    for (final g in Gesture.values) {
      if (g != Gesture.longPressKey) tips.counts[g]!.lastUsed = 0;
    }
    tips.tip = null;
    tips.lastTipGame = -1;
    final tip = find.text(tipText(Gesture.longPressKey));
    expect(
      tipText(Gesture.longPressKey),
      'an extra, if you like · long press a key to see why',
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA, character: 'a');
    await tester.pump();
    expect(tip, findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
    await play(tester, 'crane');
    await tester.pumpAndSettle();
    expect(tip, findsOneWidget);
    await press(tester, 'c');
    expect(tip, findsNothing);
  });
}
