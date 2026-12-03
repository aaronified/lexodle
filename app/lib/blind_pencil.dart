import 'package:flutter/foundation.dart' show visibleForTesting;

import 'blind_logic.dart';
import 'logic.dart' show Mark;

export 'blind_logic.dart' show BlindFacts, BlindLevel, BlindLogic, BlindRow;

/// The colours a player of a blind game pencils on the tiles of the guesses.
/// The player is free to pencil anything: only what the counts settle
/// outright is coloured for them (a dotted tile they cannot change, see
/// [BlindFacts]), and the tiles whose colours cannot be true together carry
/// red dots (see [wrong]). What a colour says of the word, and which colours
/// conflict, is the business of `blind_logic.dart`; here is where they are
/// kept, and how a colour on one tile shows on the others.
///
/// How the colours are kept (and saved):
///
///  * green, by letter and place: the word has that letter there, so every
///    tile of the letter at that place is green, in every row;
///  * yellow of a letter its guess has once, by letter and place: the letter
///    is in the word and not there, which is so in every row that has the
///    letter once;
///  * grey of a letter its guess has once, by letter: the letter is not in
///    the word, at any place of any such row;
///  * yellow and grey of a copy of a letter its guess has twice or more, by
///    row and place (`e#7` is the e of row 7, `e#7@3` its copy at place 3):
///    a copy is yellow or grey by how many copies that guess has, which says
///    nothing of another row.
class BlindPencil {
  BlindPencil(this.length);

  final int length;
  final green = <String, Set<int>>{};
  final yellow = <String, Set<int>>{};
  final grey = <String>{};

  /// Counts the changes, so that the red dots are worked out once for each.
  int _rev = 0;
  BlindFacts? _dotsOf;
  int _dotsRev = -1;
  List<List<bool>> _dots = const [];

  void clear() {
    green.clear();
    yellow.clear();
    grey.clear();
    _rev++;
  }

  Map<String, dynamic> toJson() => {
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
        if (m == Mark.absent && keyOf(word, r, i) != ch) continue;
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
    final ch = word[p];
    final key = keyOf(word, row, p);
    // the green of the letter at this place, under whatever key
    for (final k in green.keys.toList()) {
      if (_letterOf(k) != ch) continue;
      green[k]!.remove(p);
      if (green[k]!.isEmpty) green.remove(k);
    }
    void unyellow(String k) {
      final ys = yellow[k];
      if (ys == null) return;
      ys.remove(p);
      if (ys.isEmpty) yellow.remove(k);
    }

    unyellow(key);
    if (key != ch) {
      // one grey for all the copies of the row (an older save): each copy
      // that showed it keeps its own
      if (grey.remove(key)) {
        for (var j = 0; j < word.length; j++) {
          if (j == p || word[j] != ch) continue;
          if (_greenAt(ch, j) || (yellow[key]?.contains(j) ?? false)) continue;
          grey.add('$key@$j');
        }
      }
      grey.remove('$key@$p');
    } else if (m != Mark.absent) {
      grey.remove(ch);
    }
    switch (m) {
      case null:
        break;
      case Mark.correct:
        // the letter is there: no tile of it at this place is yellow or grey
        for (final k in yellow.keys.toList()) {
          if (_letterOf(k) == ch) unyellow(k);
        }
        grey.removeWhere(
          (g) => g.endsWith('@$p') && _letterOf(g) == ch && g.contains('#'),
        );
        (green[ch] ??= {}).add(p);
      case Mark.present:
        (yellow[key] ??= {}).add(p);
      case Mark.absent:
        grey.add(key == ch ? ch : '$key@$p');
    }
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
    if (facts.tile(row, i) != null) return 'ruled out by the counts';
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
