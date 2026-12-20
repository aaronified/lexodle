import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart';

void main() {
  const a = Mark.absent, g = Mark.correct;

  test('a letter nobody tried stays a plain key while one board is done', () {
    // board 4 has all its letters, so it rules q out; the other boards do not
    final keys = quartetKeys(
      guessed: const {},
      live: [true, true, true, true],
      ruled: [
        {},
        {},
        {},
        {'q'},
      ],
    );
    expect(keys['q'], [null, null, null, null]);
  });

  test('every board in play ruling a letter out greys the whole key', () {
    final keys = quartetKeys(
      guessed: const {},
      live: [true, true, true, true],
      ruled: [
        {'q'},
        {'q'},
        {'q'},
        {'q'},
      ],
    );
    expect(keys['q'], [a, a, a, a]);
  });

  test('a solved board does not hold the others back', () {
    final keys = quartetKeys(
      guessed: const {},
      live: [false, true, true, true],
      solved: [true, false, false, false],
      ruled: [
        {},
        {'q'},
        {'q'},
        {'q'},
      ],
    );
    // the solved board is grey, and the boards in play rule q out
    expect(keys['q'], [a, a, a, a]);
  });

  test('a board out of play but not solved keeps only what it played', () {
    // (a lost game: no board is live, the first was never solved)
    final keys = quartetKeys(
      guessed: {
        'e': [g, null, null, null],
      },
      live: [false, false, false, false],
      solved: [false, true, true, true],
      ruled: [{}, {}, {}, {}],
      letters: 'eq'.split(''),
    );
    expect(keys['e'], [g, a, a, a]);
    expect(keys['q'], [null, a, a, a]);
  });

  test('a key every board has marked is all marked, solved ones too', () {
    final keys = quartetKeys(
      guessed: {
        'q': [a, null, null, null],
      },
      live: [false, true, true, true],
      ruled: [
        {},
        {'q'},
        {'q'},
        {'q'},
      ],
    );
    expect(keys['q'], [a, a, a, a]);
  });

  test('what the guesses marked is kept, and a found letter is not greyed', () {
    final keys = quartetKeys(
      guessed: {
        'e': [g, null, null, null],
        't': [a, a, null, null],
      },
      live: [true, true, true, true],
      // (a board never rules out a letter it has found)
      ruled: [
        {'t'},
        {'e', 't'},
        {'e', 't'},
        {'e', 't'},
      ],
    );
    // green on one board: the key is not certain on every board
    expect(keys['e'], [g, null, null, null]);
    // absent on two and ruled out on the rest: all grey
    expect(keys['t'], [a, a, a, a]);
  });

  test('a grey hint shows on its own board, and all grey when all agree', () {
    var keys = quartetKeys(
      guessed: const {},
      live: [true, true, true, true],
      ruled: [{}, {}, {}, {}],
      hinted: {
        'z': {1},
      },
    );
    expect(keys['z'], [null, a, null, null]);
    keys = quartetKeys(
      guessed: const {},
      live: [true, true, true, true],
      ruled: [
        {'z'},
        {},
        {'z'},
        {'z'},
      ],
      hinted: {
        'z': {1},
      },
    );
    expect(keys['z'], [a, a, a, a]);
  });

  test('a solved board is grey on every key, played or not', () {
    final letters = 'abcdefghijklmnopqrstuvwxyz'.split('');
    final keys = quartetKeys(
      guessed: {
        'a': [Mark.correct, Mark.present, null, null],
        'c': [Mark.absent, null, null, null],
        'd': [null, Mark.absent, null, null],
      },
      live: [false, true, true, true],
      solved: [true, false, false, false],
      ruled: [<String>{}, <String>{}, <String>{}, <String>{}],
      letters: letters,
    );
    // the solved board's part is grey on all 26 keys, green and yellow too
    for (final l in letters) {
      expect(keys[l]![0], a, reason: l);
    }
    // the boards in play keep what they have
    expect(keys['a']![1], Mark.present);
    expect(keys['d']![1], a);
    // a letter nobody tried stays plain on them, so the key is not filled
    expect(keys['b'], [a, null, null, null]);
  });

  test('every board solved: the whole keyboard is grey', () {
    final keys = quartetKeys(
      guessed: {
        'a': [g, g, Mark.present, a],
      },
      live: [false, false, false, false],
      solved: [true, true, true, true],
      ruled: [{}, {}, {}, {}],
      letters: 'az'.split(''),
    );
    expect(keys['a'], [a, a, a, a]);
    expect(keys['z'], [a, a, a, a]);
  });
}
