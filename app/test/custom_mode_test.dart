import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/custom_game.dart';
import 'package:lexodle/custom_mode.dart';
import 'package:lexodle/custom_words.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/packs.dart';
import 'package:lexodle/rescue.dart';
import 'package:lexodle/words.dart';

/// The rules of a custom mode, with no screen: which go together, what is sent
/// with a duel, and every pair that goes together played through.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Language en;
  late CustomWords words;

  setUpAll(() async {
    en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    words = await CustomWords.load(en, const CustomMode());
  });

  final pairs = [
    for (final a in CustomRule.values)
      for (final b in CustomRule.values)
        if (a.index < b.index) (a, b),
  ];

  CustomGame gameOf(CustomPuzzle p) => CustomGame(
    p,
    pool: words.answers(p.mode.length, Draw.equal).words,
    plain: true,
  );

  test('which rules clash is settled for every pair', () {
    expect(pairs.length, 55);
    expect(pairs.where((p) => clashOf(p.$1, p.$2) != null).length, 17);
    for (final (a, b) in pairs) {
      expect(clashOf(a, b), clashOf(b, a));
    }
    expect(
      clashOf(CustomRule.blind, CustomRule.lockdown),
      CustomClash.lockHidden,
    );
    // a rescue goes with everything
    expect(
      CustomRule.values.where((r) => clashOf(r, CustomRule.rescue) != null),
      isEmpty,
    );
  });

  test('a board or a clock takes the place of another, a clash stays out', () {
    var m = const CustomMode().turn(CustomRule.duo, true);
    m = m.turn(CustomRule.quartet, true);
    expect(m.rules, {CustomRule.quartet});
    m = m.turn(CustomRule.limit, true).turn(CustomRule.rescue, true);
    expect(m.boards, 4);
    expect(m.unlimited, isTrue);
    expect(m.clash(CustomRule.lockdown), CustomClash.lockPlaces);
    expect(m.turn(CustomRule.lockdown, true), same(m));
    expect(m.clash(CustomRule.trial), CustomClash.oneWord);
    expect(m.turn(CustomRule.limit, false).rules, {
      CustomRule.quartet,
      CustomRule.rescue,
    });
  });

  test('a mode is read back as it was kept, and nonsense is not', () {
    const m = CustomMode(
      length: 7,
      level: 3,
      hearts: 3,
      seconds: 120,
      guesses: ['normal', 'geography'],
      targets: ['romance'],
      draw: Draw.frequency,
      rules: {CustomRule.lockdown, CustomRule.limit},
    );
    expect(CustomMode.fromCode(m.code)!.code, m.code);
    for (final bad in [
      'n=9&g=normal&a=normal',
      'n=5&g=normal&a=normal&r=nosuch',
      'n=5&g=normal&a=normal&r=blind.lockdown',
      'n=5&g=normal&a=normal&t=0',
      'n=5&g=No%20rmal&a=normal',
      'n=5&g=normal&a=normal&d=other',
      'n=5',
      '',
      '%',
    ]) {
      expect(CustomMode.fromCode(bad), isNull, reason: bad);
    }
    expect(CustomMode.fromCode(null), isNull);
    for (final s in CustomMode.starters) {
      expect(CustomMode.fromCode(s.code)!.code, s.code);
    }
    expect(CustomMode.starters.length, customSlots);
  });

  test('a duel fixes the mode, its tries and its words', () {
    const m = CustomMode(rules: {CustomRule.duo, CustomRule.liar});
    final p = CustomPuzzle.draw(m, words, Random(1))!;
    expect(p.answers.length, 2);
    final read = CustomPuzzle.parse(p.text)!;
    expect(read.answers, p.answers);
    expect(read.seed, p.seed);
    expect(read.mode.fixedTries, m.tries);
    expect(p.text, isNot(contains(p.answers.first)));
    // one word short, or a word of another length
    expect(
      CustomPuzzle.parse(CustomPuzzle(m, [p.answers.first], 1).text),
      isNull,
    );
    expect(CustomPuzzle.parse('n=5&r=duo.quartet'), isNull);
    expect(CustomPuzzle.parse(null), isNull);
  });

  test('a length with fewer than fifty answers is not drawn', () async {
    final few = await CustomWords.load(
      en,
      const CustomMode(targets: ['minerals']),
    );
    final short = en.lengths.where((n) => !enoughTargets(few.count(n)));
    expect(short, isNotEmpty);
    for (final n in short) {
      expect(
        CustomPuzzle.draw(
          CustomMode(length: n, targets: const ['minerals']),
          few,
          Random(1),
        ),
        isNull,
      );
    }
  });

  test('an answer of any pack can be guessed', () async {
    final w = await CustomWords.load(
      en,
      const CustomMode(guesses: ['romance'], targets: ['geography']),
    );
    for (final n in en.lengths) {
      final all = w.answers(n, Draw.frequency);
      expect(all.words.length, all.weights.length);
      expect(all.words.every(w.bank.valid.contains), isTrue);
    }
  });

  group('every pair that goes together plays', () {
    for (final (a, b) in pairs) {
      if (clashOf(a, b) != null) continue;
      test('${a.name} with ${b.name}', () {
        final m = CustomMode(rules: {a, b});
        expect(m.rules.length, 2);
        final p = CustomPuzzle.draw(m, words, Random(5))!;
        // (what a duel holds has to fit the server)
        expect(p.text.length, lessThanOrEqualTo(1000));
        final sent = CustomPuzzle.parse(p.text)!;
        expect(sent.answers, p.answers);
        expect(sent.given, p.given);

        final one = gameOf(p), other = gameOf(sent);
        if (m.has(CustomRule.rescue)) {
          for (final board in one.boards) {
            expect(board.given, rescueWords);
          }
        }
        // a few guesses that solve nothing, then the words
        final tried = ['crane', 'moist', 'bulky'];
        final all = words.answers(5, Draw.equal).words;
        for (final g in tried) {
          if (one.spent.contains(g)) continue;
          one.guess(g);
          other.guess(g);
          if (one.wordOver) {
            one.advance();
            other.advance();
          }
        }
        // the same rows for everyone
        for (final (i, x) in one.boards.indexed) {
          expect(
            [
              for (final r in x.rows) [r.guess, ...r.shown],
            ].toString(),
            [
              for (final r in other.boards[i].rows) [r.guess, ...r.shown],
            ].toString(),
          );
        }
        if (m.run) {
          final before = one.solvedCount;
          final gained = one.gained;
          final word = one.boards.last.word;
          one.guess(word);
          if (m.has(CustomRule.dodge)) return;
          expect(one.solvedCount, before + 1);
          expect(one.gained, greaterThan(gained));
          expect(one.wordOver, isTrue);
          one.advance();
          if (m.has(CustomRule.blitz)) {
            expect(CustomPuzzle.linked(word, one.boards.last.word), isTrue);
          }
          one.stop();
          expect(one.score, CustomGame.runTop - before - 1);
          return;
        }
        // whatever dodges is found by going on with the words left
        for (var n = 0; n < 40 && !one.over; n++) {
          final i = [
            for (var i = 0; i < one.boards.length; i++)
              if (one.isLive(i)) i,
          ].first;
          final word = one.boards[i].word;
          if (one.spent.contains(word)) break;
          one.guess(word);
        }
        if (!m.has(CustomRule.dodge)) expect(one.won, isTrue);
        if (one.won) expect(one.score, one.guesses.length);
        expect(all, isNotEmpty);
        // it opens again as it was
        final again = gameOf(sent)..replay(one.guesses);
        expect(again.won, one.won);
        expect(again.score, one.score);
      });
    }
  });

  test('a rescue: three words on every board, few letters, no last try', () {
    for (var s = 0; s < 6; s++) {
      const m = CustomMode(rules: {CustomRule.quartet, CustomRule.rescue});
      final p = CustomPuzzle.draw(m, words, Random(s))!;
      expect(p.given.toSet().length, 3);
      expect(p.answers.toSet().intersection(p.given.toSet()), isEmpty);
      expect(rescueFits(p.answers, p.given, plain: true), isTrue);
      final g = gameOf(p);
      expect(g.guesses, isEmpty);
      expect(g.spent, p.given);
      var n = 0;
      for (final w in words.answers(5, Draw.sigmoid).words) {
        if (p.answers.contains(w) || p.given.contains(w)) continue;
        g.guess(w);
        if (++n == 45) break;
      }
      expect(g.over, isFalse);
      p.answers.forEach(g.guess);
      expect(g.won, isTrue);
      expect(g.score, 49);
    }
  });

  test('a rescue of a word that dodges keeps to its letters', () {
    const m = CustomMode(rules: {CustomRule.dodge, CustomRule.rescue});
    final p = CustomPuzzle.draw(m, words, Random(3))!;
    final g = gameOf(p);
    expect(rescueFits([g.boards.single.word], p.given, plain: true), isTrue);
    expect(g.boards.single.rows.length, 3);
  });

  test('a blitz goes on from the word before, which takes a try', () {
    const m = CustomMode(rules: {CustomRule.blitz});
    final p = CustomPuzzle.draw(m, words, Random(2))!;
    for (var i = 1; i < p.answers.length; i++) {
      expect(CustomPuzzle.linked(p.answers[i - 1], p.answers[i]), isTrue);
    }
    expect(p.answers.toSet().length, CustomPuzzle.chain);
    final g = gameOf(p)
      ..guess(p.answers.first)
      ..advance();
    expect(g.boards.last.rows.single.guess, p.answers.first);
    expect(g.boards.last.given, 1);
    var step = const CustomStep();
    final wrong = words
        .answers(5, Draw.sigmoid)
        .words
        .where((w) => !p.answers.contains(w))
        .iterator;
    for (var i = 0; i < m.tries - 1; i++) {
      expect(g.wordOver, isFalse);
      wrong.moveNext();
      step = g.guess(wrong.current);
    }
    expect(step.missed, isTrue);
    expect(g.wordOver, isTrue);
  });

  test('a time trial does not chain its words', () {
    const m = CustomMode(rules: {CustomRule.trial});
    final p = CustomPuzzle.draw(m, words, Random(2))!;
    expect([
      for (var i = 1; i < p.answers.length; i++)
        CustomPuzzle.linked(p.answers[i - 1], p.answers[i]),
    ], contains(false));
    final g = gameOf(p)
      ..guess(p.answers.first)
      ..advance();
    expect(g.boards.last.rows, isEmpty);
  });

  test('lockdown keeps what is green, the given rows too, and has hearts', () {
    const m = CustomMode(
      hearts: 2,
      rules: {CustomRule.lockdown, CustomRule.rescue},
    );
    final g = gameOf(
      const CustomPuzzle(m, ['crane'], 1, given: ['cloud', 'fight', 'jumpy']),
    );
    expect(g.fixed, [(0, 'c')]);
    expect(g.refuse('zzzzz'), isTrue);
    expect(g.refuse('zzzzz'), isFalse);
    expect(g.hearts, 1);
    expect(g.refuse('yyyyy'), isTrue);
    expect(g.over, isTrue);
    expect(g.won, isFalse);
    expect(g.score, isNull);
  });

  test('a relay race opens the next word with every guess so far', () {
    const m = CustomMode(rules: {CustomRule.relay, CustomRule.rescue});
    final p = CustomPuzzle.draw(m, words, Random(4))!;
    final g = gameOf(p);
    expect(g.active, 0);
    final step = g.guess(p.answers.first);
    expect(step.opened, isTrue);
    expect(g.active, 1);
    expect(g.boards[1].rows.length, 4);
    expect(g.boards[2].rows.length, 3);
  });

  test('a row of a blind game tells its counts alone', () {
    const m = CustomMode(rules: {CustomRule.blind});
    final g = gameOf(const CustomPuzzle(m, ['crane'], 1));
    final a = g.rowOf('crane', 'caner'), b = g.rowOf('crane', 'acern');
    expect(a.count(Mark.correct), 1);
    expect(g.alike(a, b), a.count(Mark.correct) == b.count(Mark.correct));
  });

  test('a blitz keeps the rules of the chain, a time trial its own', () {
    const m = CustomMode(level: 3, rules: {CustomRule.blitz});
    // no choice of tries: the word before and five guesses after it
    expect(m.tries, blitzMisses);
    expect(m.tries - 1, blitzChainTries);
    final p = CustomPuzzle.draw(m, words, Random(5))!;
    for (var i = 1; i < p.answers.length; i++) {
      expect(CustomPuzzle.linked(p.answers[i - 1], p.answers[i]), isTrue);
    }
    final g = gameOf(p);
    expect(g.guess(p.answers.first).gain, blitzSolveGain(0));
    const t = CustomMode(rules: {CustomRule.trial});
    final q = CustomPuzzle.draw(t, words, Random(5))!;
    expect(
      gameOf(q).guess(q.answers.first).gain,
      blitzSolveGain(0, chained: false),
    );
  });

  test('a rescue is named as the mode of the app is', () {
    expect(CustomRule.rescue.label, GameMode.rescue.label);
    expect(CustomRule.rescue.sub, GameMode.rescue.sub);
  });
}
