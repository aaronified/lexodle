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
    // the solved board never tried q, and is greyed with the rest
    expect(keys['q'], [a, a, a, a]);
  });

  test('a letter guessed grey on every open board greys the whole key', () {
    // board 3 was solved before y was tried
    final keys = quartetKeys(
      guessed: {
        'y': [a, a, null, a],
      },
      live: [true, true, false, true],
      solved: [false, false, true, false],
      ruled: [{}, {}, {}, {}],
    );
    expect(keys['y'], [a, a, a, a]);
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

  test('a solved board greys the letters it played, and only those', () {
    final keys = quartetKeys(
      guessed: {
        'a': [Mark.correct, Mark.present, null, null],
        'c': [Mark.absent, null, null, null],
        'e': [Mark.present, g, null, null],
        'd': [null, Mark.absent, null, null],
      },
      live: [false, true, true, true],
      solved: [true, false, false, false],
      ruled: [<String>{}, <String>{}, <String>{}, <String>{}],
    );
    // what the solved board played is grey on it, green and yellow too
    expect(keys['a']![0], a);
    expect(keys['c']![0], a);
    expect(keys['e']![0], a);
    // a letter it never tried stays plain on it
    expect(keys['d']![0], isNull);
    // the boards in play keep what they have
    expect(keys['a']![1], Mark.present);
    expect(keys['e']![1], g);
    expect(keys['d']![1], a);
    // a letter nobody tried has no marks at all
    expect(keys.containsKey('b'), isFalse);
  });

  test('every board solved: only the letters played are grey', () {
    final keys = quartetKeys(
      guessed: {
        'a': [g, g, Mark.present, a],
        't': [a, null, Mark.present, null],
      },
      live: [false, false, false, false],
      solved: [true, true, true, true],
      ruled: [{}, {}, {}, {}],
    );
    expect(keys['a'], [a, a, a, a]);
    expect(keys['t'], [a, null, a, null]);
    expect(keys.containsKey('z'), isFalse);
  });

  test('two greens of one letter, and a hinted letter, count as found', () {
    const n = Mark.absent;
    final marks = [
      [g, g, n, n, n],
      [n, n, n, n, g],
    ];
    const guesses = ['elxyz', 'mnope'];
    // e at two places and l: three of five, nothing ruled out yet
    expect(ruledOut(guesses, marks, 5, ['q']), isEmpty);
    expect(
      ruledOut(guesses, marks, 5, ['q'], known: [('a', 2), ('v', null)]),
      {'q'},
    );
  });
}
