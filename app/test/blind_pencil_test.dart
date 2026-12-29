import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_pencil.dart';
import 'package:lexodle/logic.dart';

/// A row with the counts [secret] gives [guess].
BlindRow rowOf(String secret, String guess) {
  final m = evaluate(secret, guess);
  return BlindRow(
    guess,
    m.where((x) => x == Mark.correct).length,
    m.where((x) => x == Mark.present).length,
  );
}

/// Taps tile [i] of row [r] [times] times.
void tap(BlindPencil p, BlindFacts f, int r, int i, [int times = 1]) {
  for (var t = 0; t < times; t++) {
    p.tap(f, f.rows[r].word, r, i);
  }
}

/// Pencils [m] on tile [i] of row [r], past the counts if need be.
void put(BlindPencil p, BlindFacts f, int r, int i, Mark? m) =>
    p.put(f.rows[r].word, r, i, m);

/// The red dots of row [r].
List<bool> dots(BlindPencil p, BlindFacts f, int r) => [
  for (var i = 0; i < f.rows[r].word.length; i++) p.wrong(f, r, i),
];

void main() {
  test('a tap cycles grey, yellow, green, none, when the counts have room', () {
    final p = BlindPencil(5);
    final f = BlindLogic.settle([const BlindRow('abcde', 1, 1)]);
    expect(p.tap(f, 'abcde', 0, 0), isNull);
    expect(p.shown(f, 'abcde', 0, 0), Mark.absent);
    tap(p, f, 0, 0);
    expect(p.shown(f, 'abcde', 0, 0), Mark.present);
    tap(p, f, 0, 0);
    expect(p.shown(f, 'abcde', 0, 0), Mark.correct);
    tap(p, f, 0, 0);
    expect(p.shown(f, 'abcde', 0, 0), isNull);
  });

  test('a tap passes over a colour the counts have no room for', () {
    final p = BlindPencil(5);
    // one green and no yellow: a tile goes grey first, then the next tap
    // passes over yellow (no room) and green (the one green is taken)
    final f = BlindLogic.settle([const BlindRow('abcde', 1, 0)]);
    tap(p, f, 0, 0, 2);
    expect(p.shown(f, 'abcde', 0, 0), Mark.correct);
    tap(p, f, 0, 1);
    expect(p.shown(f, 'abcde', 0, 1), Mark.absent);
    tap(p, f, 0, 1);
    expect(p.shown(f, 'abcde', 0, 1), isNull);
    // the green itself: a tap clears it, nothing is passed over
    tap(p, f, 0, 0);
    expect(p.shown(f, 'abcde', 0, 0), isNull);
  });

  test('a letter twice: with the counts met, the other copy goes to grey', () {
    // calls against clean: c green, a and the first l yellow, the second l
    // grey (the secret has one l); the player has c, a, and the first l
    final rows = [const BlindRow('calls', 1, 2)];
    final f = BlindLogic.settle(rows);
    final p = BlindPencil(5);
    // grey, yellow, green: three taps make c green
    tap(p, f, 0, 0, 3);
    tap(p, f, 0, 1, 2); // a: grey, then yellow
    tap(p, f, 0, 2, 2); // the first l: grey, then yellow
    expect(p.shown(f, 'calls', 0, 0), Mark.correct);
    expect(p.shown(f, 'calls', 0, 1), Mark.present);
    expect(p.shown(f, 'calls', 0, 2), Mark.present);
    // the second l: the counts are full of yellow, so the first tap is grey,
    // and the next one, with no room for yellow or green, clears it
    tap(p, f, 0, 3);
    expect(p.shown(f, 'calls', 0, 3), Mark.absent);
    expect(p.wrong(f, 0, 3), isFalse);
    tap(p, f, 0, 3);
    expect(p.shown(f, 'calls', 0, 3), isNull);
  });

  test('a colour past the counts can be pencilled: it gets a red dot', () {
    final p = BlindPencil(5);
    final f = BlindLogic.settle([const BlindRow('abxxx', 0, 1)]);
    put(p, f, 0, 0, Mark.correct);
    put(p, f, 0, 1, Mark.correct);
    expect(p.shown(f, 'abxxx', 0, 0), Mark.correct);
    expect(p.shown(f, 'abxxx', 0, 1), Mark.correct);
    expect(p.keyboard(f)['a'], Mark.correct);
    // no green in this guess: each of the two cannot be, on its own
    expect(dots(p, f, 0), [true, true, false, false, false]);
  });

  test('the second copy of a letter is grey when one right letter is all', () {
    // one right letter, not in place: if it is the a, the first a takes the
    // yellow; if not, the a is out. the second a is grey either way
    final f = BlindLogic.settle([const BlindRow('aaxyz', 0, 1)]);
    expect(f.tile(0, 0), isNull);
    expect(f.tile(0, 1), Mark.absent);
    // and it does not grey the key: the letter may be in the word
    expect(BlindPencil(5).keyboard(f)['a'], isNull);
  });

  test('the counts rule letters out: grey, dotted, and fixed', () {
    final f = BlindLogic.settle([const BlindRow('crane', 0, 0)]);
    final p = BlindPencil(5);
    expect(f.tile(0, 0), Mark.absent);
    expect(p.shown(f, 'crane', 0, 0), Mark.absent);
    expect(p.tap(f, 'crane', 0, 0), isNotNull);
    expect(p.shown(f, 'crane', 0, 0), Mark.absent);
    expect(p.wrong(f, 0, 0), isFalse);
    expect(p.keyboard(f)['c'], Mark.absent);
  });

  test('a row with every letter right settles its tiles', () {
    final all = BlindLogic.settle([const BlindRow('abcde', 5, 0)]);
    expect(all.tile(0, 2), Mark.correct);
    final off = BlindLogic.settle([const BlindRow('abcde', 0, 5)]);
    expect(off.tile(0, 4), Mark.present);
    expect(BlindPencil(5).keyboard(off)['e'], Mark.present);
  });

  test('a letter the counts only put in the word is left to the player', () {
    final f = BlindLogic.settle([const BlindRow('abcde', 1, 4)]);
    final p = BlindPencil(5);
    expect([for (var i = 0; i < 5; i++) f.tile(0, i)], everyElement(isNull));
    expect(p.shown(f, 'abcde', 0, 0), isNull);
    // the key says it is in the word
    expect(f.letters['a'], Mark.present);
    expect(p.keyboard(f)['a'], Mark.present);
  });

  test('guesses that share no letter rule out the rest', () {
    final f = BlindLogic.settle([
      const BlindRow('tares', 0, 3),
      const BlindRow('found', 0, 2),
      const BlindRow('lymph', 0, 0),
    ], alphabet: 'tareslymphfoundz'.split(''));
    expect(f.letters['z'], Mark.absent);
    expect(f.letters['l'], Mark.absent);
    expect(BlindPencil(5).keyboard(f)['z'], Mark.absent);
  });

  test('a row coloured against its counts is dotted; one that fits is not', () {
    final f = BlindLogic.settle([const BlindRow('abcde', 1, 1)]);
    final p = BlindPencil(5);
    tap(p, f, 0, 0);
    expect(dots(p, f, 0), everyElement(isFalse));
    // one green, then yellows: the second yellow is one too many, and the
    // dots are on the yellows (any two of them conflict), not on the green
    put(p, f, 0, 1, Mark.present);
    expect(dots(p, f, 0), everyElement(isFalse));
    put(p, f, 0, 2, Mark.present);
    expect(dots(p, f, 0), [false, true, true, false, false]);
    put(p, f, 0, 3, Mark.present);
    put(p, f, 0, 4, Mark.present);
    expect(dots(p, f, 0), [false, true, true, true, true]);
    // grey three of them: one green, one yellow, three grey fits
    for (final i in [2, 3, 4]) {
      tap(p, f, 0, i);
    }
    expect(dots(p, f, 0), everyElement(isFalse));
  });

  test('more greens than the counts say is dotted at once', () {
    final f = BlindLogic.settle([const BlindRow('chits', 1, 2)]);
    final p = BlindPencil(5);
    tap(p, f, 0, 2, 3); // grey, yellow, green
    expect(dots(p, f, 0), everyElement(isFalse));
    put(p, f, 0, 3, Mark.correct);
    expect(dots(p, f, 0), [false, false, true, true, false]);
  });

  test('clearing a row takes its colours, not the counts\' fixed tiles', () {
    final f = BlindLogic.settle([
      const BlindRow('abcde', 1, 1),
      const BlindRow('fghij', 0, 0),
    ]);
    final p = BlindPencil(5);
    tap(p, f, 0, 0);
    tap(p, f, 0, 1);
    p.clearRow('abcde', 0);
    expect(p.shown(f, 'abcde', 0, 0), isNull);
    expect(p.shown(f, 'abcde', 0, 1), isNull);
    // what the counts settled is theirs, not the pencil's
    p.clearRow('fghij', 1);
    expect(p.shown(f, 'fghij', 1, 2), Mark.absent);
  });

  test('two letters green at one place both get a red dot', () {
    final f = BlindLogic.settle([
      const BlindRow('child', 1, 2),
      const BlindRow('chart', 1, 0),
    ]);
    final p = BlindPencil(5);
    tap(p, f, 0, 2, 3); // grey, yellow, green
    expect(p.wrong(f, 0, 2), isFalse);
    tap(p, f, 1, 2, 2); // no yellow in the counts: grey, then green
    expect(p.wrong(f, 0, 2), isTrue);
    expect(p.wrong(f, 1, 2), isTrue);
    // nothing else is dotted
    expect(dots(p, f, 0).where((d) => d).length, 1);
    expect(dots(p, f, 1).where((d) => d).length, 1);
  });

  test('a letter cannot be grey in one guess and yellow in another', () {
    final f = BlindLogic.settle([
      const BlindRow('child', 0, 1),
      const BlindRow('loads', 1, 2),
    ]);
    final p = BlindPencil(5);
    put(p, f, 0, 3, Mark.present); // the l of child: in the word
    expect(p.wrong(f, 0, 3), isFalse);
    put(p, f, 1, 0, Mark.absent); // the l of loads: out of it
    expect(p.wrong(f, 0, 3), isTrue);
    expect(p.wrong(f, 1, 0), isTrue);
    // another letter's grey is no clash
    put(p, f, 1, 4, Mark.absent);
    expect(p.wrong(f, 1, 4), isFalse);
  });

  test(
    'a letter green at a place cannot be grey or yellow there elsewhere',
    () {
      final f = BlindLogic.settle([
        const BlindRow('abcde', 1, 1),
        const BlindRow('afghi', 1, 1),
      ]);
      final p = BlindPencil(5);
      put(p, f, 0, 0, Mark.correct);
      expect(p.wrong(f, 0, 0), isFalse);
      put(p, f, 1, 0, Mark.present);
      expect(p.wrong(f, 0, 0), isTrue);
      expect(p.wrong(f, 1, 0), isTrue);
    },
  );

  test('a tile with no colour takes the one the logic proves for the laws', () {
    // the secret is icing: its c is yellow in ching by the logic alone (the
    // counts of one guess do not say so), so a grey pencilled on the c of
    // chore is a red dot though no tile of c is coloured
    final f = BlindLogic.settle([
      for (final g in 'tares child young ching chore actor'.split(' '))
        rowOf('icing', g),
    ], level: BlindLevel.obvious);
    expect(f.tile(3, 0), isNull);
    final p = BlindPencil(5);
    put(p, f, 4, 0, Mark.absent);
    expect(p.wrong(f, 4, 0), isTrue);
  });

  test('the pencil is saved and restored', () {
    final f = BlindLogic.settle([const BlindRow('abcde', 1, 0)]);
    final p = BlindPencil(5);
    tap(p, f, 0, 0, 2); // grey, then green
    final q = BlindPencil(5)..restore(p.toJson());
    expect(q.shown(f, 'abcde', 0, 0), Mark.correct);
  });

  group('a letter the guess has twice', () {
    // the word is e____ (one e, at the start); tares has e at 3 (yellow: it is
    // in the word, not there) and elden has 1 green and no yellow
    const tares = BlindRow('tares', 0, 2);
    const elden = BlindRow('elden', 1, 0);

    test('the yellow of another row does not carry to its copies', () {
      final f = BlindLogic.settle([tares, const BlindRow('ozeeq', 0, 2)]);
      expect(f.tile(1, 3), isNull);
      final p = BlindPencil(5);
      tap(p, f, 0, 3, 2); // grey, then yellow
      expect(p.shown(f, 'tares', 0, 3), Mark.present);
      expect(BlindPencil.keyOf('ozeeq', 1, 3), 'e#1');
      expect(p.shown(f, 'ozeeq', 1, 3), isNull);
      // and the yellow of a copy stays on its row
      put(p, f, 1, 3, Mark.present);
      p.clearRow('tares', 0);
      expect(p.shown(f, 'tares', 0, 3), isNull);
      expect(p.shown(f, 'ozeeq', 1, 3), Mark.present);
    });

    test('a colour on one tile changes no other tile', () {
      final f = BlindLogic.settle([
        const BlindRow('eagle', 1, 1),
        const BlindRow('ether', 1, 1),
        const BlindRow('eject', 1, 1),
      ]);
      final p = BlindPencil(5);
      tap(p, f, 0, 0, 3); // grey, yellow, green
      expect(p.shown(f, 'eagle', 0, 0), Mark.correct);
      // the same letter at the same place, in the other rows: left alone
      expect(p.shown(f, 'ether', 1, 0), isNull);
      expect(p.shown(f, 'eject', 2, 0), isNull);
      // and a tap on one of them moves only that one
      tap(p, f, 1, 0, 3);
      expect(p.shown(f, 'eagle', 0, 0), Mark.correct);
      expect(p.shown(f, 'ether', 1, 0), Mark.correct);
      tap(p, f, 1, 0);
      expect(p.shown(f, 'eagle', 0, 0), Mark.correct);
      expect(p.shown(f, 'ether', 1, 0), isNull);
    });

    test('colours that cannot be true together are told by red dots', () {
      final f = BlindLogic.settle([
        const BlindRow('eagle', 1, 1),
        const BlindRow('ether', 1, 1),
      ]);
      final p = BlindPencil(5);
      // the e at place 0 is green in one row and grey in the other: the word
      // cannot have both
      p.put('eagle', 0, 0, Mark.correct);
      p.put('ether', 1, 0, Mark.absent);
      expect(p.wrong(f, 0, 0) || p.wrong(f, 1, 0), isTrue);
      // nothing else changed colour
      expect(p.shown(f, 'eagle', 0, 0), Mark.correct);
      expect(p.shown(f, 'ether', 1, 0), Mark.absent);
    });

    test('a save of the colours comes back, and an older one is read', () {
      final f = BlindLogic.settle([const BlindRow('eagle', 1, 1)]);
      final p = BlindPencil(5);
      tap(p, f, 0, 0, 3); // grey, yellow, green
      final q = BlindPencil(5)..restore(p.toJson());
      expect(q.shown(f, 'eagle', 0, 0), Mark.correct);
      expect(q.shown(f, 'eagle', 0, 0), p.shown(f, 'eagle', 0, 0));
      // an older save kept green by letter and place
      final old = BlindPencil(5)
        ..restore({
          'g': {
            'e': [0],
          },
        });
      expect(old.shown(f, 'eagle', 0, 0), Mark.correct);
      // a tap replaces it: green is the last colour before none
      tap(old, f, 0, 0);
      expect(old.shown(f, 'eagle', 0, 0), isNull);
    });

    test('green on one copy and grey on the other fit the counts', () {
      final f = BlindLogic.settle([elden]);
      final p = BlindPencil(5);
      tap(p, f, 0, 0, 2); // grey, then green (no yellow in the counts)
      tap(p, f, 0, 3, 3);
      expect(p.shown(f, 'elden', 0, 0), Mark.correct);
      expect(p.shown(f, 'elden', 0, 3), Mark.absent);
      for (final i in [1, 2, 4]) {
        tap(p, f, 0, i, 3);
      }
      expect(dots(p, f, 0), everyElement(isFalse));
    });

    test('a yellow on the second copy is dotted: the guess has no yellow', () {
      final f = BlindLogic.settle([elden]);
      final p = BlindPencil(5);
      tap(p, f, 0, 0, 2); // grey, then green
      put(p, f, 0, 3, Mark.present);
      expect(p.shown(f, 'elden', 0, 3), Mark.present);
      // the yellow cannot be; the green can
      expect(dots(p, f, 0), [false, false, false, true, false]);
    });

    test('a grey copy does not grey the letter on the keyboard', () {
      final f = BlindLogic.settle([elden]);
      final p = BlindPencil(5);
      tap(p, f, 0, 0, 2); // grey, then green
      tap(p, f, 0, 3, 3);
      expect(p.shown(f, 'elden', 0, 3), Mark.absent);
      expect(p.keyboard(f)['e'], Mark.correct);
      // a lone grey copy (nothing else known of e) leaves the key alone
      final q = BlindPencil(5);
      tap(q, f, 0, 3);
      expect(q.keyboard(f)['e'], isNull);
      // and the other copy is not coloured by it
      expect(q.shown(f, 'elden', 0, 0), isNull);
    });

    test('both copies grey: the letter is grey on the keyboard', () {
      final f = BlindLogic.settle([const BlindRow('savvy', 2, 0)]);
      final p = BlindPencil(5);
      put(p, f, 0, 2, Mark.absent);
      expect(p.keyboard(f)['v'], isNull);
      put(p, f, 0, 3, Mark.absent);
      expect(p.keyboard(f)['v'], Mark.absent);
    });

    test('clearing the row takes its copies', () {
      final f = BlindLogic.settle([elden]);
      final p = BlindPencil(5);
      tap(p, f, 0, 0);
      tap(p, f, 0, 3, 3);
      p.clearRow('elden', 0);
      expect(p.shown(f, 'elden', 0, 0), isNull);
      expect(p.shown(f, 'elden', 0, 3), isNull);
      expect(p.grey, isEmpty);
    });

    test('the counts fix the copies: the one in place, the one too many', () {
      final f = BlindLogic.settle([
        const BlindRow('child', 0, 0),
        tares,
        const BlindRow('blink', 0, 0),
        elden,
      ]);
      // l, d, n are out, so the green of elden is an e; tares has no green,
      // so the e is not at its place there: the first e is the green one
      expect(f.tile(3, 0), Mark.correct);
      expect(f.tile(3, 3), Mark.absent);
      expect(f.tile(1, 3), Mark.present);
      final p = BlindPencil(5);
      expect(p.tap(f, 'elden', 3, 3), isNotNull);
      expect(p.keyboard(f)['e'], Mark.correct);
    });

    test('a game saved before the copies had each their grey still opens', () {
      // as saved by the version before: the green of a copy under its row,
      // and one grey for all the copies of the row
      final old = {
        'g': {
          'e#0': [0],
          'a': [1],
        },
        'y': {
          'e#2': [3],
          's': [4],
        },
        'x': ['e#0', 'q'],
      };
      final f = BlindLogic.settle([
        const BlindRow('geese', 1, 1),
        const BlindRow('eagle', 1, 1),
        const BlindRow('speed', 0, 2),
      ]);
      final p = BlindPencil(5)..restore(old);
      // the green e at place 0 is the letter at its place, in every row
      expect(p.own('eagle', 1, 0), Mark.correct);
      // the other copies of geese (row 0) are grey, as they were shown
      expect(p.own('geese', 0, 1), Mark.absent);
      expect(p.own('geese', 0, 2), Mark.absent);
      expect(p.own('geese', 0, 4), Mark.absent);
      expect(p.own('speed', 2, 3), Mark.present);
      expect(p.own('speed', 2, 2), isNull);
      expect(p.own('eagle', 1, 1), Mark.correct);
      // a tap on one copy moves that copy alone: grey, on to yellow
      tap(p, f, 0, 1);
      expect(p.own('geese', 0, 1), Mark.present);
      expect(p.own('geese', 0, 2), Mark.absent);
      expect(p.own('geese', 0, 4), Mark.absent);
      // and it is saved and read back the same
      final q = BlindPencil(5)..restore(p.toJson());
      expect(q.own('geese', 0, 1), Mark.present);
      expect(q.own('geese', 0, 2), Mark.absent);
      expect(q.own('eagle', 1, 0), Mark.correct);
    });
  });

  group('real games', () {
    test('empty: m and p are yellow and fixed, the keys follow', () {
      final rows = [
        for (final g
            in 'tares child young blimp ramen minds glide blink elden'.split(
              ' ',
            ))
          rowOf('empty', g),
      ];
      final f = BlindLogic.settle(
        rows,
        alphabet: 'abcdefghijklmnopqrstuvwxyz'.split(''),
      );
      expect(f.exact, isTrue);
      final p = BlindPencil(5);
      expect(p.shown(f, 'blimp', 3, 3), Mark.present);
      expect(p.shown(f, 'blimp', 3, 4), Mark.present);
      expect(p.tap(f, 'blimp', 3, 3), isNotNull);
      expect(p.shown(f, 'elden', 8, 0), Mark.correct);
      expect(p.shown(f, 'elden', 8, 3), Mark.absent);
      final keys = p.keyboard(f);
      expect(keys['m'], Mark.present);
      expect(keys['p'], Mark.present);
      expect(keys['e'], Mark.correct);
      for (final ch in 'childbnk'.split('')) {
        expect(keys[ch], Mark.absent, reason: ch);
      }
      // the yellow of the e of tares is the counts' own: no clash with elden
      expect(p.shown(f, 'tares', 0, 3), Mark.present);
      for (var r = 0; r < rows.length; r++) {
        expect(dots(p, f, r), everyElement(isFalse));
      }
    });

    test('icing: the c of actor is green and fixed, its o grey', () {
      final rows = [
        for (final g in 'tares child young ching chore actor'.split(' '))
          rowOf('icing', g),
      ];
      final f = BlindLogic.settle(
        rows,
        alphabet: 'abcdefghijklmnopqrstuvwxyz'.split(''),
      );
      final p = BlindPencil(5);
      expect(p.shown(f, 'actor', 5, 1), Mark.correct);
      // a yellow cannot be pencilled on the o: it is out, and fixed
      expect(p.shown(f, 'actor', 5, 3), Mark.absent);
      expect(p.tap(f, 'actor', 5, 3), isNotNull);
      expect(p.shown(f, 'actor', 5, 3), Mark.absent);
      // the i of child and of ching are green: the a of another guess at
      // that place cannot be
      expect(p.shown(f, 'child', 1, 2), Mark.correct);
      expect(p.shown(f, 'ching', 3, 2), Mark.correct);
    });
  });

  test('a plain tile shows the colour its letter has on another tile', () {
    final p = BlindPencil(5);
    final f = BlindLogic.settle([
      const BlindRow('abcde', 1, 1),
      const BlindRow('afghe', 1, 0),
    ], level: BlindLevel.obvious);
    put(p, f, 1, 4, Mark.correct); // the e of the second row is green
    put(p, f, 0, 1, Mark.absent); // the b of the first is grey
    // the plain e of the first row: green elsewhere
    expect(p.seen(f, 'abcde', 0, 4), Mark.correct);
    // a coloured tile has no seen dot
    expect(p.seen(f, 'abcde', 0, 1), isNull);
    // a letter coloured nowhere has none
    expect(p.seen(f, 'abcde', 0, 3), isNull);
    // grey elsewhere: grey
    final g = BlindLogic.settle([
      const BlindRow('abcde', 1, 1),
      const BlindRow('zbzzy', 0, 1),
    ], level: BlindLevel.obvious);
    final q = BlindPencil(5);
    put(q, g, 1, 1, Mark.absent);
    expect(q.seen(g, 'abcde', 0, 1), Mark.absent);
  });
}
