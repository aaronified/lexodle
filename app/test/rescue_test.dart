import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/given_rows.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/rescue.dart';
import 'package:lexodle/words.dart';

/// The words a rescue opens with.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<WordBank> bankOf(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  test('the letters coloured are counted once each', () {
    // e green in one and yellow in the other
    expect(colouredLetters('crane', ['stole', 'metro']), {'e', 'r'});
    expect(colouredLetters('crane', ['moist']), isEmpty);
    expect(rescueFits(['crane'], ['moist']), isFalse);
    expect(rescueFits(['crane'], ['moist', 'pluck']), isTrue);
    expect(rescueFits(['crane'], ['crank']), isFalse);
  });

  test('three words, none the answer, one to three letters coloured', () async {
    for (final code in ['en', 'fr', 'tr', 'ru']) {
      final bank = await bankOf(code);
      final plain = code == 'en';
      for (final length in bank.language.lengths) {
        final draw = randomDraw(
          bank.answers(length),
          bank.drawWeights(length, Draw.sigmoid),
          Random(7),
        );
        for (var i = 0; i < 40; i++) {
          final answer = draw(0);
          final given = pickRescue([answer], draw, plain: plain);
          final why = '$code $length $answer $given';
          expect(given.toSet(), hasLength(rescueWords), reason: why);
          expect(given, isNot(contains(answer)), reason: why);
          expect(
            rescueFits([answer], given, plain: plain),
            isTrue,
            reason: why,
          );
        }
      }
    }
  });

  test('four boards keep the limit on each, up to eight letters', () async {
    final bank = await bankOf('en');
    for (final length in [4, 5, 8]) {
      final draw = randomDraw(
        bank.answers(length),
        bank.drawWeights(length, Draw.sigmoid),
        Random(3),
      );
      for (var i = 0; i < 20; i++) {
        final answers = [for (var b = 0; b < 4; b++) draw(0)];
        final given = pickRescue(answers, draw, plain: true);
        expect(given.toSet(), hasLength(rescueWords));
        expect(rescueFits(answers, given, plain: true), isTrue);
      }
    }
  });

  test('a list with no room gives the closest there is, and ends', () {
    const words = ['crane', 'crank', 'brane', 'crate'];
    final draw = randomDraw(words, const [1, 1, 1, 1], Random(1));
    final given = pickRescue(['crane'], draw);
    expect(given.toSet(), {'crank', 'brane', 'crate'});
    expect(rescueFits(['crane'], given), isFalse);
    // fewer words than are asked for
    final few = randomDraw(words.take(2).toList(), const [1, 1], Random(1));
    expect(pickRescue(['crane'], few), ['crank']);
  });

  test('a word skipped never opens a game, nor one of no weight', () {
    const words = ['moist', 'pluck', 'rabid', 'fetch', 'gland', 'swift'];
    final draw = randomDraw(words, const [1, 1, 1, 1, 1, 0], Random(5));
    for (var i = 0; i < 20; i++) {
      final given = pickRescue(['crane'], draw, skip: (w) => w == 'pluck');
      expect(given, hasLength(rescueWords));
      expect(given, isNot(contains('pluck')));
      expect(given, isNot(contains('swift')));
    }
  });

  testWidgets('the panel moves no tile sideways', (t) async {
    await t.pumpWidget(
      const MaterialApp(
        home: Center(
          child: GivenRows(
            child: SizedBox(key: ValueKey('rows'), width: 200, height: 90),
          ),
        ),
      ),
    );
    final rows = t.getRect(find.byKey(const ValueKey('rows')));
    final panel = t.getRect(find.byKey(const ValueKey('given-panel')));
    expect(rows.width, 200);
    expect((rows.left - panel.left, panel.right - rows.right), (5, 5));
  });
}
