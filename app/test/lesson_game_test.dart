import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/first_run/first_game_engine.dart';
import 'package:lexodle/first_run/lesson_game.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/modes.dart';

void main() {
  // the five-letter words of the en list, in file order (most common first)
  final words = <String>[];
  for (final line in File('assets/words/en.txt').readAsLinesSync()) {
    final tab = line.indexOf('\t');
    if (tab < 0) continue;
    final w = line.substring(0, tab);
    if (RegExp(r'^[a-z]{5}$').hasMatch(w)) words.add(w);
  }
  late FirstGameEngine e;
  setUp(() => e = FirstGameEngine(words, random: Random(1)));

  test('Shape.none is 0 · 0', () {
    expect(Shape.none('xxxxx'), isTrue);
    expect(Shape.none('xxyxx'), isFalse);
    expect(Shape.none('gxxxx'), isFalse);
  });

  test('lockdown: a refused word costs a heart only once', () {
    final l = LessonGame(GameMode.lockdown, e);
    expect(l.invalid('qqqqq'), isTrue);
    expect(l.invalid('qqqqq'), isFalse);
    expect(l.hearts, l.heartsTotal - 1);
    expect(l.invalid('zzzzz'), isTrue);
    expect(l.hearts, l.heartsTotal - 2);
  });

  test('blind: row 1 is 0 · 0 for any first guess', () {
    for (final g in e.pool.take(300)) {
      final l = LessonGame(GameMode.blind, e)..guess(g);
      final row = l.boards[0].single;
      expect(row.marks, everyElement(Mark.absent), reason: g);
      expect(l.done, isFalse);
    }
  });

  test('blind: the word is fixed at guess 2, classic for it, and row 1 '
      'stays 0 · 0', () {
    final l = LessonGame(GameMode.blind, e)..guess('crane');
    final first = l.targets.single;
    expect(
      first.split('').toSet().intersection('crane'.split('').toSet()),
      isEmpty,
    );
    l.guess('house');
    final t = l.targets.single;
    expect(t, 'looks'); // the mockup's word
    expect(Shape.classic(patternOf('house', t)), isTrue);
    expect(patternOf('crane', t), 'xxxxx');
    // and it stays
    l.guess('ghost');
    expect(l.targets.single, t);
    l.guess(t);
    expect(l.done, isTrue);
  });

  test('blind: with no word sharing no letter, the classic pick as before', () {
    final small = FirstGameEngine(['crane', 'trace', 'react', 'caner']);
    final l = LessonGame(GameMode.blind, small)..guess('crane');
    expect(l.targets.single, isNot('crane'));
    expect(l.boards[0].single.marks, isNot(everyElement(Mark.absent)));
  });
}
