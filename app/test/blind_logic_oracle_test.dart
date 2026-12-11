// The colour logic of a blind game against brute force: every secret over a
// small alphabet (the letters of the guesses and one letter no guess has) is
// tried, and what the solver says must be exactly what they show.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_logic.dart';
import 'package:lexodle/logic.dart';

/// The colours of [guess] for [secret] (code units), as [Mark] indices: a
/// second writing of the rule, checked against [evaluate] below.
void colours(List<int> secret, List<int> guess, List<int> out, List<int> cnt) {
  final n = guess.length;
  cnt.fillRange(0, cnt.length, 0);
  for (var i = 0; i < n; i++) {
    cnt[secret[i]]++;
  }
  for (var i = 0; i < n; i++) {
    if (secret[i] == guess[i]) {
      out[i] = 0;
      cnt[guess[i]]--;
    } else {
      out[i] = -1;
    }
  }
  for (var i = 0; i < n; i++) {
    if (out[i] == 0) continue;
    if (cnt[guess[i]] > 0) {
      out[i] = 1;
      cnt[guess[i]]--;
    } else {
      out[i] = 2;
    }
  }
}

/// A row with the counts [secret] gives [guess].
BlindRow rowOf(String secret, String guess) {
  final m = evaluate(secret, guess);
  return BlindRow(
    guess,
    m.where((x) => x == Mark.correct).length,
    m.where((x) => x == Mark.present).length,
  );
}

class Oracle {
  /// Every secret over [alphabet] that gives [rows] their counts.
  Oracle(this.rows, this.alphabet) {
    final n = rows.first.word.length;
    final guesses = [for (final r in rows) r.word.codeUnits];
    final abc = [for (final c in alphabet) c.codeUnitAt(0)];
    final w = Uint8List(n);
    final at = List.filled(n, 0);
    final out = List.filled(n, 0);
    final cnt = List.filled(256, 0);
    for (var i = 0; i < n; i++) {
      w[i] = abc[0];
    }
    while (true) {
      var fits = true;
      for (var r = 0; r < rows.length && fits; r++) {
        final g = guesses[r];
        var green = 0;
        for (var i = 0; i < n; i++) {
          if (w[i] == g[i]) green++;
        }
        if (green != rows[r].green) {
          fits = false;
          break;
        }
        colours(w, g, out, cnt);
        var y = 0;
        for (var i = 0; i < n; i++) {
          if (out[i] == 1) y++;
        }
        fits = y == rows[r].yellow;
      }
      if (fits) secrets.add(Uint8List.fromList(w));
      var p = n - 1;
      while (p >= 0) {
        if (++at[p] < abc.length) {
          w[p] = abc[at[p]];
          break;
        }
        at[p] = 0;
        w[p] = abc[0];
        p--;
      }
      if (p < 0) break;
    }
    // the colours each tile takes, as bits
    seen = [for (final _ in rows) List.filled(n, 0)];
    for (final s in secrets) {
      for (var r = 0; r < rows.length; r++) {
        colours(s, guesses[r], out, cnt);
        for (var i = 0; i < n; i++) {
          seen[r][i] |= 1 << out[i];
        }
      }
    }
  }

  final List<BlindRow> rows;
  final List<String> alphabet;
  final secrets = <Uint8List>[];
  late final List<List<int>> seen;

  /// The one colour of a tile, or null when the secrets differ on it.
  Mark? forced(int r, int i) => switch (seen[r][i]) {
    1 => Mark.correct,
    2 => Mark.present,
    4 => Mark.absent,
    _ => null,
  };

  /// In every secret, in none, or neither.
  Mark? letter(String ch) {
    final c = ch.codeUnitAt(0);
    var has = 0;
    for (final s in secrets) {
      if (s.contains(c)) has++;
    }
    return has == 0
        ? Mark.absent
        : has == secrets.length
        ? Mark.present
        : null;
  }

  /// The pencilled tiles that are in a minimal conflict, by trying every
  /// subset of them.
  Set<(int, int)> dots(List<List<Mark?>> pencil) {
    final n = rows.first.word.length;
    final tiles = <(int, int)>[
      for (var r = 0; r < rows.length; r++)
        for (var i = 0; i < n; i++)
          if (pencil[r][i] != null) (r, i),
    ];
    final k = tiles.length;
    final ok = Uint8List(1 << k);
    final out = List.filled(n, 0);
    final cnt = List.filled(256, 0);
    for (final s in secrets) {
      var agree = 0;
      for (var r = 0; r < rows.length; r++) {
        colours(s, rows[r].word.codeUnits, out, cnt);
        for (var a = 0; a < k; a++) {
          if (tiles[a].$1 == r &&
              out[tiles[a].$2] == pencil[r][tiles[a].$2]!.index) {
            agree |= 1 << a;
          }
        }
      }
      ok[agree] = 1;
    }
    // a part of a set that holds, holds
    for (var m = (1 << k) - 1; m >= 0; m--) {
      if (ok[m] == 0) continue;
      for (var a = 0; a < k; a++) {
        if (m >> a & 1 != 0) ok[m & ~(1 << a)] = 1;
      }
    }
    final dotted = <(int, int)>{};
    for (var m = 1; m < 1 << k; m++) {
      if (ok[m] != 0) continue;
      var minimal = true;
      for (var a = 0; a < k && minimal; a++) {
        if (m >> a & 1 != 0 && ok[m & ~(1 << a)] == 0) minimal = false;
      }
      if (!minimal) continue;
      for (var a = 0; a < k; a++) {
        if (m >> a & 1 != 0) dotted.add(tiles[a]);
      }
    }
    return dotted;
  }

  /// Whether some secret gives every tile of [pencil] its colour.
  bool holds(List<List<Mark?>> pencil) {
    final n = rows.first.word.length;
    final out = List.filled(n, 0);
    final cnt = List.filled(256, 0);
    for (final s in secrets) {
      var all = true;
      for (var r = 0; r < rows.length && all; r++) {
        colours(s, rows[r].word.codeUnits, out, cnt);
        for (var i = 0; i < n && all; i++) {
          all = pencil[r][i] == null || pencil[r][i]!.index == out[i];
        }
      }
      if (all) return true;
    }
    return false;
  }
}

/// Counts of what was checked, printed at the end.
var games = 0, tilesChecked = 0, forcedSeen = 0, pencils = 0, conflicting = 0;
var secretsTried = 0;
var obviousTiles = 0, obviousPencils = 0;

/// The last game checked, at the level of the obvious rules.
late BlindFacts obviousFacts;

/// Checks the facts of [rows] against the oracle: sound and complete, tiles
/// and letters.
(BlindFacts, Oracle) check(List<BlindRow> rows, List<String> alphabet) {
  final facts = BlindLogic.settle(rows, alphabet: alphabet);
  final o = Oracle(rows, alphabet);
  final what = rows.map((r) => '${r.word} ${r.green},${r.yellow}').join(' · ');
  expect(facts.exact, isTrue, reason: 'within budget: $what');
  expect(o.secrets, isNotEmpty, reason: what);
  games++;
  secretsTried += pow(alphabet.length, rows.first.word.length).toInt();
  for (var r = 0; r < rows.length; r++) {
    for (var i = 0; i < rows[r].word.length; i++) {
      tilesChecked++;
      if (o.forced(r, i) != null) forcedSeen++;
      // sound (what is forced is so in every secret) and complete (what is
      // so in every secret is forced): the two are equal
      expect(facts.tile(r, i), o.forced(r, i), reason: '$what: tile $r,$i');
    }
  }
  // the obvious rules are sound: what they fix, the exact logic fixes, with
  // the same colour (they fix less: how much less is counted)
  final plain = BlindLogic.settle(
    rows,
    alphabet: alphabet,
    level: BlindLevel.obvious,
  );
  obviousFacts = plain;
  expect(plain.level, BlindLevel.obvious);
  for (var r = 0; r < rows.length; r++) {
    for (var i = 0; i < rows[r].word.length; i++) {
      final m = plain.tile(r, i);
      if (m == null) continue;
      obviousTiles++;
      expect(m, o.forced(r, i), reason: '$what: obvious tile $r,$i');
      expect(plain.why(r, i), isNotNull, reason: '$what: why $r,$i');
      // and the exact facts explain it the same way
      expect(facts.why(r, i), plain.why(r, i));
    }
  }
  for (final e in plain.letters.entries) {
    expect(e.value, o.letter(e.key), reason: '$what: obvious ${e.key}');
  }
  for (final ch in alphabet) {
    // the letters no guess has are alike: all out together, and none known
    // to be in unless it is the only one
    final want = o.letter(ch);
    expect(facts.letters[ch], want, reason: '$what: letter $ch');
  }
  return (facts, o);
}

/// Pencils random colours on tiles not forced and checks the red dots.
void checkPencils(BlindFacts facts, Oracle o, Random rnd, int times) {
  final rows = o.rows;
  final n = rows.first.word.length;
  final open = <(int, int)>[
    for (var r = 0; r < rows.length; r++)
      for (var i = 0; i < n; i++)
        if (facts.tile(r, i) == null) (r, i),
  ];
  if (open.isEmpty) return;
  final out = List.filled(n, 0);
  final cnt = List.filled(256, 0);
  for (var t = 0; t < times; t++) {
    // mostly the colours of one secret that fits, with some wrong ones
    final s = o.secrets[rnd.nextInt(o.secrets.length)];
    final pencil = [for (final _ in rows) List<Mark?>.filled(n, null)];
    final k = 1 + rnd.nextInt(min(9, open.length));
    final lie = rnd.nextInt(4) == 0 ? 0.0 : 0.1 + rnd.nextDouble() * 0.4;
    for (final (r, i) in (List.of(open)..shuffle(rnd)).take(k)) {
      colours(s, rows[r].word.codeUnits, out, cnt);
      pencil[r][i] = rnd.nextDouble() < lie
          ? Mark.values[rnd.nextInt(3)]
          : Mark.values[out[i]];
    }
    // (the budget is tried apart: here the search runs to its end)
    final dots = facts.dots(pencil, budget: 1 << 30);
    final got = <(int, int)>{
      for (var r = 0; r < rows.length; r++)
        for (var i = 0; i < n; i++)
          if (dots[r][i]) (r, i),
    };
    final want = o.dots(pencil);
    final what =
        '${rows.map((r) => '${r.word} ${r.green},${r.yellow}').join(' · ')} '
        'pencil $pencil';
    if (facts.level == BlindLevel.obvious) {
      obviousPencils++;
    } else {
      pencils++;
      if (want.isNotEmpty) conflicting++;
    }
    if (facts.level == BlindLevel.obvious) {
      // in the game the dots are the plain ones: never a false alarm (a dot
      // means no secret realises the pencil), but a conflict only a deduction
      // shows is left to the player
      if (got.isNotEmpty) expect(o.holds(pencil), isFalse, reason: what);
      return;
    }
    // flagged iff no secret realises the pencil
    expect(got.isNotEmpty, !o.holds(pencil), reason: what);
    // and the dots are the tiles of the minimal conflicts, no more, no less
    expect(got, want, reason: what);
  }
}

String word(Random rnd, String pool, int n, {int repeat = 0}) {
  final w = [for (var i = 0; i < n; i++) pool[rnd.nextInt(pool.length)]];
  // a letter twice or three times, on demand
  if (repeat > 1) {
    final ch = pool[rnd.nextInt(pool.length)];
    for (final p in (List.generate(n, (i) => i)..shuffle(rnd)).take(repeat)) {
      w[p] = ch;
    }
  }
  return w.join();
}

void main() {
  // more games on demand: ORACLE_SCALE=10 flutter test test/blind_logic_oracle_test.dart
  final scale = int.tryParse(Platform.environment['ORACLE_SCALE'] ?? '') ?? 1;
  test('the second writing of the colour rule agrees with evaluate', () {
    final rnd = Random(7);
    final out = List.filled(5, 0);
    final cnt = List.filled(256, 0);
    for (var t = 0; t < 2000; t++) {
      final a = word(rnd, 'abcd', 5), b = word(rnd, 'abcd', 5);
      colours(a.codeUnits, b.codeUnits, out, cnt);
      expect(out, [for (final m in evaluate(a, b)) m.index], reason: '$a $b');
    }
  });

  // random games over a small alphabet: the letters the guesses use, plus one
  // letter no guess has (`?`), so that every secret can be tried
  for (final (n, pool, count) in [
    (4, 'abcdef', 400 * scale),
    (5, 'abcde', 350 * scale),
    (5, 'abcdefgh', 120 * scale),
    (6, 'abcd', 180 * scale),
  ]) {
    test('random games of $n letters over ${pool.length + 1}: forced tiles, '
        'letters and red dots', () {
      final rnd = Random(1000 + n * 16 + pool.length);
      for (var g = 0; g < count; g++) {
        final abc = [...pool.split(''), '?'];
        final secret = word(
          rnd,
          abc.join(),
          n,
          repeat: rnd.nextInt(3) == 0 ? 2 + rnd.nextInt(2) : 0,
        );
        final rows = [
          for (var k = 1 + rnd.nextInt(6); k > 0; k--)
            rowOf(
              secret,
              // guesses with a letter twice and three times
              word(rnd, pool, n, repeat: [0, 0, 2, 3][rnd.nextInt(4)]),
            ),
        ];
        final (facts, o) = check(rows, abc);
        checkPencils(facts, o, rnd, 4);
        checkPencils(obviousFacts, o, rnd, 4);
      }
    });
  }

  test('every letter of the alphabet used: no letter is left over', () {
    final rnd = Random(99);
    for (var g = 0; g < 120 * scale; g++) {
      // the secret has only letters that the guesses have between them, or
      // (some games) one or two letters more of the alphabet
      const pool = 'abcde';
      final secret = word(rnd, pool, 5);
      final rows = [
        for (var k = 2 + rnd.nextInt(4); k > 0; k--)
          rowOf(secret, word(rnd, pool, 5)),
      ];
      final abc = pool.split('');
      final (facts, o) = check(rows, abc);
      checkPencils(facts, o, rnd, 3);
      checkPencils(obviousFacts, o, rnd, 3);
    }
  });

  group('a guess with a letter twice or three times', () {
    for (final secret in ['e?b?a', 'e?bea', 'eebea', '?a?b?', 'aeeeb']) {
      test('against $secret', () {
        final rnd = Random(secret.hashCode);
        for (final guesses in [
          ['abeab', 'ebbea'],
          ['eeabe', 'baeee'],
          ['eabee', 'abbae', 'beeea'],
          ['aaeee', 'eeeab', 'ababa'],
        ]) {
          final rows = [for (final g in guesses) rowOf(secret, g)];
          final (facts, o) = check(rows, ['a', 'b', 'e', '?']);
          checkPencils(facts, o, rnd, 12);
          checkPencils(obviousFacts, o, rnd, 12);
        }
      });
    }

    test('the copy too many is grey, the copy in place green', () {
      // one e, at the start: with b and a out, the green of ebbea is its
      // first e and the second one is a copy too many
      final rows = [
        rowOf('e????', 'ababa'),
        rowOf('e????', 'bbbeb'),
        rowOf('e????', 'ebbea'),
      ];
      final (facts, _) = check(rows, ['a', 'b', 'e', '?']);
      expect(facts.tile(1, 3), Mark.present);
      expect(facts.tile(2, 0), Mark.correct);
      expect(facts.tile(2, 3), Mark.absent);
      expect(facts.letters['e'], Mark.present);
    });
  });

  group('real games', () {
    List<BlindRow> game(String secret, String guesses) => [
      for (final g in guesses.split(' ')) rowOf(secret, g),
    ];

    test('empty: m and p yellow, the second e of elden grey', () {
      final rows = game(
        'empty',
        'tares child young blimp ramen minds glide blink elden',
      );
      expect(
        [for (final r in rows) '${r.green},${r.yellow}'].join(' '),
        '0,2 0,0 0,1 0,2 0,2 0,1 0,1 0,0 1,0',
      );
      final abc = [
        ...{for (final r in rows) ...r.word.split('')},
        '?',
      ];
      final (facts, o) = check(rows, abc);
      for (final ch in 'childbnk'.split('')) {
        expect(facts.letters[ch], Mark.absent, reason: ch);
      }
      // blimp: b, l, i out, so m and p are its two right letters, not in place
      expect(facts.tile(3, 3), Mark.present);
      expect(facts.tile(3, 4), Mark.present);
      // tares: the e is in the word, not at its place there
      expect(facts.tile(0, 3), Mark.present);
      // elden: the green is the first e, the second is a copy too many
      expect(facts.tile(8, 0), Mark.correct);
      expect(facts.tile(8, 3), Mark.absent);
      expect(facts.letters['e'], Mark.present);
      checkPencils(facts, o, Random(1), 40);
      checkPencils(obviousFacts, o, Random(1), 40);
      // a yellow on the second e of elden cannot be pencilled: it is fixed
      final pencil = [for (final _ in rows) List<Mark?>.filled(5, null)];
      pencil[8][3] = Mark.present;
      expect(facts.dots(pencil).every((r) => r.every((d) => !d)), isTrue);
    });

    test('icing: the c of actor is green', () {
      final rows = game('icing', 'tares child young ching chore actor');
      expect(
        [for (final r in rows) '${r.green},${r.yellow}'].join(' '),
        '0,0 1,1 2,0 3,1 0,1 1,0',
      );
      final abc = [
        ...{for (final r in rows) ...r.word.split('')},
        '?',
      ];
      final (facts, o) = check(rows, abc);
      for (final ch in 'taresyouhld'.split('')) {
        expect(facts.letters[ch], Mark.absent, reason: ch);
      }
      // young: n and g are its two greens
      expect(facts.tile(2, 3), Mark.correct);
      expect(facts.tile(2, 4), Mark.correct);
      // ching: i, n, g in place and the c elsewhere
      expect(
        [for (var i = 0; i < 5; i++) facts.tile(3, i)],
        [Mark.present, Mark.absent, Mark.correct, Mark.correct, Mark.correct],
      );
      // actor: only the c can be its right letter, and it is in place; the o
      // is out, so no yellow can be pencilled on it
      expect(facts.tile(5, 1), Mark.correct);
      expect(facts.tile(5, 3), Mark.absent);
      // the i of child is green: a place has one letter
      expect(facts.tile(1, 2), Mark.correct);
      checkPencils(facts, o, Random(2), 40);
      checkPencils(obviousFacts, o, Random(2), 40);
    });

    test('a green a where the i is green too: a place has one letter', () {
      final rows = [
        const BlindRow('child', 1, 2),
        const BlindRow('chart', 1, 0),
      ];
      final abc = [
        ...{for (final r in rows) ...r.word.split('')},
        '?',
      ];
      final (facts, o) = check(rows, abc);
      final pencil = [for (final _ in rows) List<Mark?>.filled(5, null)];
      pencil[0][2] = Mark.correct;
      expect(facts.dots(pencil).any((r) => r.any((d) => d)), isFalse);
      pencil[1][2] = Mark.correct;
      // (the budget is tried apart: here the search runs to its end)
      final dots = facts.dots(pencil, budget: 1 << 30);
      expect(dots[0][2] && dots[1][2], isTrue);
      expect(o.dots(pencil), {(0, 2), (1, 2)});
    });

    test('chits 1,2: two greens are dotted at once, a third too', () {
      final rows = [const BlindRow('chits', 1, 2)];
      final (facts, o) = check(rows, ['c', 'h', 'i', 't', 's', '?']);
      final pencil = [List<Mark?>.filled(5, null)];
      pencil[0][2] = Mark.correct;
      expect(facts.dots(pencil)[0], everyElement(isFalse));
      pencil[0][3] = Mark.correct;
      expect(facts.dots(pencil)[0], [false, false, true, true, false]);
      pencil[0][1] = Mark.correct;
      expect(facts.dots(pencil)[0], [false, true, true, true, false]);
      expect(o.dots(pencil), {(0, 1), (0, 2), (0, 3)});
      // a grey on the c has no part in it: no dot
      pencil[0][0] = Mark.absent;
      expect(facts.dots(pencil)[0], [false, true, true, true, false]);
    });
  });

  test('no word list: the logic is given guesses, counts and letters', () {
    // by construction: these are the only ways in, and none takes a word
    // list. the answer of a strings-only game is found like any other
    final BlindFacts Function(
      List<BlindRow>, {
      Iterable<String>? alphabet,
      BlindLevel level,
      int budget,
      bool keep,
    })
    settle = BlindLogic.settle;
    final facts = settle([const BlindRow('zzqqx', 0, 0)]);
    final List<List<bool>> Function(List<List<Mark?>>, {int budget}) dots =
        facts.dots;
    expect(dots([List.filled(5, null)])[0], everyElement(isFalse));
    expect(facts.tile(0, 0), Mark.absent);
  });

  test('past the budget the obvious rules stand in, and nothing throws', () {
    final rows = [const BlindRow('crane', 0, 0), const BlindRow('moist', 1, 2)];
    final facts = BlindLogic.settle(rows, budget: 1);
    expect(facts.exact, isFalse);
    expect(facts.tile(0, 0), Mark.absent);
    expect(facts.tile(1, 0), isNull);
    final pencil = [
      List<Mark?>.filled(5, null),
      [Mark.correct, Mark.correct, null, null, null],
    ];
    expect(facts.dots(pencil)[1], [true, true, false, false, false]);
    // the dots alone out of budget
    final full = BlindLogic.settle(rows);
    expect(full.exact, isTrue);
    expect(full.dots(pencil, budget: 0)[1], [true, true, false, false, false]);
  });

  tearDownAll(() {
    // ignore: avoid_print
    print(
      'oracle: $games games, $secretsTried secrets tried, $tilesChecked tiles '
      '($forcedSeen forced), $pencils pencils ($conflicting conflicting). '
      'obvious rules: $obviousTiles of the $forcedSeen forced tiles '
      '(${(100 * obviousTiles / max(1, forcedSeen)).toStringAsFixed(1)}%), '
      '$obviousPencils pencils checked on them',
    );
  });
}
