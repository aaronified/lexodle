import 'package:flutter/foundation.dart' show visibleForTesting;

import 'blind_logic.dart';
import 'l10n/tr.dart';
import 'logic.dart' show Mark;

export 'blind_logic.dart' show BlindFacts, BlindLevel, BlindLogic, BlindRow;

/// The colours a player of a blind game pencils on the tiles of the guesses.
/// The player is free to pencil anything, tile by tile: a colour set on one
/// tile never changes another. Only what the counts settle outright is
/// coloured for them (a dotted tile they cannot change, see [BlindFacts]), and
/// the tiles whose colours cannot be true together carry red dots (see
/// [wrong]): that is how a mismatch between tiles is told. What a colour says
/// of the word, and which colours conflict, is the business of
/// `blind_logic.dart`; here is where they are kept.
///
/// A game saved by an older version coloured by letter and place (a green was
/// on every tile of the letter at that place, a grey on every tile of the
/// letter); those colours are read back as they were, under the tiles' own,
/// which a tap replaces.
class BlindPencil {
  BlindPencil(this.length);

  final int length;

  /// The player's own colours, by tile (`row:place`); a tile cleared on
  /// purpose is kept as null, so that a colour an older save left under it
  /// does not come back.
  final _tiles = <String, Mark?>{};

  // what an older save coloured by letter and place (see above)
  final green = <String, Set<int>>{};
  final yellow = <String, Set<int>>{};
  final grey = <String>{};

  /// Counts the changes, so that the red dots are worked out once for each.
  int _rev = 0;
  BlindFacts? _dotsOf;
  int _dotsRev = -1;
  List<List<bool>> _dots = const [];

  void clear() {
    _tiles.clear();
    green.clear();
    yellow.clear();
    grey.clear();
    _rev++;
  }

  Map<String, dynamic> toJson() => {
    't': {
      for (final e in _tiles.entries)
        e.key: e.value == null ? -1 : e.value!.index,
    },
    'g': {for (final e in green.entries) e.key: e.value.toList()},
    'y': {for (final e in yellow.entries) e.key: e.value.toList()},
    'x': grey.toList(),
  };

  /// Puts the colours back as [toJson] left them. A game saved by an older
  /// version reads the same: it kept the green of a copy of a doubled letter
  /// under its row (`e#7`), which is read as the green of the letter at that
  /// place, and one grey for all the copies of a row (`e#7` among the greys),
  /// which is read as grey on each copy not otherwise coloured.
  void restore(Map<String, dynamic> j) {
    clear();
    for (final e in (j['t'] as Map? ?? {}).entries) {
      final v = e.value as int;
      _tiles[e.key as String] = v < 0 ? null : Mark.values[v];
    }
    for (final e in (j['g'] as Map? ?? {}).entries) {
      green[e.key as String] = {for (final i in e.value) i as int};
    }
    for (final e in (j['y'] as Map? ?? {}).entries) {
      yellow[e.key as String] = {for (final i in e.value) i as int};
    }
    grey.addAll([for (final c in j['x'] ?? []) c as String]);
    _rev++;
  }

  /// The key the yellow and the grey of tile [p] of [word], the guess of row
  /// [row], are kept under: its letter, or for a letter the guess has twice or
  /// more the letter and the row, `e#7`.
  static String keyOf(String word, int row, int p) {
    final ch = word[p];
    return ch.allMatches(word).length > 1 ? '$ch#$row' : ch;
  }

  /// The letter a [key] of the pencil stands for.
  static String _letterOf(String key) {
    final i = key.indexOf('#');
    return i < 0 ? key : key.substring(0, i);
  }

  bool _greenAt(String ch, int p) {
    if (green[ch]?.contains(p) ?? false) return true;
    for (final e in green.entries) {
      if (e.value.contains(p) && _letterOf(e.key) == ch) return true;
    }
    return false;
  }

  /// The player's own colour on tile [i] of [word], the guess of row [row].
  Mark? own(String word, int row, int i) {
    final t = '$row:$i';
    if (_tiles.containsKey(t)) return _tiles[t];
    return _legacy(word, row, i);
  }

  /// The colour an older save left on a tile, by letter and place.
  Mark? _legacy(String word, int row, int i) {
    if (green.isEmpty && yellow.isEmpty && grey.isEmpty) return null;
    final ch = word[i];
    if (_greenAt(ch, i)) return Mark.correct;
    final key = keyOf(word, row, i);
    if (yellow[key]?.contains(i) ?? false) return Mark.present;
    if (key == ch) return grey.contains(ch) ? Mark.absent : null;
    return grey.contains('$key@$i') || grey.contains(key) ? Mark.absent : null;
  }

  /// The colour shown on tile [i] of [word], the guess of row [row]: what the
  /// counts settled, then the player's own.
  Mark? shown(BlindFacts facts, String word, int row, int i) =>
      facts.tile(row, i) ?? own(word, row, i);

  /// Whether tile [i] of row [row] carries a red dot: its colour is the
  /// player's, and it takes part in a conflict (a smallest set of pencilled
  /// colours that no word can give together with the counts).
  bool wrong(BlindFacts facts, int row, int i) {
    if (facts.tile(row, i) != null) return false;
    if (!identical(facts, _dotsOf) || _dotsRev != _rev) {
      _dotsOf = facts;
      _dotsRev = _rev;
      _dots = facts.dots([
        for (var r = 0; r < facts.rows.length; r++)
          [
            for (var p = 0; p < facts.rows[r].word.length; p++)
              own(facts.rows[r].word, r, p),
          ],
      ]);
    }
    return row < _dots.length && i < _dots[row].length && _dots[row][i];
  }

  BlindFacts? _seenOf;
  int _seenRev = -1;
  Map<String, Mark> _seen = const {};

  /// The colour the letter of tile [i] of [word] (the guess of row [row]) has
  /// somewhere else, for a tile with no colour of its own: the colour of its
  /// key (green before yellow before grey). Null when the tile is coloured, or
  /// the letter is coloured nowhere. It says nothing of the tile's own place.
  Mark? seen(BlindFacts facts, String word, int row, int i) {
    if (shown(facts, word, row, i) != null) return null;
    if (!identical(facts, _seenOf) || _seenRev != _rev) {
      _seenOf = facts;
      _seenRev = _rev;
      _seen = keyboard(facts);
    }
    return _seen[word[i]];
  }

  BlindFacts? _conflictsOf;
  int _conflictsRev = -1;
  List<List<List<(int, int)>>> _conflicts = const [];

  /// The pencilled tiles that tile [i] of row [row] cannot be true together
  /// with: the others of the smallest conflict it takes part in (one tile for
  /// each colour of it). Empty when its colour cannot be true on its own;
  /// null when it is in no conflict, or the search for them gave up.
  List<(int, int)>? conflict(BlindFacts facts, int row, int i) {
    if (!identical(facts, _conflictsOf) || _conflictsRev != _rev) {
      _conflictsOf = facts;
      _conflictsRev = _rev;
      _conflicts = facts.conflictsOf([
        for (var r = 0; r < facts.rows.length; r++)
          [
            for (var p = 0; p < facts.rows[r].word.length; p++)
              own(facts.rows[r].word, r, p),
          ],
      ]);
    }
    List<List<(int, int)>>? best;
    for (final c in _conflicts) {
      if (!c.any((a) => a.contains((row, i)))) continue;
      if (best == null || c.length < best.length) best = c;
    }
    if (best == null) return null;
    return [
      for (final a in best)
        if (!a.contains((row, i))) a.first,
    ];
  }

  /// The colour of each letter on the keyboard: what the tiles of the letter
  /// show (green before yellow before grey; a grey copy of a doubled letter
  /// says nothing of the letter), under what the counts settle of it: a
  /// letter that is out is grey, one that is in is never grey.
  Map<String, Mark> keyboard(BlindFacts facts) {
    final out = <String, Mark>{};
    for (var r = 0; r < facts.rows.length; r++) {
      final word = facts.rows[r].word;
      for (var i = 0; i < word.length; i++) {
        final ch = word[i];
        final m = shown(facts, word, r, i);
        if (m == null) continue;
        if (m == Mark.absent && keyOf(word, r, i) != ch) {
          // a grey copy of a doubled letter says nothing of the letter, unless
          // every copy of it in the guess is grey: then it is out
          var all = true;
          for (var j = 0; j < word.length; j++) {
            if (word[j] == ch && shown(facts, word, r, j) != Mark.absent) {
              all = false;
            }
          }
          if (!all) continue;
        }
        final old = out[ch];
        if (old == null || m.index < old.index) out[ch] = m;
      }
    }
    for (final e in facts.letters.entries) {
      if (e.value == Mark.absent) {
        out[e.key] = Mark.absent;
      } else if (out[e.key] == null || out[e.key] == Mark.absent) {
        out[e.key] = Mark.present;
      }
    }
    return out;
  }

  /// Pencils [m] on a tile whatever the counts say (tests of the red dots).
  @visibleForTesting
  void put(String word, int row, int i, Mark? m) => _set(word, row, i, m);

  void _set(String word, int row, int p, Mark? m) {
    _tiles['$row:$p'] = m;
    _rev++;
  }

  /// Clears the player's colours on the tiles of [word], the guess of row
  /// [row] (a swipe along it). What the counts settled is not the pencil's,
  /// so it stays.
  void clearRow(String word, int row) {
    for (var i = 0; i < word.length; i++) {
      _set(word, row, i, null);
    }
  }

  static const _cycle = <Mark?>[Mark.correct, Mark.present, Mark.absent, null];

  /// A tap on tile [i] of [word], the guess of row [row]: the next colour of
  /// green, yellow, grey, none, passing over a colour the row has no room for:
  /// with the greens (or the yellows) its counts give already coloured, the
  /// tile does not go green (or yellow) to be red at once. So in `calls` with
  /// 1 green and 2 yellow, once c is green and a and the first l are yellow,
  /// the second l goes straight to grey. Returns why the tile could not
  /// change, or null when it did. Nothing blocks a tap but a tile the counts
  /// settled.
  String? tap(BlindFacts facts, String word, int row, int i) {
    if (facts.tile(row, i) != null) return tr.reviewRuledOut;
    final now = own(word, row, i);
    var greens = 0, yellows = 0;
    for (var j = 0; j < word.length; j++) {
      if (j == i) continue;
      final m = shown(facts, word, row, j);
      if (m == Mark.correct) greens++;
      if (m == Mark.present) yellows++;
    }
    final counts = row < facts.rows.length ? facts.rows[row] : null;
    bool room(Mark? m) =>
        counts == null ||
        switch (m) {
          Mark.correct => greens < counts.green,
          Mark.present => yellows < counts.yellow,
          _ => true,
        };
    final from = _cycle.indexOf(now);
    for (var k = 1; k <= _cycle.length; k++) {
      final next = _cycle[(from + k) % _cycle.length];
      if (next == now) break;
      if (!room(next)) continue;
      _set(word, row, i, next);
      return null;
    }
    return null;
  }
}
