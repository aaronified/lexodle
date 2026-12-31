import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';

List<(String, List<Mark>)> rows(String answer, List<String> guesses) => [
  for (final w in guesses) (w, evaluate(answer, w)),
];

bool learns(String answer, List<String> before, String guess) =>
    blitzLearns(rows(answer, before), guess, evaluate(answer, guess));

void main() {
  test('what a guess adds goes down with each word solved', () {
    expect(
      [for (var i = 0; i < 8; i++) blitzClueGain(i)],
      [
        6, 5, 4, 3, 2, 1, 1, 1, //
      ],
    );
    expect(
      [for (var i = 0; i < 9; i++) blitzSolveGain(i)],
      [
        18, 16, 14, 12, 10, 8, 6, 4, 4, //
      ],
    );
    // a run of before the words were a chain
    expect(
      [for (var i = 0; i < 12; i++) blitzSolveGain(i, chained: false)],
      [25, 23, 21, 19, 17, 15, 13, 11, 9, 7, 5, 5],
    );
  });

  test('a guess counts only when it tells something new', () {
    // a first guess always does, with every letter grey too
    expect(learns('crane', [], 'moist'), isTrue);
    // the same letters, all out already, in other places
    expect(learns('crane', ['moist'], 'omits'), isFalse);
    // a yellow letter tried in another wrong place
    expect(learns('crane', ['moira'], 'rosti'), isTrue);
    // a yellow found in its place
    expect(learns('crane', ['react'], 'crimp'), isTrue);
    // a second copy
    expect(learns('geese', ['moved'], 'elegy'), isTrue);
    // green again, and the rest known to be out
    expect(learns('crane', ['crimp'], 'crimp'), isFalse);
  });

  test('the next word shares a letter, is new, and falls back in order', () {
    const words = ['crane', 'moist', 'bluff', 'clamp', 'pygmy'];
    var k = 0;
    final draws = [0, 1, 2, 3];
    // crane is used, moist and bluff share nothing with it
    expect(
      nextInChain(words, 'crane', {'crane'}, (_) => draws[k++ % 4]),
      'clamp',
    );
    // nothing drawn fits: the list is searched from there on
    expect(nextInChain(words, 'crane', {'crane'}, (_) => 1), 'clamp');
    // nothing links at all: any new word goes on
    expect(
      nextInChain(['crane', 'moist'], 'crane', {'crane'}, (_) => 0),
      'moist',
    );
  });

  BlitzRun run() {
    const chain = ['crane', 'clamp', 'moist'];
    return BlitzRun((before) => chain[before.length % 3], chained: false);
  }

  test('a run of before adds time, and goes on after six misses', () {
    final r = run();
    expect(r.play('moist').gain, 6);
    expect(r.play('omits').gain, 0);
    final solved = r.play('crane');
    expect((solved.gain, solved.solved, solved.over), (25, true, true));
    expect(r.wordOver, isTrue);
    r.advance();
    expect(r.previous, 'crane');
    expect(r.solved, 1);
    // the second word has the smaller gains
    expect(r.play('crane').gain, 5);
    for (final w in ['crimp', 'cloud', 'plumb', 'scalp']) {
      expect(r.play(w).over, isFalse);
    }
    final missed = r.play('champ');
    // (a sixth guess tells something, and is still worth nothing)
    expect((missed.gain, missed.missed), (0, true));
    r.advance();
    expect((r.solved, r.missed, r.word), (1, 1, 'moist'));
    expect(r.all.map((w) => (w.word, w.guesses, w.solved)), [
      ('crane', 3, true),
      ('clamp', 6, false),
      ('moist', 0, false),
    ]);
  });

  test('the last word opens the board, and is no guess of the player', () {
    const chain = ['crane', 'eight', 'toast'];
    final r = BlitzRun((before) => chain[before.length % 3]);
    // the first word has nothing before it: six guesses
    expect((r.given, r.made, r.rows.length), (0, 0, 0));
    for (final w in ['moist', 'crimp', 'cloud', 'plumb', 'scalp']) {
      expect(r.play(w).over, isFalse, reason: w);
    }
    expect(r.play('crane').gain, 18);
    r.advance();
    // crane against eight: the e is in the word, and nothing else
    expect((r.given, r.made, r.wordOver), (1, 0, false));
    expect(r.rows.single.$1, 'crane');
    expect(r.rows.single.$2, evaluate('eight', 'crane'));
    expect((r.guesses.length, r.gained), (6, r.gained));
    // what it showed is not new: letters out, and an e not at the end
    expect(r.play('nacre').gain, 0);
    // five guesses, not six
    for (final w in ['crimp', 'cloud', 'plumb']) {
      expect(r.play(w).over, isFalse, reason: w);
    }
    final missed = r.play('scalp');
    expect((missed.missed, missed.gain), (true, 0));
    r.advance();
    expect(r.rows.single.$1, 'eight');
    expect(r.play('toast').solved, isTrue);
    expect(r.all.map((w) => (w.word, w.guesses, w.solved)), [
      ('crane', 6, true),
      ('eight', 5, false),
      ('toast', 1, true),
    ]);
    // the history counts the same words
    expect(r.tries, blitzChainTries);
    final t = blitzTally(r.words, r.guesses, const [], r.tries);
    expect((t.solved, t.missed, t.quick), (2, 1, 1));
    expect(blitzSolvedWords(r.words, r.guesses, r.tries), ['crane', 'toast']);
  });

  group('the chain', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    setUp(() => dailyClock = () => DateTime.utc(2027, 1, 5, 6));
    tearDown(() => dailyClock = TrustedClock.now);

    test(
      'goes on in every language and length, and no word wears out',
      () async {
        for (final l in await WordBank.languages()) {
          final bank = await WordBank.load(l);
          for (final n in l.lengths) {
            final chain = BlitzChain(
              bank.answers(n),
              bank.drawWeights(n, Draw.sigmoid),
              plain: l.code == 'en',
            );
            final random = Random(1);
            int draw(int under) => (random.nextDouble() * under).floor();
            final seen = <String, int>{};
            for (var run = 0; run < 100; run++) {
              // (as long as a good run gets, and one far longer)
              final out = <String>[];
              for (var i = 0; i < (run == 0 ? 200 : 15); i++) {
                final w = chain.next(out, draw);
                if (out.isNotEmpty) {
                  expect(w[0], out.last[n - 1], reason: '${l.code} $w');
                  expect(w, isNot(out.last));
                }
                if (i < 15) expect(out, isNot(contains(w)), reason: l.code);
                expect(bank.canAnswer(w), isTrue);
                out.add(w);
                if (i < 15) seen[w] = (seen[w] ?? 0) + 1;
              }
            }
            // (1,500 words drawn)
            expect(
              seen.values.reduce(max),
              lessThan(45),
              reason: '${l.code}$n',
            );
          }
        }
      },
    );

    test('of the daily starts on its day, the days before unchanged', () async {
      final langs = await WordBank.languages();
      for (final l in langs) {
        final bank = await WordBank.load(l);
        for (var i = 0; i < 10; i++) {
          final day = dailyShift(dailyBlitzChainFrom, i);
          final run = DailyBlitz.of(bank, day)!;
          final words = run.words(25);
          expect(run.chained, isTrue);
          expect(words.toSet(), hasLength(25), reason: '${l.code} $day');
          for (var k = 1; k < words.length; k++) {
            expect(words[k][0], words[k - 1][4], reason: '${l.code} $day');
          }
          expect(DailyBlitz.of(bank, day)!.words(25), words);
        }
      }
      final en = await WordBank.load(langs.firstWhere((l) => l.code == 'en'));
      final before = DailyBlitz.of(en, '2027-01-04')!;
      expect(before.chained, isFalse);
      expect(before.words(6), [
        'ahead', 'heron', 'swept', 'shots', 'zones', 'aisle', //
      ]);
    });
  });

  test('a run comes to its words, its quick ones and its fastest', () {
    final t = blitzTally(
      ['crane', 'clamp', 'moist'],
      ['moist', 'crane', 'a', 'b', 'c', 'd', 'e', 'f', 'moist'],
      [9000, 3000, 1, 1, 1, 1, 1, 1, 7000],
    );
    expect(t, (solved: 2, missed: 1, quick: 2, fastest: 7000));
    // a time that was lost is not a fast one
    expect(blitzTally(['crane'], ['crane'], [null]).fastest, isNull);
    expect(blitzTally(['crane'], const []).solved, 0);
  });
}
