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
}
