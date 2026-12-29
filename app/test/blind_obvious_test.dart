import 'package:lexodle/blind_obvious.dart';
// The obvious rules of a blind game: what the game itself colours for the
// player. The exact logic (the study page) fixes more, and its red dots are
// exact; in the game the red dots are the plain ones (counts and coloured
// tiles), so a colour only a long deduction refuses is left to the player.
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
        'wrong place: b, l and i are out (guesses 2 and 8); guess 4 has 2 right '
        'letters and only m and p are left, so both are in the word; 0 '
        'in place, so it is elsewhere.',
      );
    });

    test('elden: one guess alone does not settle which e is the green', () {
      // l, d and n are out; the one green is an e, but that the other e is
      // not green needs guess 1 (e is not in place 4): left to the player
      expect(show(f, 8), '.xx.x');
      expect(show(e, 8), 'gxxxx');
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

    test('the red dots follow the level: a deduction is not given away', () {
      final p = BlindPencil(5);
      // grey on the m of minds: open in the game, and wrong. The m of blimp is
      // yellow on the board, so a letter grey and yellow is a red dot at once
      p.put('minds', 5, 0, Mark.absent);
      expect(p.shown(f, 'minds', 5, 0), Mark.absent);
      expect(p.wrong(f, 5, 0), isTrue);
      // the study page's exact logic colours it itself
      expect(e.tile(5, 0), Mark.present);
      // yellow, its colour, has none
      p.clearRow('minds', 5);
      p.put('minds', 5, 0, Mark.present);
      expect(p.wrong(f, 5, 0), isFalse);
      // the keys follow what the game fixed: s is not greyed for the player
      expect(p.keyboard(f)['s'], isNull);
      expect(p.keyboard(e)['s'], Mark.absent);
    });
  });

  test('the game of icing: nothing is chained from guess to guess', () {
    final rows = [
      for (final g in 'tares child young ching chore actor'.split(' '))
        rowOf('icing', g),
    ];
    final f = obvious(rows);
    // a, t, r are out, and what chore says of c and h (not in places 1 and 2)
    // is not carried to ching or actor: the three greens of ching are not
    // found from the counts of one guess
    expect(show(f, 0), 'xxxxx');
    expect(show(f, 3), '.....');
    expect(show(f, 5), 'x.x.x');
    // the exact logic does chain them
    expect(exact(rows).tile(5, 1), Mark.correct);
    expect(exact(rows).tile(3, 0), Mark.present);
  });

  test('two colours that conflict name each other', () {
    final f = exact([
      const BlindRow('child', 1, 2),
      const BlindRow('chart', 1, 0),
    ]);
    final p = BlindPencil(5);
    // the taps go grey, yellow, green: three to green on child (it has two
    // yellows to place), two on chart (it has none, so yellow is passed)
    for (var k = 0; k < 3; k++) {
      p.tap(f, 'child', 0, 2);
    }
    expect(p.own('child', 0, 2), Mark.correct);
    expect(p.conflict(f, 0, 2), isNull);
    for (var k = 0; k < 2; k++) {
      p.tap(f, 'chart', 1, 2);
    }
    expect(p.own('chart', 1, 2), Mark.correct);
    expect(p.conflict(f, 0, 2), [(1, 2)]);
    expect(p.conflict(f, 1, 2), [(0, 2)]);
  });

  test('once the letters of the word are all found, the others are out', () {
    // the word is faith: the last guesses find a, i, t, f and h
    final o = BlindObvious(const [
      BlindRow('tares', 1, 1),
      BlindRow('child', 1, 1),
      BlindRow('young', 0, 0),
      BlindRow('ching', 1, 1),
      BlindRow('chits', 2, 1),
      BlindRow('fowls', 1, 0),
      BlindRow('coins', 1, 0),
      BlindRow('caddy', 1, 0),
      BlindRow('cords', 0, 0),
    ], alphabet: 'abcdefghijklmnopqrstuvwxyz'.split(''));
    for (final ch in 'aithf'.split('')) {
      expect(o.letters[ch], Mark.present, reason: ch);
    }
    for (final ch in 'bcdegjklmnopqrsuvwxyz'.split('')) {
      expect(o.letters[ch], Mark.absent, reason: ch);
    }
    expect(o.outWhy['q']!(), contains('all found'));
  });
}
