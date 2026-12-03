// The obvious rules of a blind game: what the game itself colours for the
// player. The exact logic (the study page) fixes more; the red dots are exact
// at both levels.
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_pencil.dart';
import 'package:lexodle/logic.dart';

BlindRow rowOf(String secret, String guess) {
  final m = evaluate(secret, guess);
  return BlindRow(
    guess,
    m.where((x) => x == Mark.correct).length,
    m.where((x) => x == Mark.present).length,
  );
}

const abc = 'abcdefghijklmnopqrstuvwxyz';

BlindFacts obvious(List<BlindRow> rows) =>
    BlindLogic.settle(rows, alphabet: abc.split(''), level: BlindLevel.obvious);

BlindFacts exact(List<BlindRow> rows) =>
    BlindLogic.settle(rows, alphabet: abc.split(''));

String show(BlindFacts f, int r) => [
  for (var i = 0; i < f.rows[r].word.length; i++)
    switch (f.tile(r, i)) {
      Mark.correct => 'g',
      Mark.present => 'y',
      Mark.absent => 'x',
      null => '.',
    },
].join();

void main() {
  test('none right: every letter of the guess is out', () {
    final f = obvious([const BlindRow('crane', 0, 0)]);
    expect(show(f, 0), 'xxxxx');
    expect(f.letters['c'], Mark.absent);
    expect(f.why(0, 0), 'grey: guess 1 has no right letter, so c is out.');
  });

  test('all right: every letter is in the word, green or yellow', () {
    expect(show(obvious([const BlindRow('abcde', 5, 0)]), 0), 'ggggg');
    final off = obvious([const BlindRow('abcde', 0, 5)]);
    expect(show(off, 0), 'yyyyy');
    expect(off.letters['z'], Mark.absent);
    // some in place, some not: in the word, the colour is the player's
    final mixed = obvious([const BlindRow('abcde', 2, 3)]);
    expect(show(mixed, 0), '.....');
    expect(mixed.letters['a'], Mark.present);
    expect(BlindPencil(5).keyboard(mixed)['a'], Mark.present);
  });

  test('all found: the other tiles of the guess are grey', () {
    // abcde is the word's a and b in place, and fghab has two right letters:
    // they are the a and the b, not in place
    final f = obvious([
      const BlindRow('abxyz', 2, 0),
      const BlindRow('xyzqq', 0, 0),
      const BlindRow('fgabh', 0, 2),
    ]);
    expect(show(f, 0), 'ggxxx');
    expect(show(f, 2), '.....');
    final g = obvious([
      const BlindRow('abxyz', 2, 0),
      const BlindRow('xyzqq', 0, 0),
      const BlindRow('abfgh', 2, 0),
    ]);
    expect(show(g, 2), 'ggxxx');
    expect(g.letters['f'], Mark.absent);
    expect(
      g.why(2, 2),
      'grey: the 2 right letters of guess 3 are all found (a and b), so f is '
      'not one more.',
    );
  });

  test('guesses that share no letter rule out the rest', () {
    final f = BlindLogic.settle(
      [
        const BlindRow('tares', 0, 3),
        const BlindRow('found', 0, 2),
        const BlindRow('lymph', 0, 0),
      ],
      alphabet: 'tareslymphfoundz'.split(''),
      level: BlindLevel.obvious,
    );
    expect(f.letters['z'], Mark.absent);
    expect(f.letters['l'], Mark.absent);
  });

  group('the game of empty', () {
    final rows = [
      for (final g
          in 'tares child young blimp ramen minds glide blink elden'.split(' '))
        rowOf('empty', g),
    ];
    final f = obvious(rows), e = exact(rows);

    test('blimp: b, l and i out, so m and p are yellow', () {
      expect(show(f, 3), 'xxxyy');
      expect(
        f.why(3, 3),
        'yellow: b, l and i are out (guesses 2 and 8); guess 4 has 2 right '
        'letters and only m and p are left, so both are in the word; 0 '
        'greens, so not in place.',
      );
    });

    test('elden: the first e is green, the second a copy too many', () {
      expect(show(f, 8), 'gxxxx');
      expect(
        f.why(8, 0),
        'green: l, d and n are out (guesses 2 and 8); guess 9 has 1 in '
        'place, and only e (place 1) can still be: e is not in place 4 '
        '(guess 1).',
      );
      expect(
        f.why(8, 3),
        'grey: the right letter of guess 9 is found (e), so this e is a copy '
        'too many.',
      );
    });

    test('what takes several guesses weighed together stays open', () {
      // minds has one right letter, m or s; blimp put m in the word, so it
      // is the m: the exact logic says so, the obvious rules do not
      expect(show(f, 5), '.xxx.');
      expect(show(e, 5), 'yxxxx');
      expect(show(f, 0), '.....');
      expect(show(e, 0), 'yxxyx');
      // the exact facts explain an obvious tile the same way, and name the
      // guesses that force one that is not
      expect(e.why(3, 3), f.why(3, 3));
      expect(e.why(5, 0), isNull);
      expect(e.forcingRows(5, 0), [3, 5, 7]);
      expect(f.letters['s'], isNull);
      expect(e.letters['s'], Mark.absent);
    });

    test('the red dots are exact: a colour only the exact logic refuses', () {
      final p = BlindPencil(5);
      // grey on the m of minds: open in the game, and wrong
      for (var t = 0; t < 3; t++) {
        expect(p.tap(f, 'minds', 5, 0), isNull);
      }
      expect(p.shown(f, 'minds', 5, 0), Mark.absent);
      expect(p.wrong(f, 5, 0), isTrue);
      expect(p.conflict(f, 5, 0), isEmpty);
      // yellow, its colour, has none
      p.clearRow('minds', 5);
      p.tap(f, 'minds', 5, 0);
      p.tap(f, 'minds', 5, 0);
      expect(p.wrong(f, 5, 0), isFalse);
      // the keys follow what the game fixed: s is not greyed for the player
      expect(p.keyboard(f)['s'], isNull);
      expect(p.keyboard(e)['s'], Mark.absent);
    });
  });

  test('the game of icing: the c of actor is green', () {
    final rows = [
      for (final g in 'tares child young ching chore actor'.split(' '))
        rowOf('icing', g),
    ];
    final f = obvious(rows);
    // chore has no green, so c and h are not in places 1 and 2: the three
    // greens of ching are i, n, g; a, t, r are out and place 4 holds the n,
    // which leaves the c of actor for its green
    expect(show(f, 3), '..ggg');
    expect(show(f, 2), 'xxxgg');
    expect(show(f, 5), 'xgxxx');
    expect(
      f.why(5, 1),
      'green: a, t and r are out (guess 1); guess 6 has 1 in place, and only '
      'c (place 2) can still be: place 4 holds n (guess 4).',
    );
    // the c of ching is yellow by the exact logic only
    expect(f.tile(3, 0), isNull);
    expect(exact(rows).tile(3, 0), Mark.present);
  });

  test('two colours that conflict name each other', () {
    final f = exact([
      const BlindRow('child', 1, 2),
      const BlindRow('chart', 1, 0),
    ]);
    final p = BlindPencil(5);
    p.tap(f, 'child', 0, 2);
    expect(p.conflict(f, 0, 2), isNull);
    p.tap(f, 'chart', 1, 2);
    expect(p.conflict(f, 0, 2), [(1, 2)]);
    expect(p.conflict(f, 1, 2), [(0, 2)]);
  });
}
