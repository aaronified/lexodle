import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/logic.dart';

List<(String, List<Mark>)> rows(String answer, List<String> guesses) => [
  for (final w in guesses) (w, evaluate(answer, w)),
];

bool learns(String answer, List<String> before, String guess) =>
    blitzLearns(rows(answer, before), guess, evaluate(answer, guess));

void main() {
  test('what a guess adds goes down with each word solved', () {
    expect([for (var i = 0; i < 8; i++) blitzClueGain(i)], [
      6, 5, 4, 3, 2, 1, 1, 1, //
    ]);
    expect([for (var i = 0; i < 12; i++) blitzSolveGain(i)], [
      25, 23, 21, 19, 17, 15, 13, 11, 9, 7, 5, 5, //
    ]);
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
    return BlitzRun((before) => chain[before.length % 3]);
  }

  test('a run adds time for clues and words, and goes on after six misses', () {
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
