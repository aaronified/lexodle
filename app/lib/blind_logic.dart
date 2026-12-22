/// The colour logic of a blind game: what the counts of the guesses settle,
/// and which pencilled colours cannot be true.
///
/// THE SEMANTICS
///
/// The secret is a string `w` of `n` letters over the alphabet. Nothing else
/// is known of it: no word list is read here, so nothing shown can leak which
/// dictionary words still fit. The letters no guess has used all behave alike
/// (none of them counts in any row), so they are one letter here, "other".
///
/// A tile is letter `l` at place `i` of the guess of row `r`. Its colour is a
/// function of the secret alone:
///
///  * green  iff `w[i] == l`;
///  * yellow iff `w[i] != l` and the secret has a copy of `l` left for it:
///    `count(w, l) >= greens + before + 1`, with `greens` the green tiles of
///    `l` in the row and `before` the non-green tiles of `l` to its left;
///  * grey   otherwise.
///
/// For a letter the guess has once that is: yellow iff `w[i] != l` and `l` is
/// in the secret; grey iff `l` is not in the secret at all. For a letter the
/// guess has twice or more, a grey tile only says the secret has fewer copies
/// than the guess shows up to that tile.
///
/// A row shows two counts, `G` greens and `Y` yellows, which are two
/// constraints on the secret: `G = #{i : w[i] == guess[i]}` and
/// `G + Y = sum over letters of min(count(w, l), count(guess, l))`. A secret
/// is CONSISTENT when it gives every row its counts.
///
/// What carries from row to row, and what does not:
///
///  * green is a fact of a letter and a place (`w[i] == l`), so it is the same
///    for the tile `l` at place `i` of every row;
///  * not green (`w[i] != l`) carries the same way;
///  * for a letter the guess has once, yellow (`w[i] != l`, `l` in the word)
///    is the same in every row that has `l` once, and grey (`l` not in the
///    word) is the same at every place of every such row;
///  * yellow or grey of a copy of a letter the guess has twice or more depends
///    on that row's copies: it does not carry to any other row.
///
/// A tile is FORCED when it has the same colour in every consistent secret:
/// the counts settle it outright, whatever the player thinks. A letter is IN
/// (OUT) when every consistent secret has it (lacks it).
///
/// A pencil is a colour on some of the tiles that are not forced. It is
/// CONFLICTING when no consistent secret gives every pencilled tile its
/// colour. A subset of it is a minimal conflict when it is conflicting and no
/// smaller part of it is. A pencilled tile carries a RED DOT iff it takes part
/// in at least one minimal conflict: equivalently, iff some largest-possible
/// consistent part of the pencil has to leave it out. A pencil that can be
/// true carries no dot at all, and neither does a tile that every way of
/// mending the pencil keeps.
///
/// THE SOLVER
///
/// An exact search over the secrets (a constraint problem: a letter for each
/// place, and a number of copies for each letter), in [_Solver]:
///
///  * the counts of each row are kept as bounds, narrowed to a fixed point at
///    every step: the greens of the row (places that hold its letter), its
///    yellows (letters in the word and not in their place), its right letters
///    (copies of its letters), and for each letter the places it can take
///    against the copies it can have;
///  * the copies are chosen before the places, letter by letter. The right
///    letters of the rows are about the copies alone, so that smaller problem
///    is solved on its own with a memory of the states met, and the search
///    never enters a choice of copies that the counts refuse whatever the
///    places;
///  * the places are chosen tile by tile (this tile of this row is green, or
///    is not), in the row with the fewest tiles still open.
///
/// [BlindLogic.settle] asks, for each tile and colour not seen yet, whether a
/// consistent secret gives it. Each secret found answers many such questions
/// at once (every colour it gives is possible), and each "no" is kept as a
/// fact that narrows every later search. A tile with one possible colour is
/// forced; letters are asked the same way (a secret with it, one without).
///
/// [BlindFacts.dots] finds every minimal conflict of a pencil by the duality
/// of conflicts and mends (a mend is a smallest set of colours to rub out for
/// the rest to hold; the mends are the smallest sets that hit every
/// conflict): it tries a smallest set that hits the conflicts known and is no
/// known mend. If the rest holds the set is a new mend, if not the rest is
/// narrowed to a new conflict; when no such set is left, every conflict is
/// known. Tiles that say the same of the secret (a letter green at a place,
/// in two rows) are one colour here.
///
/// The search is bounded by a count of its steps, never by a clock, so the
/// same guesses always give the same colours. Past the budget it stops,
/// reports to the app log, and what is shown falls back to what was proved so
/// far and the obvious rules of the counts (`blind_obvious.dart`): sound,
/// but they find less.
///
/// THE TWO LEVELS
///
/// What is coloured for the player is a choice of the board ([BlindLevel]):
/// the game fixes only what the obvious rules settle, the study page all that
/// the exact search does. The red dots follow the level: in the game they mark
/// only what the counts and the coloured tiles show at once (more greens or
/// yellows than a row's counts, a row wholly coloured against them, two greens
/// at a place), so a colour that only a long deduction rules out is left for
/// the player to find; on the study page they are exact.
library;

import 'dart:typed_data';

import 'app_log.dart';
import 'blind_obvious.dart';
import 'logic.dart' show Mark;

/// How much of what the counts settle is coloured for the player.
enum BlindLevel {
  /// What one guess's counts settle, given the tiles already settled (the
  /// rules of `blind_obvious.dart`).
  obvious,

  /// Every tile that has one colour in every secret the counts allow.
  exact,
}

/// A submitted blind guess with its counts: right and in place, right
/// elsewhere.
class BlindRow {
  const BlindRow(this.word, this.green, this.yellow);
  final String word;
  final int green;
  final int yellow;
}

/// What the counts of the guesses of a blind game settle, at a [level]: the
/// tiles coloured for the player, and the letters that are in, or out of, the
/// word.
class BlindFacts {
  BlindFacts._(
    this.rows,
    this._tiles,
    this.letters, {
    required this.exact,
    this.level = BlindLevel.exact,
    List<List<Mark?>>? all,
    BlindObvious? obvious,
    List<String>? alphabet,
    _Solver? solver,
    _St? base,
  }) : _all = all ?? _tiles,
       _obvious = obvious,
       _alphabet = alphabet,
       _solver = solver,
       _base = base;

  /// No guess, or the colour logic off: nothing is settled.
  static final none = BlindFacts._(const [], const [], const {}, exact: true);

  /// The guesses these facts are of.
  final List<BlindRow> rows;
  final List<List<Mark?>> _tiles;

  /// Every tile the search proved, whatever the level: for the red dots.
  final List<List<Mark?>> _all;
  final BlindObvious? _obvious;
  final List<String>? _alphabet;

  /// The level these facts are shown at.
  final BlindLevel level;

  /// The letters settled: [Mark.absent] for one that is out of the word,
  /// [Mark.present] for one that is in it.
  final Map<String, Mark> letters;

  /// Whether the search ran to its end. False when it ran out of budget (or
  /// the counts contradict each other): the obvious rules then stand in for
  /// what it had not proved.
  final bool exact;

  final _Solver? _solver;
  final _St? _base;

  /// The colour the counts settle for tile [i] of row [r], or null.
  Mark? tile(int r, int i) {
    if (r < 0 || r >= _tiles.length) return null;
    final row = _tiles[r];
    return i < 0 || i >= row.length ? null : row[i];
  }

  /// The tiles of [pencil] (a colour, or null, for each tile of each row;
  /// what is on a settled tile is not read) that carry a red dot: those that
  /// take part in a minimal conflict.
  List<List<bool>> dots(
    List<List<Mark?>> pencil, {
    int budget = BlindLogic.dotsBudget,
  }) {
    final out = [for (final r in rows) List<bool>.filled(r.word.length, false)];
    _conflicts(pencil, out, null, budget);
    return out;
  }

  /// The minimal conflicts of [pencil]: each a list of colours that cannot be
  /// true together (one alone, when it cannot be true at all), and each
  /// colour the tiles `(row, place)` that say it. Empty when the search gave
  /// up: the dots are then those of the plain rules, with no conflict named.
  List<List<List<(int, int)>>> conflictsOf(
    List<List<Mark?>> pencil, {
    int budget = BlindLogic.dotsBudget,
  }) {
    final out = [for (final r in rows) List<bool>.filled(r.word.length, false)];
    final found = <List<List<(int, int)>>>[];
    return _conflicts(pencil, out, found, budget) ? found : const [];
  }

  /// Whether the search ran to its end.
  bool _conflicts(
    List<List<Mark?>> pencil,
    List<List<bool>> out,
    List<List<List<(int, int)>>>? found,
    int budget,
  ) {
    // the colours the logic reads: the player's, on tiles not settled
    final p = <List<Mark?>>[
      for (var r = 0; r < rows.length; r++)
        [
          for (var i = 0; i < rows[r].word.length; i++)
            _tiles[r][i] != null || r >= pencil.length || i >= pencil[r].length
                ? null
                : pencil[r][i],
        ],
    ];
    // in the game the dots are the plain ones: what the counts and the
    // coloured tiles show at once, never what only a deduction rules out
    if (level == BlindLevel.obvious) {
      BlindLogic._plainDots(this, p, out, _tiles);
      return true;
    }
    // a tile the search settled and the level leaves open: its own colour is
    // true whatever else is pencilled, any other is a conflict of one
    for (var r = 0; r < rows.length; r++) {
      for (var i = 0; i < p[r].length; i++) {
        final m = p[r][i], known = _all[r][i];
        if (m == null || known == null) continue;
        p[r][i] = null;
        if (m != known) {
          out[r][i] = true;
          found?.add([
            [(r, i)],
          ]);
        }
      }
    }
    if (!p.any((row) => row.any((m) => m != null))) return true;
    final solver = _solver, base = _base;
    if (solver != null && base != null) {
      try {
        final atoms = found == null ? null : <List<List<int>>>[];
        solver.conflicts(base, p, out, budget, atoms);
        final n = rows.first.word.length;
        for (final c in atoms ?? const <List<List<int>>>[]) {
          found!.add([
            for (final a in c) [for (final t in a) (t ~/ n, t % n)],
          ]);
        }
        return true;
      } on _OverBudget {
        appLog.w('blind', 'the red dots ran out of budget: plain rules');
      } catch (e) {
        appLog.w('blind', 'the red dots failed: ${e.runtimeType}');
      } finally {
        BlindLogic.steps = solver.taken;
      }
    }
    // (the dots found before the search gave up are true ones: they stay)
    BlindLogic._plainDots(this, p, out, _all);
    return false;
  }

  /// Why the tile [i] of row [r] is settled, when the obvious rules settle
  /// it: a sentence that names the guesses used. Null when they do not.
  String? why(int r, int i) {
    final o = _obvious;
    if (o == null || r < 0 || r >= o.why.length) return null;
    return i < 0 || i >= o.why[r].length ? null : o.why[r][i]?.call();
  }

  /// Why letter [ch] is out of the word, or in it, when the obvious rules say
  /// so of the letter itself. Null when they do not.
  String? whyOut(String ch) => _obvious?.outWhy[ch]?.call();
  String? whyIn(String ch) => _obvious?.inWhy[ch]?.call();

  final _forcing = <int, List<int>>{};

  /// A smallest set of rows whose counts alone already settle tile [i] of
  /// row [r] (it has row [r] in it; no row of it can be left out). Empty when
  /// the tile is not settled, or the search gave up.
  List<int> forcingRows(int r, int i) {
    final want = r >= 0 && r < _all.length && i >= 0 && i < _all[r].length
        ? _all[r][i]
        : null;
    if (want == null || !exact) return const [];
    return _forcing.putIfAbsent(r * 64 + i, () {
      try {
        final keep = [for (var x = 0; x < rows.length; x++) x];
        for (var x = rows.length - 1; x >= 0; x--) {
          if (x == r || keep.length == 1) continue;
          final fewer = [
            for (final k in keep)
              if (k != x) k,
          ];
          final f = BlindLogic.settle(
            [for (final k in fewer) rows[k]],
            alphabet: _alphabet,
            keep: false,
          );
          if (f.exact && f._all[fewer.indexOf(r)][i] == want) {
            keep
              ..clear()
              ..addAll(fewer);
          }
        }
        return keep;
      } catch (e) {
        appLog.w('blind', 'the rows of a tile failed: ${e.runtimeType}');
        return const [];
      }
    });
  }
}

/// The colour logic of a blind game. It takes guesses and counts, and an
/// alphabet: never a word list.
abstract final class BlindLogic {
  /// The most steps the search for what the counts settle takes before it
  /// gives up (see the library comment). A game of eight letters and fourteen
  /// guesses takes some 200 steps, 2,000 one time in a hundred, and a step is
  /// some 3 microseconds: the budget is a few times the worst seen, and some
  /// 30 milliseconds at the very most.
  static const budget = 10000;

  /// The most steps the search for the red dots takes before it gives up.
  static const dotsBudget = 4000;

  /// The steps the last search took (for the tests of its speed).
  static int steps = 0;

  static final _cache = <String, BlindFacts>{};

  /// What the counts of [rows] settle. [alphabet] is every letter a secret
  /// can have; when null, or when it has a letter no guess used, the secret
  /// may hold letters that no guess has. The last few answers are kept, so
  /// asking again for the same guesses costs nothing.
  static BlindFacts settle(
    List<BlindRow> rows, {
    Iterable<String>? alphabet,
    BlindLevel level = BlindLevel.exact,
    int budget = BlindLogic.budget,
    bool keep = true,
  }) {
    if (rows.isEmpty) return BlindFacts.none;
    final abc = alphabet?.toList();
    final key = StringBuffer('${level.index};$budget;${abc?.join() ?? '*'}');
    for (final r in rows) {
      key.write(';${r.word},${r.green},${r.yellow}');
    }
    final k = key.toString();
    final hit = _cache.remove(k);
    if (hit != null) {
      _cache[k] = hit;
      return hit;
    }
    BlindFacts facts;
    final fixed = List<BlindRow>.unmodifiable(rows);
    try {
      facts = _settle(fixed, abc, budget, level);
    } catch (e) {
      appLog.w('blind', 'the colour logic failed: ${e.runtimeType}');
      facts = obvious(fixed, alphabet: abc, level: level);
    }
    if (!keep) return facts;
    _cache[k] = facts;
    while (_cache.length > 8) {
      _cache.remove(_cache.keys.first);
    }
    return facts;
  }

  static BlindFacts _settle(
    List<BlindRow> rows,
    List<String>? abc,
    int budget,
    BlindLevel level,
  ) {
    final n = rows.first.word.length;
    if (n == 0 || rows.any((r) => r.word.length != n)) {
      throw const FormatException();
    }
    final ids = <String, int>{};
    for (final r in rows) {
      for (var i = 0; i < n; i++) {
        ids.putIfAbsent(r.word[i], () => ids.length);
      }
    }
    final other = abc == null || abc.any((c) => !ids.containsKey(c));
    final solver = _Solver(rows, ids, other);
    final base = solver.fresh();
    final found = _Found(solver);
    var done = false;
    try {
      solver.begin(budget);
      done = solver.settle(base, found);
    } on _OverBudget {
      appLog.w('blind', 'the colour logic ran out of budget: plain rules');
    } finally {
      steps = solver.taken;
    }
    final plain = BlindObvious(rows, alphabet: abc);
    // what the search proved (all of it when it ran to its end), and what
    // the obvious rules say, which is true too
    final proved = [
      for (var r = 0; r < rows.length; r++)
        [
          for (var i = 0; i < n; i++)
            (found.consistent ? found.forced[r * n + i] : null) ??
                plain.tiles[r][i],
        ],
    ];
    final shown = level == BlindLevel.exact ? proved : plain.tiles;
    return BlindFacts._(
      rows,
      shown,
      level == BlindLevel.exact
          ? {...plain.letters, if (found.consistent) ...found.letters(ids, abc)}
          : plain.letters,
      exact: done,
      level: level,
      all: proved,
      obvious: plain,
      alphabet: abc,
      solver: done ? solver : null,
      base: done ? base : null,
    );
  }

  /// What the obvious rules alone settle of [rows] (see `blind_obvious.dart`):
  /// what the game colours for the player, and what stands in when the search
  /// gives up.
  static BlindFacts obvious(
    List<BlindRow> rows, {
    Iterable<String>? alphabet,
    BlindLevel level = BlindLevel.obvious,
  }) {
    final abc = alphabet?.toList();
    final plain = BlindObvious(rows, alphabet: abc);
    return BlindFacts._(
      List.unmodifiable(rows),
      plain.tiles,
      plain.letters,
      exact: false,
      level: level,
      obvious: plain,
      alphabet: abc,
    );
  }

  /// Whether the colour [m] of tile [i] of guess [r] cannot be true with the
  /// colours of the other tiles of the same letter (the laws of one letter):
  ///
  ///  * a letter is in the word or out of it: when every copy of it in a guess
  ///    is grey it is out, so no tile of it in any guess is green or yellow;
  ///  * a letter green at a place is the letter of that place: the same letter
  ///    at that place in another guess is green too, never grey or yellow.
  ///
  /// A tile with no colour set is read as the colour the logic proves for it.
  static bool _letterClash(
    BlindFacts f,
    Mark? Function(int r, int i) at,
    int r,
    int i,
    Mark m,
  ) {
    final x = f.rows[r].word[i];
    bool allOut(int q) {
      final w = f.rows[q].word;
      var any = false;
      for (var j = 0; j < w.length; j++) {
        if (w[j] != x) continue;
        if (at(q, j) != Mark.absent) return false;
        any = true;
      }
      return any;
    }

    if (m == Mark.absent) {
      if (allOut(r)) {
        for (var q = 0; q < f.rows.length; q++) {
          final w = f.rows[q].word;
          for (var j = 0; j < w.length; j++) {
            if (w[j] == x &&
                (at(q, j) == Mark.correct || at(q, j) == Mark.present)) {
              return true;
            }
          }
        }
      }
    } else {
      for (var q = 0; q < f.rows.length; q++) {
        if (q != r && allOut(q)) return true;
      }
    }
    for (var q = 0; q < f.rows.length; q++) {
      if (q == r || f.rows[q].word[i] != x) continue;
      final o = at(q, i);
      if (m == Mark.correct
          ? (o != null && o != Mark.correct)
          : o == Mark.correct) {
        return true;
      }
    }
    return false;
  }

  /// The red dots of the plain rules: the coloured tiles of a row with more
  /// greens or yellows than its counts, or wholly coloured and not matching
  /// them, and greens of two letters at one place.
  static void _plainDots(
    BlindFacts f,
    List<List<Mark?>> pencil,
    List<List<bool>> out,
    List<List<Mark?>> settled,
  ) {
    Mark? at(int r, int i) => settled[r][i] ?? pencil[r][i];
    // a tile with no colour of its own takes the one the logic proves for it
    Mark? atOrLogic(int r, int i) => at(r, i) ?? f._all[r][i];
    for (var r = 0; r < f.rows.length; r++) {
      final row = f.rows[r];
      final n = row.word.length;
      var g = 0, y = 0, set = 0;
      for (var i = 0; i < n; i++) {
        final m = at(r, i);
        if (m == null) continue;
        set++;
        if (m == Mark.correct) g++;
        if (m == Mark.present) y++;
      }
      final bad =
          g > row.green ||
          y > row.yellow ||
          (set == n && (g != row.green || y != row.yellow));
      for (var i = 0; i < n; i++) {
        final m = pencil[r][i];
        if (m == null) continue;
        var clash = false;
        if (m == Mark.correct) {
          for (var q = 0; q < f.rows.length && !clash; q++) {
            clash =
                f.rows[q].word[i] != row.word[i] && at(q, i) == Mark.correct;
          }
        }
        if (bad || clash || _letterClash(f, atOrLogic, r, i, m))
          out[r][i] = true;
      }
    }
  }
}

class _OverBudget implements Exception {
  const _OverBudget();
}

/// A state of the search: the letters each place can still take, and the
/// fewest and most copies of each letter.
class _St {
  _St(int n, int m)
    : dom = Uint8List(n * m),
      cmin = Int32List(m),
      cmax = Int32List(m);
  final Uint8List dom;
  final Int32List cmin, cmax;

  void set(_St o) {
    dom.setAll(0, o.dom);
    cmin.setAll(0, o.cmin);
    cmax.setAll(0, o.cmax);
  }
}

/// What the secrets found so far have shown: the colours each tile took, the
/// letters seen in and out, and the tiles proved to have one colour only.
class _Found {
  _Found(this.s)
    : seen = Uint8List(s.rows * s.n),
      inSeen = Uint8List(s.m),
      outSeen = Uint8List(s.m),
      isIn = Uint8List(s.m),
      isOut = Uint8List(s.m);
  final _Solver s;
  final Uint8List seen, inSeen, outSeen, isIn, isOut;
  final forced = <int, Mark>{};
  bool consistent = false;

  void record(Int32List w) {
    final n = s.n, cnt = s.cnt;
    for (var r = 0; r < s.rows; r++) {
      s.marks(r, w);
      for (var i = 0; i < n; i++) {
        seen[r * n + i] |= 1 << s.mk[i];
      }
    }
    cnt.fillRange(0, s.m, 0);
    for (var p = 0; p < n; p++) {
      cnt[w[p]]++;
    }
    for (var l = 0; l < s.m; l++) {
      if (cnt[l] > 0) {
        inSeen[l] = 1;
      } else {
        outSeen[l] = 1;
      }
    }
  }

  Map<String, Mark> letters(Map<String, int> ids, List<String>? abc) {
    final out = <String, Mark>{};
    for (final e in ids.entries) {
      if (isOut[e.value] != 0) out[e.key] = Mark.absent;
      if (isIn[e.value] != 0) out[e.key] = Mark.present;
    }
    // the letters no guess has are alike: out together, and none known to be
    // in unless it is the only one
    if (abc != null && s.other >= 0) {
      final rest = [
        for (final ch in abc)
          if (!ids.containsKey(ch)) ch,
      ];
      for (final ch in rest) {
        if (isOut[s.other] != 0) {
          out[ch] = Mark.absent;
        } else if (isIn[s.other] != 0 && rest.toSet().length == 1) {
          out[ch] = Mark.present;
        }
      }
    }
    return out;
  }
}

class _Solver {
  _Solver(List<BlindRow> rs, Map<String, int> ids, bool hasOther)
    : rows = rs.length,
      n = rs.first.word.length,
      m = ids.length + (hasOther ? 1 : 0),
      other = hasOther ? ids.length : -1 {
    gl = Int32List(rows * n);
    copies = Int32List(rows * n);
    before = Int32List(rows * n);
    greens = Int32List(rows);
    hits = Int32List(rows);
    for (var r = 0; r < rows; r++) {
      final k = <int, int>{};
      for (var i = 0; i < n; i++) {
        final l = ids[rs[r].word[i]]!;
        gl[r * n + i] = l;
        before[r * n + i] = k[l] ?? 0;
        k[l] = (k[l] ?? 0) + 1;
      }
      for (var i = 0; i < n; i++) {
        copies[r * n + i] = k[gl[r * n + i]]!;
      }
      rowLetters.add(Int32List.fromList(k.keys.toList()));
      rowCopies.add(Int32List.fromList(k.values.toList()));
      greens[r] = rs[r].green;
      hits[r] = rs[r].green + rs[r].yellow;
    }
    sz = Int32List(n);
    val = Int32List(n);
    cnt = Int32List(m);
    mk = Int32List(n);
    sol = Int32List(n);
    phase = Int32List(n)..fillRange(0, n, -1);
    phaseC = Int32List(m)..fillRange(0, m, -1);
    degree = Int32List(m);
    for (final ls in rowLetters) {
      for (final l in ls) {
        degree[l]++;
      }
    }
    _stack.add(_St(n, m));
    _plan();
  }

  final int rows, n, m, other;
  late final Int32List gl, copies, before, greens, hits;
  final rowLetters = <Int32List>[];
  final rowCopies = <Int32List>[];
  late final Int32List sz, val, cnt, mk, sol, phase, phaseC, degree;
  late final Int32List _act = Int32List(m);
  late final Int32List weight = Int32List(rows);
  late final Uint8List _asked = Uint8List(rows * n);
  int _na = 0;
  final _stack = <_St>[];
  int _left = 0;
  var _checks = const <int>[];

  _St _st(int d) {
    while (_stack.length <= d) {
      _stack.add(_St(n, m));
    }
    return _stack[d];
  }

  void begin(int budget) {
    _left = budget;
    _budget = budget;
  }

  int _budget = 0;

  /// The steps taken since [begin].
  int get taken => _budget - _left;

  /// A state with nothing known.
  _St fresh() {
    final s = _St(n, m);
    s.dom.fillRange(0, n * m, 1);
    s.cmax.fillRange(0, m, n);
    return s;
  }

  /// The colours of row [r] for the secret [w], into [mk] (a [Mark] index).
  void marks(int r, Int32List w) {
    cnt.fillRange(0, m, 0);
    for (var p = 0; p < n; p++) {
      cnt[w[p]]++;
    }
    for (var p = 0; p < n; p++) {
      final l = gl[r * n + p];
      if (w[p] == l) {
        mk[p] = 0;
        cnt[l]--;
      } else {
        mk[p] = -1;
      }
    }
    for (var p = 0; p < n; p++) {
      if (mk[p] == 0) continue;
      final l = gl[r * n + p];
      if (cnt[l] > 0) {
        mk[p] = 1;
        cnt[l]--;
      } else {
        mk[p] = 2;
      }
    }
  }

  /// Narrows [s] to what follows from it, to a fixed point. False when
  /// nothing fits. On true, [sz] and [val] are the size of each place's
  /// domain and its letter when it has one.
  bool _propagate(_St s, [List<int> checks = const []]) {
    final dom = s.dom, cmin = s.cmin, cmax = s.cmax;
    final act = _act, na = _na;
    while (true) {
      for (var p = 0; p < n; p++) {
        var c = 0, v = -1;
        final o = p * m;
        for (var a = 0; a < na; a++) {
          final l = act[a];
          if (dom[o + l] != 0) {
            c++;
            v = l;
          }
        }
        if (c == 0) return false;
        sz[p] = c;
        val[p] = c == 1 ? v : -1;
      }
      var changed = false;
      var sumL = 0, sumH = 0;
      for (var a = 0; a < na; a++) {
        final l = act[a];
        var fixed = 0, poss = 0;
        for (var p = 0; p < n; p++) {
          if (dom[p * m + l] != 0) {
            poss++;
            if (sz[p] == 1) fixed++;
          }
        }
        final lo = fixed > cmin[l] ? fixed : cmin[l];
        final hi = poss < cmax[l] ? poss : cmax[l];
        if (lo > hi) return false;
        cmin[l] = lo;
        cmax[l] = hi;
        if (hi == fixed && poss > fixed) {
          for (var p = 0; p < n; p++) {
            if (sz[p] != 1) dom[p * m + l] = 0;
          }
          changed = true;
        } else if (lo == poss && fixed < poss) {
          for (var p = 0; p < n; p++) {
            if (dom[p * m + l] != 0 && sz[p] != 1) _fix(dom, p, l);
          }
          changed = true;
        }
        sumL += lo;
        sumH += hi;
      }
      if (changed) continue;
      if (sumL > n || sumH < n) return false;
      for (var a = 0; a < na; a++) {
        final l = act[a];
        final h = n - (sumL - cmin[l]);
        if (h < cmax[l]) {
          cmax[l] = h;
          changed = true;
        }
        final lo = n - (sumH - cmax[l]);
        if (lo > cmin[l]) {
          cmin[l] = lo;
          changed = true;
        }
      }
      if (changed) continue;
      // from here on a place narrowed is not counted again at once: [sz] is
      // then too big for it, which only makes what follows find less
      for (var r = 0; r < rows; r++) {
        final o = r * n;
        var gmin = 0, gmax = 0, ymin = 0, ymax = 0;
        // the yellows: a tile of a letter the guess has once is yellow iff the
        // letter is in the word and not there (the copies of a doubled letter
        // are only counted as possible ones, which keeps the bounds true)
        for (var p = 0; p < n; p++) {
          final l = gl[o + p];
          final here = dom[p * m + l] != 0;
          final fixed = here && sz[p] == 1;
          if (here) {
            gmax++;
            if (fixed) gmin++;
          }
          if (copies[o + p] == 1) {
            if (cmax[l] >= 1 && !fixed) ymax++;
            if (!here && cmin[l] >= 1) ymin++;
          } else {
            // a copy of a doubled letter: what is asked of it is known
            final asked = _asked[o + p];
            if (asked == 1) {
              ymin++;
              ymax++;
            } else if (asked == 0 && cmax[l] >= 1 && !fixed) {
              ymax++;
            }
          }
        }
        final g = greens[r];
        if (g < gmin || g > gmax) {
          weight[r]++;
          return false;
        }
        final y = hits[r] - g;
        if (y < ymin || y > ymax) {
          weight[r]++;
          return false;
        }
        if (gmax == g && gmin < g) {
          for (var p = 0; p < n; p++) {
            final l = gl[o + p];
            if (dom[p * m + l] != 0 && sz[p] != 1) _fix(dom, p, l);
          }
          changed = true;
        } else if (gmin == g && gmax > g) {
          for (var p = 0; p < n; p++) {
            if (sz[p] != 1) dom[p * m + gl[o + p]] = 0;
          }
          changed = true;
        }
        if (ymin == y && ymax > y) {
          // no other tile is yellow: its letter is out, or it is in place
          for (var p = 0; p < n; p++) {
            final l = gl[o + p];
            if (copies[o + p] != 1 || cmax[l] < 1) continue;
            final here = dom[p * m + l] != 0;
            if (!here) {
              if (cmin[l] < 1) {
                cmax[l] = 0;
                changed = true;
              }
            } else if (sz[p] != 1 && cmin[l] >= 1) {
              _fix(dom, p, l);
              changed = true;
            }
          }
        } else if (ymax == y && ymin < y) {
          // every tile that can be yellow is
          for (var p = 0; p < n; p++) {
            final l = gl[o + p];
            if (copies[o + p] != 1 || cmax[l] < 1) continue;
            final here = dom[p * m + l] != 0;
            if (here && sz[p] == 1) continue;
            if (cmin[l] < 1) {
              cmin[l] = 1;
              changed = true;
            }
            if (here) {
              dom[p * m + l] = 0;
              changed = true;
            }
          }
        }
        final ls = rowLetters[r], ks = rowCopies[r];
        var tmin = 0, tmax = 0;
        for (var j = 0; j < ls.length; j++) {
          final k = ks[j], l = ls[j];
          tmin += cmin[l] < k ? cmin[l] : k;
          tmax += cmax[l] < k ? cmax[l] : k;
        }
        final t = hits[r];
        if (t < tmin || t > tmax) {
          weight[r]++;
          return false;
        }
        if (tmin == tmax) continue;
        for (var j = 0; j < ls.length; j++) {
          final k = ks[j], l = ls[j];
          final a = t - (tmax - (cmax[l] < k ? cmax[l] : k));
          if (a > cmin[l]) {
            cmin[l] = a;
            changed = true;
          }
          final b = t - (tmin - (cmin[l] < k ? cmin[l] : k));
          if (b < k && b < cmax[l]) {
            cmax[l] = b;
            changed = true;
          }
          if (cmin[l] > cmax[l]) {
            weight[r]++;
            return false;
          }
        }
      }
      // a copy of a doubled letter asked to be yellow (grey): the word has
      // more copies than (at most as many as) the copies before it and the
      // green ones after it
      for (final c in checks) {
        final t = c >> 2;
        final l = gl[t];
        final o = t - t % n;
        var gaMin = 0, gaMax = 0;
        for (var p = t % n + 1; p < n; p++) {
          if (gl[o + p] != l || dom[p * m + l] == 0) continue;
          gaMax++;
          if (sz[p] == 1) gaMin++;
        }
        if (c & 3 == 1) {
          final need = before[t] + 1 + gaMin;
          if (cmin[l] < need) {
            cmin[l] = need;
            changed = true;
          }
        } else {
          final cap = before[t] + gaMax;
          if (cmax[l] > cap) {
            cmax[l] = cap;
            changed = true;
          }
        }
        if (cmin[l] > cmax[l]) return false;
      }
      if (!changed) return true;
    }
  }

  /// Leaves place [p] the letter [l] only.
  void _fix(Uint8List dom, int p, int l) {
    final o = p * m;
    for (var x = 0; x < m; x++) {
      dom[o + x] = x == l ? 1 : 0;
    }
    sz[p] = 1;
  }

  /// The letters the search goes through: all of them, or with [s] those it
  /// has not ruled out.
  void _active([_St? s]) {
    _na = 0;
    for (var l = 0; l < m; l++) {
      if (s == null || s.cmax[l] > 0) {
        _act[_na++] = l;
      } else {
        for (var p = 0; p < n; p++) {
          s.dom[p * m + l] = 0;
        }
      }
    }
  }

  /// Narrows a state that is not being searched.
  bool _narrow(_St s) {
    _asked.fillRange(0, rows * n, 0);
    _active();
    return _propagate(s);
  }

  /// Asserts on [s] that tile [i] of row [r] has [colour] (a [Mark] index).
  /// What the state cannot hold (the copies of a doubled letter) goes to
  /// [checks], to be looked at on each secret found.
  void _assert(_St s, int r, int i, int colour, List<int> checks) {
    final t = r * n + i;
    final l = gl[t];
    if (colour == 0) {
      final o = i * m;
      for (var x = 0; x < m; x++) {
        if (x != l) s.dom[o + x] = 0;
      }
      return;
    }
    s.dom[i * m + l] = 0;
    final k = copies[t];
    if (colour == 1) {
      if (s.cmin[l] < before[t] + 1) s.cmin[l] = before[t] + 1;
    } else {
      if (s.cmax[l] > k - 1) s.cmax[l] = k - 1;
    }
    if (k > 1) checks.add(t * 4 + colour);
  }

  /// A secret that fits the state at the bottom of the stack and [checks],
  /// in [sol], or false.
  bool _search(List<int> checks) {
    _checks = checks;
    _asked.fillRange(0, rows * n, 0);
    for (final c in checks) {
      _asked[c >> 2] = c & 3;
    }
    final top = _stack[0];
    _active(top);
    if (!_propagate(top, checks)) return false;
    _root(top);
    return _dfs(0);
  }

  // ---- the copies alone ----
  //
  // The counts of right letters of the rows are about how many copies of
  // each letter the word has, whatever the places. That smaller problem is
  // solved on its own, letter by letter in a fixed order, remembering what
  // was found of each state (the right letters each row still lacks, and the
  // places left): the search over the places never enters a choice of copies
  // that the counts alone refuse.

  /// The letters in the order their copies are chosen: row by row.
  late final Int32List order;
  late final List<Int32List> _rowsOf, _copiesIn;
  late final Int32List _rlo = Int32List(m), _rhi = Int32List(m);
  late final Int32List _sufMin, _sufMax, _sufLo, _sufHi;
  late final Int32List _res = Int32List(rows);
  final _bad = <int>{};
  final _good = <int>{};
  int _small = 0;

  /// Whether the states can be told apart by one number (see [_key]).
  /// A row is worked tile by tile before the copies when this few of its
  /// tiles can still be green.
  static const tileFirst = 3;
  bool get _relaxed => rows <= 14 && n <= 8 && order.length < 32;

  void _plan() {
    final placed = Uint8List(m);
    final out = <int>[];
    final done = Uint8List(rows);
    while (true) {
      var pick = -1, fewest = 1 << 20;
      for (var r = 0; r < rows; r++) {
        if (done[r] != 0) continue;
        var open = 0;
        for (final l in rowLetters[r]) {
          if (placed[l] == 0) open++;
        }
        if (open < fewest) {
          fewest = open;
          pick = r;
        }
      }
      if (pick < 0) break;
      done[pick] = 1;
      final ls = [
        for (final l in rowLetters[pick])
          if (placed[l] == 0) l,
      ]..sort((a, b) => degree[b] - degree[a]);
      for (final l in ls) {
        placed[l] = 1;
        out.add(l);
      }
    }
    order = Int32List.fromList(out);
    _rowsOf = [for (var l = 0; l < m; l++) Int32List(degree[l])];
    _copiesIn = [for (var l = 0; l < m; l++) Int32List(degree[l])];
    final at = Int32List(m);
    for (var r = 0; r < rows; r++) {
      final ls = rowLetters[r], ks = rowCopies[r];
      for (var j = 0; j < ls.length; j++) {
        final l = ls[j];
        _rowsOf[l][at[l]] = r;
        _copiesIn[l][at[l]++] = ks[j];
      }
    }
    final size = order.length + 1;
    _sufMin = Int32List(size * rows);
    _sufMax = Int32List(size * rows);
    _sufLo = Int32List(size);
    _sufHi = Int32List(size);
  }

  /// Takes the bounds of the copies at the top of a search, for [_fits].
  void _root(_St top) {
    _bad.clear();
    _good.clear();
    final count = order.length;
    for (var j = count - 1; j >= 0; j--) {
      final l = order[j];
      final lo = top.cmin[l], hi = top.cmax[l];
      _rlo[l] = lo;
      _rhi[l] = hi;
      _sufLo[j] = _sufLo[j + 1] + lo;
      _sufHi[j] = _sufHi[j + 1] + hi;
      final o = j * rows, o1 = o + rows;
      for (var r = 0; r < rows; r++) {
        _sufMin[o + r] = _sufMin[o1 + r];
        _sufMax[o + r] = _sufMax[o1 + r];
      }
      final rs = _rowsOf[l], ks = _copiesIn[l];
      for (var x = 0; x < rs.length; x++) {
        final k = ks[x];
        _sufMin[o + rs[x]] += lo < k ? lo : k;
        _sufMax[o + rs[x]] += hi < k ? hi : k;
      }
    }
  }

  /// Whether the letters from the [j]th on can give every row the right
  /// letters it still lacks ([_res]) with [slots] places left.
  bool _fits(int j, int slots) {
    final o = j * rows;
    for (var r = 0; r < rows; r++) {
      final x = _res[r];
      if (x < _sufMin[o + r] || x > _sufMax[o + r]) return false;
    }
    if (slots < _sufLo[j]) return false;
    if (other < 0 && slots > _sufHi[j]) return false;
    if (j == order.length) return true;
    // one number for the state: the rows in two halves, base 9
    var k1 = 0, k2 = 0;
    for (var r = 0; r < rows; r++) {
      if (r < 7) {
        k1 = k1 * 9 + _res[r];
      } else {
        k2 = k2 * 9 + _res[r];
      }
    }
    final key = ((k1 * 32 + j) * 9 + slots) * 4782969 + k2;
    if (_bad.contains(key)) return false;
    if (_good.contains(key)) return true;
    if (++_small >= 8) {
      _small = 0;
      if (--_left < 0) throw const _OverBudget();
    }
    final l = order[j];
    final rs = _rowsOf[l], ks = _copiesIn[l];
    final hi = _rhi[l] < slots ? _rhi[l] : slots;
    var ok = false;
    for (var v = _rlo[l]; v <= hi && !ok; v++) {
      for (var x = 0; x < rs.length; x++) {
        _res[rs[x]] -= v < ks[x] ? v : ks[x];
      }
      ok = _fits(j + 1, slots - v);
      for (var x = 0; x < rs.length; x++) {
        _res[rs[x]] += v < ks[x] ? v : ks[x];
      }
    }
    (ok ? _good : _bad).add(key);
    return ok;
  }

  bool _dfs(int d) {
    if (--_left < 0) throw const _OverBudget();
    final s = _st(d);
    if (!_propagate(s, _checks)) return false;
    // the copies of each letter first, in their order
    var cl = -1;
    final count = order.length;
    var slots = n;
    for (var r = 0; r < rows; r++) {
      _res[r] = hits[r];
    }
    for (var j = 0; j < count; j++) {
      final l = order[j];
      final v = s.cmin[l];
      if (v != s.cmax[l]) {
        cl = l;
        if (!_relaxed) break;
        if (!_fits(j, slots)) return false;
        break;
      }
      slots -= v;
      final rs = _rowsOf[l], ks = _copiesIn[l];
      for (var x = 0; x < rs.length; x++) {
        _res[rs[x]] -= v < ks[x] ? v : ks[x];
      }
    }
    // a row with few tiles left that can be green: one of them, green or not
    var tr = -1, tu = tileFirst + 1, tneed = 0;
    for (var r = 0; r < rows; r++) {
      final o = r * n;
      var u = 0, fixed = 0;
      for (var q = 0; q < n; q++) {
        if (s.dom[q * m + gl[o + q]] == 0) continue;
        if (sz[q] == 1) {
          fixed++;
        } else {
          u++;
        }
      }
      if (u > 0 && (u < tu || (cl < 0 && tr < 0))) {
        tu = u;
        tr = r;
        tneed = greens[r] - fixed;
      }
    }
    if (tr >= 0) {
      final o = tr * n;
      var q = 0;
      while (s.dom[q * m + gl[o + q]] == 0 || sz[q] == 1) {
        q++;
      }
      final l = gl[o + q];
      final next = _st(d + 1);
      final green = phase[q] >= 0 ? phase[q] == l : tneed * 2 >= tu;
      for (var side = 0; side < 2; side++) {
        next.set(s);
        if ((side == 0) == green) {
          final x = q * m;
          for (var v = 0; v < m; v++) {
            next.dom[x + v] = v == l ? 1 : 0;
          }
        } else {
          next.dom[q * m + l] = 0;
        }
        if (_dfs(d + 1)) return true;
      }
      return false;
    }
    if (cl >= 0) {
      final next = _st(d + 1);
      final lo = s.cmin[cl], hi = s.cmax[cl];
      final first = phaseC[cl];
      if (first >= lo && first <= hi) {
        next.set(s);
        next.cmin[cl] = first;
        next.cmax[cl] = first;
        if (_dfs(d + 1)) return true;
      }
      for (var v = lo; v <= hi; v++) {
        if (v == first) continue;
        next.set(s);
        next.cmin[cl] = v;
        next.cmax[cl] = v;
        if (_dfs(d + 1)) return true;
      }
      return false;
    }
    var best = 1 << 20;
    var p = -1;
    for (var q = 0; q < n; q++) {
      if (sz[q] > 1 && sz[q] < best) {
        best = sz[q];
        p = q;
      }
    }
    if (p < 0) {
      for (final c in _checks) {
        final t = c >> 2;
        marks(t ~/ n, val);
        if (mk[t % n] != (c & 3)) return false;
      }
      sol.setAll(0, val);
      phase.setAll(0, val);
      phaseC.fillRange(0, m, 0);
      for (var q = 0; q < n; q++) {
        phaseC[val[q]]++;
      }
      return true;
    }
    final next = _st(d + 1);
    final o = p * m;
    final first = phase[p];
    if (first >= 0 && s.dom[o + first] != 0) {
      next.set(s);
      for (var x = 0; x < m; x++) {
        next.dom[o + x] = x == first ? 1 : 0;
      }
      if (_dfs(d + 1)) return true;
    }
    for (var l = 0; l < m; l++) {
      if (l == first || s.dom[o + l] == 0) continue;
      next.set(s);
      for (var x = 0; x < m; x++) {
        next.dom[o + x] = x == l ? 1 : 0;
      }
      if (_dfs(d + 1)) return true;
    }
    return false;
  }

  /// Works out every forced tile and settled letter into [f], narrowing
  /// [base] by each fact proved. False when no secret fits the counts.
  bool settle(_St base, _Found f) {
    final top = _stack[0];
    if (!_narrow(base)) return false;
    top.set(base);
    if (!_search(const [])) return false;
    f.consistent = true;
    f.record(sol);
    // the letters
    for (var l = 0; l < m; l++) {
      if (f.outSeen[l] == 0) {
        if (base.cmin[l] < 1) {
          top.set(base);
          top.cmax[l] = 0;
          if (_search(const [])) {
            f.record(sol);
          } else {
            base.cmin[l] = 1;
            _narrow(base);
          }
        }
        if (f.outSeen[l] == 0) f.isIn[l] = 1;
      }
      if (f.inSeen[l] == 0) {
        if (base.cmax[l] > 0) {
          top.set(base);
          top.cmin[l] = 1;
          if (_search(const [])) {
            f.record(sol);
          } else {
            base.cmax[l] = 0;
            _narrow(base);
          }
        }
        if (f.inSeen[l] == 0) f.isOut[l] = 1;
      }
    }
    // the tiles: a colour not seen yet is asked for, until two are seen (the
    // tile is open) or the two others are proved impossible (it is forced)
    final no = <int>{};
    final checks = <int>[];
    for (var r = 0; r < rows; r++) {
      for (var i = 0; i < n; i++) {
        final t = r * n + i;
        final l = gl[t];
        final single = copies[t] == 1;
        for (var c = 0; c < 3; c++) {
          final seen = f.seen[t];
          if (seen & (seen - 1) != 0) break;
          if (seen & (1 << c) != 0) continue;
          // what is the same for every row is asked once
          final key = c == 0
              ? (i * m + l) * 4
              : !single
              ? -1 - (t * 4 + c)
              : c == 1
              ? (i * m + l) * 4 + 1
              : l * 4 + 2;
          if (no.contains(key)) continue;
          final plain = c == 0
              ? base.dom[i * m + l] == 0
              : (base.dom[i * m + l] != 0 && _single(base, i)) ||
                    (single && c == 1 && base.cmax[l] == 0) ||
                    (single && c == 2 && base.cmin[l] > 0);
          if (!plain) {
            top.set(base);
            checks.clear();
            _assert(top, r, i, c, checks);
            if (_search(checks)) {
              f.record(sol);
              continue;
            }
            if (c == 0) {
              base.dom[i * m + l] = 0;
              _narrow(base);
            }
          }
          no.add(key);
        }
        final seen = f.seen[t];
        if (seen & (seen - 1) == 0) {
          f.forced[t] = Mark.values[seen == 1 ? 0 : (seen == 2 ? 1 : 2)];
          if (seen == 1 && !_single(base, i)) {
            final o = i * m;
            for (var x = 0; x < m; x++) {
              base.dom[o + x] = x == l ? 1 : 0;
            }
            _narrow(base);
          }
        }
      }
    }
    _narrow(base);
    return true;
  }

  bool _single(_St s, int p) {
    var c = 0;
    final o = p * m;
    for (var l = 0; l < m; l++) {
      if (s.dom[o + l] != 0) c++;
    }
    return c == 1;
  }

  // ---- the pencil ----

  /// Marks in [out] the tiles of [pencil] that take part in a minimal
  /// conflict, given the counts ([base], as [settle] left it).
  void conflicts(
    _St base,
    List<List<Mark?>> pencil,
    List<List<bool>> out,
    int budget, [
    List<List<List<int>>>? found,
  ]) {
    begin(budget);
    // tiles that say the same thing of the secret are one atom
    final index = <int, int>{};
    final atoms = <int>[]; // tile * 4 + colour of one tile that says it
    final tiles = <List<int>>[];
    for (var r = 0; r < rows; r++) {
      for (var i = 0; i < n; i++) {
        final mark = pencil[r][i];
        if (mark == null) continue;
        final c = mark.index;
        final t = r * n + i;
        final l = gl[t];
        final key = c == 0
            ? (i * m + l) * 4
            : copies[t] > 1
            ? -1 - (t * 4 + c)
            : c == 1
            ? (i * m + l) * 4 + 1
            : l * 4 + 2;
        final a = index.putIfAbsent(key, () {
          atoms.add(t * 4 + c);
          tiles.add([]);
          return atoms.length - 1;
        });
        tiles[a].add(t);
      }
    }
    final k = atoms.length;
    final sat = <Uint8List>[];
    final unsat = <Uint8List>[];
    final checks = <int>[];
    final top = _stack[0];

    bool holds(Uint8List set) {
      // looking through what is known is a step too
      _left -= 1 + (sat.length + unsat.length) ~/ 16;
      if (_left < 0) throw const _OverBudget();
      for (final s in sat) {
        var inside = true;
        for (var a = 0; a < k && inside; a++) {
          inside = set[a] == 0 || s[a] != 0;
        }
        if (inside) return true;
      }
      for (final u in unsat) {
        var covers = true;
        for (var a = 0; a < k && covers; a++) {
          covers = u[a] == 0 || set[a] != 0;
        }
        if (covers) return false;
      }
      top.set(base);
      checks.clear();
      for (var a = 0; a < k; a++) {
        if (set[a] != 0) {
          final t = atoms[a] >> 2;
          _assert(top, t ~/ n, t % n, atoms[a] & 3, checks);
        }
      }
      if (!_search(checks)) {
        unsat.add(Uint8List.fromList(set));
        return false;
      }
      // every atom the secret found agrees with holds along with these
      final w = Int32List.fromList(sol);
      final agree = Uint8List(k);
      for (var a = 0; a < k; a++) {
        final t = atoms[a] >> 2;
        marks(t ~/ n, w);
        agree[a] = mk[t % n] == (atoms[a] & 3) ? 1 : 0;
      }
      sat.add(agree);
      return true;
    }

    final dotted = Uint8List(k);
    final set = Uint8List(k)..fillRange(0, k, 1);
    // most often the pencil can be true as it is: nothing to dot
    if (holds(set)) return;
    // a colour that cannot be true on its own is a conflict of one
    final live = <int>[];
    for (var a = 0; a < k; a++) {
      set.fillRange(0, k, 0);
      set[a] = 1;
      if (holds(set)) {
        live.add(a);
      } else {
        dotted[a] = 1;
        found?.add([tiles[a]]);
        for (final t in tiles[a]) {
          out[t ~/ n][t % n] = true;
        }
      }
    }
    set.fillRange(0, k, 0);
    for (final a in live) {
      set[a] = 1;
    }
    if (!holds(set)) {
      // every minimal conflict, by the duality of minimal conflicts and
      // minimal mends (the atoms to rub out for the rest to hold): a mend
      // hits every conflict, so a smallest set that hits the conflicts known
      // and is no mend known is tried; the rest holds without it (it is a new
      // mend) or does not (the rest is narrowed to a new conflict). When
      // every such set has a known mend inside it, every conflict is known
      final conflicts = <List<int>>[];
      final mends = <Uint8List>[];
      final probe = Uint8List(k);

      bool holdsOf(List<int> atoms) {
        probe.fillRange(0, k, 0);
        for (final a in atoms) {
          probe[a] = 1;
        }
        return holds(probe);
      }

      // the fewest atoms of [c] that cannot hold along with [b]
      List<int> narrow(List<int> b, bool grown, List<int> c) {
        if (grown && !holdsOf(b)) return const [];
        if (c.length == 1) return c;
        final h = c.length >> 1;
        final c1 = c.sublist(0, h), c2 = c.sublist(h);
        final d2 = narrow([...b, ...c1], true, c2);
        final d1 = narrow([...b, ...d2], d2.isNotEmpty, c1);
        return [...d1, ...d2];
      }

      final hit = Uint8List(k);
      // a set that hits every conflict known, each of its atoms alone in
      // hitting one of them, with no known mend inside it: into [hit]
      bool next(int from) {
        if (--_left < 0) throw const _OverBudget();
        for (var i = from; i < conflicts.length; i++) {
          if (conflicts[i].any((a) => hit[a] != 0)) continue;
          for (final a in conflicts[i]) {
            hit[a] = 1;
            if (next(i + 1)) return true;
            hit[a] = 0;
          }
          return false;
        }
        for (var a = 0; a < k; a++) {
          if (hit[a] == 0) continue;
          var needed = false;
          for (final c in conflicts) {
            if (!c.contains(a)) continue;
            needed = !c.any((x) => x != a && hit[x] != 0);
            if (needed) break;
          }
          if (!needed) return false;
        }
        for (final mend in mends) {
          var inside = true;
          for (var a = 0; a < k && inside; a++) {
            inside = mend[a] == 0 || hit[a] != 0;
          }
          if (inside) return false;
        }
        return true;
      }

      while (true) {
        hit.fillRange(0, k, 0);
        if (!next(0)) break;
        final rest = [
          for (final a in live)
            if (hit[a] == 0) a,
        ];
        if (holdsOf(rest)) {
          mends.add(Uint8List.fromList(hit));
        } else {
          final c = narrow(const [], false, rest);
          conflicts.add(c);
          found?.add([for (final a in c) tiles[a]]);
          final core = Uint8List(k);
          for (final a in c) {
            core[a] = 1;
            dotted[a] = 1;
          }
          unsat.add(core);
        }
      }
    }
    for (var a = 0; a < k; a++) {
      if (dotted[a] == 0) continue;
      for (final t in tiles[a]) {
        out[t ~/ n][t % n] = true;
      }
    }
  }
}
