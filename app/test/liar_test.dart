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

  test('the keys follow every row, marked or not, as it is read', () {
    final row = LiarRow('slate', [n, n, g, n, g], (at: 0, mark: y));
    var keys = liarKeys([row], [null]);
    expect(keys.marks, {'s': y, 'l': n, 'a': g, 't': n, 'e': g});
    expect(keys.split, isEmpty);
    keys = liarKeys([row], [(at: 0, mark: n)]);
    expect(keys.marks['s'], n);
  });

  test('a letter grey in one row and coloured in another has a split key', () {
    final row = LiarRow('slate', [n, n, g, n, g], (at: 0, mark: y));
    final other = LiarRow('stony', [n, n, n, n, n], (at: 4, mark: n));
    final keys = liarKeys([row, other], [null, null]);
    expect(keys.split, {'s': y});
    expect(keys.marks.containsKey('s'), isFalse);
    // one mark on the lying tile makes it whole again
    expect(liarKeys([row, other], [(at: 0, mark: n), null]).split, isEmpty);
    // the winning row settles its letters
    final won = LiarRow('crass', [g, g, g, g, g], null);
    final end = liarKeys([row, other, won], [null, null, null]);
    expect(end.marks['s'], g);
    expect(end.split, isEmpty);
  });

  group('red', () {
    // a mark that leaves the colours of a row as [colours]
    LiarRow row(String w, List<Mark> colours) =>
        LiarRow(w, colours, (at: 0, mark: colours[0]));
    Set<LiarPlace> red(LiarRow a, LiarRow b) =>
        liarRed([a, b], [(at: 0, mark: a.shown[0]), (at: 0, mark: b.shown[0])]);

    test('two letters green in one place', () {
      final a = row('abcde', [n, g, n, n, n]);
      final b = row('fghij', [n, g, n, n, n]);
      expect(red(a, b), {(row: 0, at: 1), (row: 1, at: 1)});
    });

    test('a letter green in a place in one row and not in the other', () {
      final a = row('abcde', [g, n, n, n, n]);
      final b = row('afghi', [y, n, n, n, n]);
      expect(red(a, b), {(row: 0, at: 0), (row: 1, at: 0)});
    });

    test('a letter out of the word in one row and in it in the other', () {
      final a = row('abcde', [n, n, n, n, n]);
      final b = row('fghai', [n, n, n, y, n]);
      expect(red(a, b), {(row: 0, at: 0), (row: 1, at: 3)});
    });

    test('a grey copy beside a coloured one says nothing of the letter', () {
      final a = row('aacde', [y, n, n, n, n]);
      final b = row('fghai', [n, n, n, y, n]);
      expect(red(a, b), isEmpty);
    });

    test('only marked rows are compared, and none once a row has won', () {
      final a = row('abcde', [n, g, n, n, n]);
      final b = row('fghij', [n, g, n, n, n]);
      const mark = (at: 0, mark: n);
      expect(liarRed([a, b], [mark, null]), isEmpty);
      final won = LiarRow('crane', [g, g, g, g, g], null);
      expect(liarRed([a, b, won], [mark, mark, null]), isEmpty);
    });
  });
}
