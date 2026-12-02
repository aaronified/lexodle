import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_pencil.dart';
import 'package:lexodle/logic.dart';

void main() {
  const none = <String, Mark>{};

  test('a tap cycles green, yellow, grey, none, with no rule in the way', () {
    final p = BlindPencil(5);
    final rows = [const BlindRow('abcde', 1, 0)];
    expect(p.tap('a', 0, rows, none), isNull);
    expect(p.shown('a', 0, none), Mark.correct);
    p.tap('a', 0, rows, none);
    expect(p.shown('a', 0, none), Mark.present);
    p.tap('a', 0, rows, none);
    expect(p.shown('a', 0, none), Mark.absent);
    p.tap('a', 0, rows, none);
    expect(p.shown('a', 0, none), isNull);
  });

  test('a letter can be green in several places, even past the counts', () {
    final p = BlindPencil(5);
    final rows = [const BlindRow('aaxxx', 0, 1)];
    p.tap('a', 0, rows, none);
    p.tap('a', 1, rows, none);
    expect(p.shown('a', 0, none), Mark.correct);
    expect(p.shown('a', 1, none), Mark.correct);
    expect(p.keyboard(none)['a'], Mark.correct);
  });

  test('the counts rule letters out: grey, dotted, and fixed', () {
    final rows = [const BlindRow('crane', 0, 0)];
    final d = BlindPencil.deduce(rows, 'abcdefg'.split(''));
    final p = BlindPencil(5);
    final f = p.forcedTiles(rows, d);
    expect(f['c@0'], Mark.absent);
    expect(p.shown('c', 0, d, f), Mark.absent);
    expect(p.tap('c', 0, rows, d, f), isNotNull);
    expect(p.shown('c', 0, d, f), Mark.absent);
  });

  test('a row with every letter right settles its tiles', () {
    final all = [const BlindRow('abcde', 5, 0)];
    final d = BlindPencil.deduce(all, 'abcdefg'.split(''));
    expect(BlindPencil(5).forcedTiles(all, d)['c@2'], Mark.correct);
    final off = [const BlindRow('abcde', 0, 5)];
    final d2 = BlindPencil.deduce(off, 'abcdefg'.split(''));
    expect(BlindPencil(5).forcedTiles(off, d2)['e@4'], Mark.present);
  });

  test('a letter the counts only put in the word is left to the player', () {
    final one = [const BlindRow('abcde', 1, 4)];
    final d = BlindPencil.deduce(one, 'abcdefg'.split(''));
    expect(BlindPencil(5).forcedTiles(one, d), isEmpty);
    expect(BlindPencil(5).shown('a', 0, d), isNull);
  });

  test('guesses that share no letter rule out the rest', () {
    final letters = 'tareslymphfoundz'.split('');
    final d = BlindPencil.deduce([
      const BlindRow('tares', 0, 3),
      const BlindRow('found', 0, 2),
      const BlindRow('lymph', 0, 0),
    ], letters);
    expect(d['z'], Mark.absent);
    expect(d['l'], Mark.absent);
  });

  test('a row fully coloured against its counts is wrong; else not', () {
    final r = const BlindRow('abcde', 1, 1);
    final p = BlindPencil(5);
    // not fully coloured: no verdict
    p.tap('a', 0, [r], none);
    expect(p.mismatch(r, none), isFalse);
    // colour the rest: one green, four yellow, against 1 and 1
    for (var i = 1; i < 5; i++) {
      p.tap('abcde'[i], i, [r], none);
      p.tap('abcde'[i], i, [r], none);
    }
    expect(p.mismatch(r, none), isTrue);
    // grey three of them: one green, one yellow, three grey matches
    for (final i in [2, 3, 4]) {
      p.tap('abcde'[i], i, [r], none);
    }
    expect(p.mismatch(r, none), isFalse);
  });

  test('more greens than the counts say is wrong at once', () {
    final r = const BlindRow('chits', 1, 2);
    final p = BlindPencil(5);
    p.tap('i', 2, [r], none);
    expect(p.mismatch(r, none), isFalse);
    p.tap('t', 3, [r], none);
    expect(p.mismatch(r, none), isTrue);
  });

  test('clearing a row takes its colours, not the counts\' fixed tiles', () {
    final p = BlindPencil(5);
    p.tap('a', 0, const [], none);
    p.tap('b', 1, const [], none);
    p.clearRow('abcde');
    expect(p.shown('a', 0, none), isNull);
    expect(p.shown('b', 1, none), isNull);
    // a letter the counts ruled out is the counts', not the pencil's
    expect(p.shown('c', 2, {'c': Mark.absent}), Mark.absent);
  });

  test('two letters green at one place both get a red dot', () {
    const a = BlindRow('child', 1, 2);
    const b = BlindRow('chart', 1, 0);
    final p = BlindPencil(5);
    p.tap('i', 2, [a, b], none);
    expect(p.wrong(a, 2, none), isFalse);
    p.tap('a', 2, [a, b], none);
    expect(p.wrong(a, 2, none), isTrue);
    expect(p.wrong(b, 2, none), isTrue);
    // a fixed tile never gets one
    expect(p.wrong(b, 2, none, {'a@2': Mark.correct}), isFalse);
  });

  test('the pencil is saved and restored', () {
    final p = BlindPencil(5)..tap('a', 0, const [], none);
    final q = BlindPencil(5)..restore(p.toJson());
    expect(q.shown('a', 0, none), Mark.correct);
  });

  group('a letter the guess has twice', () {
    // the word is e____ (one e, at the start); tares has e at 3 (yellow: it is
    // in the word, not there) and elden has 1 green and no yellow
    const tares = BlindRow('tares', 0, 2);
    const elden = BlindRow('elden', 1, 0);

    test('the copies of a row are kept apart from every other row', () {
      final p = BlindPencil(5);
      // yellow on the e of tares (a letter that is once in its guess): green,
      // then yellow
      for (var t = 0; t < 2; t++) {
        p.tap(
          'e',
          3,
          [tares, elden],
          none,
          const {},
          BlindPencil.keyOf('tares', 0, 3),
        );
      }
      expect(p.shown('e', 3, none, const {}, 'e'), Mark.present);
      // the e at the same place of elden is not coloured by it
      final k = BlindPencil.keyOf('elden', 1, 3);
      expect(k, 'e#1');
      expect(p.shown('e', 3, none, const {}, k), isNull);
    });

    test('green on one copy and grey on the other fit the counts', () {
      final p = BlindPencil(5);
      for (final (i, n) in [(0, 1), (3, 3)]) {
        // green, then (for the second copy) yellow, grey
        for (var t = 0; t < n; t++) {
          p.tap(
            'e',
            i,
            [elden],
            none,
            const {},
            BlindPencil.keyOf('elden', 0, i),
          );
        }
      }
      final k = BlindPencil.keyOf('elden', 0, 0);
      expect(p.shown('e', 0, none, const {}, k), Mark.correct);
      expect(p.shown('e', 3, none, const {}, k), Mark.absent);
      // two greens and a grey are one green: with l, d, n out the row is whole
      final d = {'l': Mark.absent, 'd': Mark.absent, 'n': Mark.absent};
      expect(p.mismatch(elden, d, const {}, 0), isFalse);
      expect(p.wrong(elden, 0, d, const {}, 0), isFalse);
    });

    test('a yellow on the second copy is wrong against the counts', () {
      final p = BlindPencil(5);
      final k = BlindPencil.keyOf('elden', 0, 0);
      p.tap('e', 0, [elden], none, const {}, k); // green
      p.tap('e', 3, [elden], none, const {}, k); // green
      p.tap('e', 3, [elden], none, const {}, k); // yellow
      final d = {'l': Mark.absent, 'd': Mark.absent, 'n': Mark.absent};
      expect(p.mismatch(elden, d, const {}, 0), isTrue);
      expect(p.wrong(elden, 3, d, const {}, 0), isTrue);
    });

    test('a grey copy does not grey the letter on the keyboard', () {
      final p = BlindPencil(5);
      final k = BlindPencil.keyOf('elden', 0, 0);
      p.tap('e', 0, [elden], none, const {}, k); // green
      for (var t = 0; t < 3; t++) {
        p.tap('e', 3, [elden], none, const {}, k); // green, yellow, grey
      }
      expect(p.shown('e', 3, none, const {}, k), Mark.absent);
      expect(p.keyboard(none)['e'], Mark.correct);
      // a lone grey copy (nothing else known of e) leaves the key alone
      final q = BlindPencil(5);
      for (var t = 0; t < 3; t++) {
        q.tap(
          'e',
          3,
          [elden],
          none,
          const {},
          BlindPencil.keyOf('elden', 0, 3),
        );
      }
      expect(q.keyboard(none)['e'], isNull);
    });

    test('clearing the row takes its copies', () {
      final p = BlindPencil(5);
      final k = BlindPencil.keyOf('elden', 0, 0);
      p.tap('e', 0, [elden], none, const {}, k);
      p.clearRow('elden', 0);
      expect(p.shown('e', 0, none, const {}, k), isNull);
    });
  });
}
