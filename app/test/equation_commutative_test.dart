import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/logic.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('commutative variants', () {
    test('a product or a sum with its numbers in another order', () {
      expect(commutativeVariant('6*92=552', '92*6=552'), isTrue);
      expect(commutativeVariant('3+4*5=23', '4*5+3=23'), isTrue);
      expect(commutativeVariant('3+4*5=23', '5*4+3=23'), isTrue);
      expect(commutativeVariant('12+30-5=37', '30+12-5=37'), isTrue);
      expect(commutativeVariant('12+30-5=37', '30-5+12=37'), isTrue);
      expect(commutativeVariant('6*8/4=12', '8*6/4=12'), isTrue);
    });

    test('not the same, not a subtraction or a division turned round', () {
      expect(commutativeVariant('6*92=552', '6*92=552'), isFalse);
      expect(commutativeVariant('12-5=7', '5-12=7'), isFalse);
      expect(commutativeVariant('8/4*3=6', '4/8*3=6'), isFalse);
      expect(commutativeVariant('12+30-5=37', '12+30+5=37'), isFalse);
      expect(commutativeVariant('6*92=552', '12*46=552'), isFalse);
    });
  });

  group('the chance of winning on the last try', () {
    test('reorderings the app accepts count towards it', () {
      const left = ['3+4*5=23', '4*5+3=23', '5*4+3=23', '3+5*4=23'];
      final m = scoreGuess(
        left,
        left.first,
        1,
        finalTry: true,
        solved: true,
        triesLeft: 1,
      );
      expect(m.winChance, 1);
      expect(m.skill, 100);
      expect(m.luck, 0);
    });

    test('the best chance is that of the largest set of reorderings', () {
      const left = ['3+4*5=23', '4*5+3=23', '6*92=552'];
      final m = scoreGuess(left, '6*92=552', 1, finalTry: true, triesLeft: 1);
      expect(m.winChance, closeTo(1 / 3, 1e-9));
      expect(m.skill, closeTo(50, 1e-9));
      expect(m.luck, closeTo(-100 / 3, 1e-9));
      // a guess that is not among them cannot win
      final out = scoreGuess(left, '92*6=552', 1, finalTry: true, triesLeft: 1);
      expect(out.winChance, 0);
      expect(out.skill, 0);
    });
  });

  test('the solver\'s last try is of the largest set of reorderings', () async {
    const left = ['6*92=552', '3+4*5=23', '4*5+3=23'];
    final r = (await recommendWithin(left, left, 1))!;
    expect(r.word, '3+4*5=23');
    expect(r.winChance, closeTo(2 / 3, 1e-9));
  });

  group('the answer once a guess is made', () {
    List<Mark> clue(String answer, String g) => evaluate(answer, g);

    test('a variant no clue rules out is the answer', () {
      const answer = '6*92=552';
      const first = '4+5*7=39';
      expect(
        settledEquation(answer, '92*6=552', [first], [clue(answer, first)]),
        '92*6=552',
      );
    });

    test('a variant an earlier clue rules out is not', () {
      const answer = '6*92=552';
      // the 6 and the * are green in the first places: 92*6 cannot be it
      const first = '6*13=78 ';
      expect(clue(answer, first).first, Mark.correct);
      expect(
        settledEquation(answer, '92*6=552', [first], [clue(answer, first)]),
        answer,
      );
    });

    test('the first guess has no clue to break', () {
      const answer = '6*92=552';
      expect(settledEquation(answer, '92*6=552', [], []), '92*6=552');
      expect(settledEquation(answer, '6*92=552', [], []), answer);
      expect(settledEquation(answer, '5+4*8=37', [], []), answer);
    });
  });

  group('in the game', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('a variant no clue rules out wins at once', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', mode: GameMode.equations);
      appState.lex.veteran = true;
      final bank = (await tester.runAsync(
        () async => Equations.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            mode: GameMode.equations,
            practice: true,
            daily: const Daily('', '6*92=552', length: 8, tries: 5),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      Future<void> type(String w) async {
        for (final ch in w.split('')) {
          await tester.tap(
            find
                .descendant(
                  of: find.byType(LetterKeyboard),
                  matching: find.text(faceOf(ch)),
                )
                .first,
          );
          await tester.pump();
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump();
      }

      await type('4+5*7=39');
      await type('92*6=552');
      await tester.pumpAndSettle();
      expect(find.textContaining('solved in 2'), findsOneWidget);
    });
  });
}
