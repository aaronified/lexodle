import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/liar.dart';
import 'package:lexodle/logic.dart';

const g = Mark.correct, y = Mark.present, n = Mark.absent;

void main() {
  test('every row but the winning one has exactly one false tile', () {
    final random = Random(3);
    String word() => String.fromCharCodes([
      for (var i = 0; i < 5; i++) 97 + random.nextInt(6),
    ]);
    for (var k = 0; k < 4000; k++) {
      final answer = word(), guess = word();
      final row = LiarRow.of(answer, guess);
      expect(row.real, evaluate(answer, guess));
      if (answer == guess) {
        expect(row.won, isTrue);
        expect(row.lie, isNull);
        expect(row.shown, row.real);
        continue;
      }
      final off = [
        for (var i = 0; i < 5; i++)
          if (row.shown[i] != row.real[i]) i,
      ];
      expect(off, [row.lie!.at], reason: '$answer $guess');
      expect(row.shown[row.lie!.at], row.lie!.mark);
      // a row that cannot be is a lie told badly
      expect(row.shown.every((m) => m == g), isFalse);
      final greens = row.shown.where((m) => m == g).length;
      expect(greens == 4 && row.shown.contains(y), isFalse);
    }
  });

  test('the same guess tells the same lie', () {
    final a = LiarRow.of('crane', 'slate'), b = LiarRow.of('crane', 'slate');
    expect(a.lie, b.lie);
    // and the lies of a game are not all in one place
    final places = {
      for (final w in ['slate', 'crank', 'brain', 'pound', 'light', 'moist'])
        LiarRow.of('crane', w).lie!.at,
    };
    expect(places.length, greaterThan(2));
  });

  test('a tap goes through the two other colours, then takes the mark off', () {
    var mark = tapLie(null, 2, y);
    expect(mark, (at: 2, mark: n));
    mark = tapLie(mark, 2, y);
    expect(mark, (at: 2, mark: g));
    expect(tapLie(mark, 2, y), isNull);
    // another tile takes the mark over
    expect(tapLie(mark, 4, n), (at: 4, mark: y));
  });

  test('a lie is caught with the tile and its true colour', () {
    final row = LiarRow('slate', [n, n, g, n, g], (at: 0, mark: y));
    expect(row.caught((at: 0, mark: n)), isTrue);
    expect(row.caught((at: 0, mark: g)), isFalse);
    expect(row.caught((at: 1, mark: g)), isFalse);
    expect(row.caught(null), isFalse);
    final won = LiarRow('crane', [g, g, g, g, g], null);
    expect(liesCaught([row, won], [(at: 0, mark: n), null]), (
      caught: 1,
      told: 1,
    ));
  });

  test('only a marked row colours the keys, as the player reads it', () {
    final row = LiarRow('slate', [n, n, g, n, g], (at: 0, mark: y));
    expect(liarKeys([row], [null]), isEmpty);
    expect(liarKeys([row], [(at: 0, mark: n)]), {
      's': n,
      'l': n,
      'a': g,
      't': n,
      'e': g,
    });
    // a letter grey in one row and coloured in another has no colour
    final other = LiarRow('stony', [y, n, n, n, n], null);
    final keys = liarKeys(
      [row, other],
      [(at: 0, mark: n), (at: 4, mark: y)],
    );
    expect(keys.containsKey('s'), isFalse);
    expect(keys['y'], y);
  });
}
