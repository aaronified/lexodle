// The speed of the colour logic of a blind game: it runs on the screen's own
// thread after each guess and each pencilled colour, so it has a budget of
// steps (see `BlindLogic.budget`) and a generous bound in time here.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_logic.dart';
import 'package:lexodle/logic.dart';

BlindRow rowOf(String secret, String guess) {
  final m = evaluate(secret, guess);
  return BlindRow(
    guess,
    m.where((x) => x == Mark.correct).length,
    m.where((x) => x == Mark.present).length,
  );
}

void main() {
  const abc = 'abcdefghijklmnopqrstuvwxyz';
  for (final (n, tries, games) in [(5, 10, 60), (8, 14, 60)]) {
    test('games of $n letters and up to $tries guesses stay in budget', () {
      // no word list: the guesses are any strings of letters, which settle
      // less than words chosen with care and so are the harder case
      final rnd = Random(n);
      String word() =>
          [for (var i = 0; i < n; i++) abc[rnd.nextInt(abc.length)]].join();
      final micros = <int>[], steps = <int>[];
      final dotMicros = <int>[], dotSteps = <int>[];
      for (var g = 0; g < games; g++) {
        final secret = word();
        final rows = <BlindRow>[];
        for (var k = 0; k < tries; k++) {
          rows.add(rowOf(secret, word()));
          final watch = Stopwatch()..start();
          final facts = BlindLogic.settle(
            List.of(rows),
            alphabet: abc.split(''),
          );
          watch.stop();
          expect(facts.exact, isTrue, reason: 'game $g, guess $k');
          // the first games warm the code up: they are not timed
          if (g >= 10) micros.add(watch.elapsedMicroseconds);
          steps.add(BlindLogic.steps);
          // a pencil: a third of the tiles, mostly true, one in thirty wrong
          final pencil = [
            for (final r in rows)
              [
                for (final m in evaluate(secret, r.word))
                  rnd.nextInt(3) != 0
                      ? null
                      : rnd.nextInt(30) == 0
                      ? Mark.values[rnd.nextInt(3)]
                      : m,
              ],
          ];
          watch
            ..reset()
            ..start();
          facts.dots(pencil);
          watch.stop();
          if (g >= 10) dotMicros.add(watch.elapsedMicroseconds);
          dotSteps.add(BlindLogic.steps);
        }
      }
      for (final l in [micros, steps, dotMicros, dotSteps]) {
        l.sort();
      }
      int at(List<int> l, double q) =>
          l[min(l.length - 1, (l.length * q).floor())];
      String ms(int us) => (us / 1000).toStringAsFixed(2);
      // ignore: avoid_print
      print(
        'n=$n, ${steps.length} calls. settle: steps p50 ${at(steps, .5)}, '
        'p99 ${at(steps, .99)}, max ${steps.last}; ms p50 '
        '${ms(at(micros, .5))}, p99 ${ms(at(micros, .99))}, max '
        '${ms(micros.last)}. dots: steps p50 ${at(dotSteps, .5)}, p99 '
        '${at(dotSteps, .99)}, max ${dotSteps.last}; ms p50 '
        '${ms(at(dotMicros, .5))}, p99 ${ms(at(dotMicros, .99))}, max '
        '${ms(dotMicros.last)}',
      );
      // the steps do not depend on the machine: well inside the budget
      expect(at(steps, .99), lessThan(BlindLogic.budget ~/ 2));
      expect(at(dotSteps, .99), lessThan(BlindLogic.dotsBudget));
      // the time does: the aim is 15 ms, the bound is for a slow machine
      expect(at(micros, .99), lessThan(150 * 1000));
      expect(at(dotMicros, .99), lessThan(150 * 1000));
    });
  }
}
