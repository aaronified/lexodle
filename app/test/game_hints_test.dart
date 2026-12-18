import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/hint_pick.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart' show toastLiftGap;
import 'package:lexodle/ui_kit.dart' show BoardFloat;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('hint_pick', () {
    const abc = {'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'r', 's', 't', 'o'};

    test('grey is never a letter of the answer or one already guessed', () {
      for (final guesses in [
        <String>[],
        ['crane'],
        ['crane', 'trove'],
      ]) {
        final p = pickGrey('shore', guesses, abc)!;
        expect(p.kind, HintKind.grey);
        expect('shore'.contains(p.letter), isFalse);
        expect(guesses.any((g) => g.contains(p.letter)), isFalse);
      }
    });

    test('grey is null when every letter is in or guessed', () {
      expect(pickGrey('abc', [], {'a', 'b', 'c'}), isNull);
    });

    test('yellow is a letter in the answer that is not green yet', () {
      final p = pickYellow('shore', ['sport'])!;
      // s and o... s is green; o is in the answer, not green
      expect('hore'.contains(p.letter), isTrue);
      expect(p.letter, isNot('s'));
      expect(pickYellow('shore', ['shore']), isNull);
    });

    test('yellow prefers a letter not yet guessed', () {
      // s, h, o, r are guessed; only e is fresh
      expect(pickYellow('shore', ['rosht'])!.letter, 'e');
    });

    test('yellow is null once every letter of the answer has been guessed', () {
      // deeds: s is green, e and d are shown yellow: nothing new to say
      expect(pickYellow('deeds', ['tares', 'child', 'takes']), isNull);
      expect(noHintText(HintKind.yellow), contains('every letter'));
      expect(noHintText(HintKind.green), 'nothing left to hint at');
      // with a letter of the answer not yet guessed it is that letter
      expect(pickYellow('deeds', ['tares', 'bulky'])!.letter, 'd');
    });

    test('green is a place that is not green yet, with its letter', () {
      final p = pickGreen('shore', ['sport'])!;
      expect(p.pos, isNot(0));
      expect(p.letter, 'shore'[p.pos]);
      expect(pickGreen('shore', ['shore']), isNull);
    });

    test('green skips the places an earlier hint gave', () {
      final first = pickGreen('abcd', ['abxx'])!;
      final second = pickGreen('abcd', ['abxx'], taken: [first])!;
      expect({first.pos, second.pos}, {2, 3});
      expect(pickGreen('abcd', ['abxx'], taken: [first, second]), isNull);
    });

    test('hints of one board and kind are grouped, in the order they came', () {
      const g1 = HintPick(HintKind.green, 'i', 1);
      const y = HintPick(HintKind.yellow, 'n');
      const g2 = HintPick(HintKind.green, 'h', 4);
      const other = HintPick(HintKind.green, 'e', 0, 2);
      final groups = groupHints([g1, y, g2, other]);
      expect(groups.map((g) => (g.board, g.kind, g.picks.length)).toList(), [
        (0, HintKind.green, 2),
        (0, HintKind.yellow, 1),
        (2, HintKind.green, 1),
      ]);
      expect(groups.first.picks.map((p) => p.letter), ['i', 'h']);
    });

    test('the pick is a random draw, not a function of the answer', () {
      hintRandom = Random(1);
      final a = pickHint(HintKind.grey, 'shore', ['crane'], abc)!;
      hintRandom = Random(1);
      final b = pickHint(HintKind.grey, 'shore', ['crane'], abc)!;
      expect(a.letter, b.letter);
      final seen = <String>{};
      for (var i = 0; i < 40; i++) {
        seen.add(pickHint(HintKind.grey, 'shore', ['crane'], abc)!.letter);
      }
      expect(seen.length, greaterThan(1));
    });
  });

  group('hinted keys', () {
    test('a yellow hint turns its key yellow, a green one green', () {
      final keys = withHintedKeys(const {}, const [
        HintPick(HintKind.yellow, 'l'),
        HintPick(HintKind.green, 'e', 2),
        HintPick(HintKind.grey, 'z'),
      ]);
      expect(keys, {'l': Mark.present, 'e': Mark.correct});
    });

    test('a key a guess found is never made worse', () {
      final keys = withHintedKeys(
        const {'a': Mark.correct, 'b': Mark.present, 'c': Mark.absent},
        const [
          HintPick(HintKind.yellow, 'a'),
          HintPick(HintKind.green, 'b', 1),
          HintPick(HintKind.yellow, 'd'),
        ],
      );
      expect(keys['a'], Mark.correct);
      expect(keys['b'], Mark.correct);
      expect(keys['c'], Mark.absent);
      expect(keys['d'], Mark.present);
    });

    test('a green hint never goes back to yellow', () {
      final keys = withHintedKeys(const {}, const [
        HintPick(HintKind.green, 'r', 0),
        HintPick(HintKind.yellow, 'r'),
      ]);
      expect(keys['r'], Mark.correct);
    });
  });

  group('game screen', () {
    late WordBank bank;

    Future<void> open(
      WidgetTester tester, {
      bool unlocked = true,
      GameMode mode = GameMode.classic,
    }) async {
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'fr', length: 4, tries: 6, mode: mode);
      appState.lex.veteran = unlocked;
      appState.lex.balance = 100;
      appState.lex.freeHints = 1;
      bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
        ),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(bank: bank, random: Random(7)),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
    }

    Future<void> hold(WidgetTester tester, HintKind k) async {
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey('hint-${k.name}'))),
      );
      await tester.pump();
      await tester.pump(holdDuration + const Duration(milliseconds: 100));
      await g.up();
      await tester.pump();
      // the hint's toast comes once the tray has made way for the keyboard
      await tester.pump();
    }

    testWidgets('the bar shows only once lex is unlocked', (tester) async {
      await open(tester, unlocked: false);
      expect(find.byType(HintBar), findsNothing);
    });

    testWidgets('a blind game has the hint bar too', (tester) async {
      await open(tester, mode: GameMode.blind);
      expect(find.byType(HintBar), findsOneWidget);
    });

    testWidgets('the bar shows, and the tray swaps with the keyboard', (
      tester,
    ) async {
      await open(tester);
      expect(find.byType(HintBar), findsOneWidget);
      expect(find.byType(LetterKeyboard), findsOneWidget);
      await tester.tap(find.byType(HintBar));
      await tester.pump();
      expect(find.byType(LetterKeyboard), findsNothing);
      expect(find.byType(HintHoldRow), findsNWidgets(3));
      expect(
        find.text('a hint makes this game pay 0 lex. your streak is safe.'),
        findsOneWidget,
      );
      await tester.tap(find.text('back to the keyboard'));
      await tester.pump();
      expect(find.byType(LetterKeyboard), findsOneWidget);
      expect(find.byType(HintHoldRow), findsNothing);
    });

    testWidgets('a free hint goes first, and there is no undo', (tester) async {
      await open(tester);
      await tester.tap(find.byType(HintBar));
      await tester.pump();
      await hold(tester, HintKind.yellow);
      expect(appState.freeHints, 0);
      expect(appState.lexBalance, 100);
      expect(find.byType(HintHoldRow), findsNothing);
      expect(find.byType(HintMiniRow), findsOneWidget);
      expect(find.text('free hint used'), findsOneWidget);

      // a hint is spent: the toast offers no undo
      expect(find.text('undo'), findsNothing);
      await tester.pump(const Duration(milliseconds: 400));
      expect(appState.freeHints, 0);
      expect(find.byType(HintMiniRow), findsOneWidget);
    });

    testWidgets('the toast of a hint sits above the pills, not on the keys', (
      tester,
    ) async {
      await open(tester);
      await tester.tap(find.byType(HintBar));
      await tester.pump();
      await hold(tester, HintKind.yellow);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('free hint used'), findsOneWidget);
      final toast = tester.getRect(find.byKey(const ValueKey('toast')));
      final pills = tester.getRect(find.byType(TimerPill));
      final keys = tester.getRect(find.byType(LetterKeyboard));
      expect(toast.bottom, lessThanOrEqualTo(keys.top));
      expect(toast.bottom, lessThanOrEqualTo(pills.top));
      expect(toast.bottom, greaterThan(pills.top - toastLiftGap - 3));
    });

    testWidgets('the toast of a hint goes with the game', (tester) async {
      await open(tester);
      await tester.tap(find.byType(HintBar));
      await tester.pump();
      await hold(tester, HintKind.yellow);
      expect(find.text('free hint used'), findsOneWidget);
      // the game is left (the page goes): its toast does not stay on the next
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: Text('today'))),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('free hint used'), findsNothing);
    });

    testWidgets('the hints bought never cover the boards: room is left', (
      tester,
    ) async {
      await open(tester);
      appState.lex.freeHints = 0;
      appState.lex.balance = 400;
      for (final k in [HintKind.green, HintKind.yellow, HintKind.grey]) {
        await tester.tap(find.byType(HintBar));
        await tester.pump();
        await hold(tester, k);
        await tester.pumpAndSettle(const Duration(seconds: 5));
      }
      expect(find.byType(HintMiniRow), findsNWidgets(3));
      final floatH = tester.getSize(find.byType(BoardFloat)).height;
      expect(floatH, greaterThan(BoardFloat.room + 40));
      final pad = tester
          .widget<SingleChildScrollView>(
            find.byKey(const ValueKey('boards-scroll')),
          )
          .padding!
          .resolve(TextDirection.ltr);
      // the scroll leaves at least the float's height under the last row
      expect(pad.bottom, greaterThanOrEqualTo(floatH));
    });

    for (final (kind, mark) in [
      (HintKind.yellow, Mark.present),
      (HintKind.green, Mark.correct),
    ]) {
      testWidgets('a ${kind.name} hint marks its key', (tester) async {
        await open(tester);
        Map<String, Mark> marks() =>
            tester.widget<LetterKeyboard>(find.byType(LetterKeyboard)).marks;
        expect(marks().values, isNot(contains(mark)));
        await tester.tap(find.byType(HintBar));
        await tester.pump();
        await hold(tester, kind);
        expect(marks().values.where((m) => m == mark), hasLength(1));
        await tester.pumpAndSettle(const Duration(seconds: 5));
      });
    }

    testWidgets('with no free hint it costs lex', (tester) async {
      await open(tester);
      appState.lex.freeHints = 0;
      await tester.tap(find.byType(HintBar));
      await tester.pump();
      await hold(tester, HintKind.grey);
      expect(appState.lexBalance, 100 - HintKind.grey.price);
      expect(find.text('hint bought · -10 lex'), findsOneWidget);
      expect(find.byType(HintMiniRow), findsOneWidget);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });
  });
}
