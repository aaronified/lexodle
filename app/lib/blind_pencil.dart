import 'logic.dart' show Mark;

/// A submitted blind guess with its counts: right and in place, right
/// elsewhere.
class BlindRow {
  const BlindRow(this.word, this.green, this.yellow);
  final String word;
  final int green;
  final int yellow;
}

/// The colours a player of a blind game pencils on letters. Green and yellow
/// belong to a letter at a position, grey to a letter. The player is free to
/// pencil anything: only what the counts settle outright is coloured for them
/// (a dotted tile they cannot change), and a row whose tiles are all coloured
/// but whose colours do not add up to its counts gets red dots.
class BlindPencil {
  BlindPencil(this.length);

  final int length;
  final green = <String, Set<int>>{};
  final yellow = <String, Set<int>>{};
  final grey = <String>{};

  void clear() {
    green.clear();
    yellow.clear();
    grey.clear();
  }

  Map<String, dynamic> toJson() => {
    'g': {for (final e in green.entries) e.key: e.value.toList()},
    'y': {for (final e in yellow.entries) e.key: e.value.toList()},
    'x': grey.toList(),
  };

  /// Puts the colours back as [toJson] left them.
  void restore(Map<String, dynamic> j) {
    clear();
    for (final e in (j['g'] as Map? ?? {}).entries) {
      green[e.key as String] = {for (final i in e.value) i as int};
    }
    for (final e in (j['y'] as Map? ?? {}).entries) {
      yellow[e.key as String] = {for (final i in e.value) i as int};
    }
    grey.addAll([for (final c in j['x'] ?? []) c as String]);
  }

  /// What the counts settle outright: a guess with no right letters rules all
  /// its letters out; one whose counts add up to the length has all its
  /// letters in the word, and every other letter of [letters] out.
  static Map<String, Mark> deduce(
    List<BlindRow> rows,
    Iterable<String> letters,
  ) {
    final d = <String, Mark>{};
    for (final r in rows) {
      final hit = r.green + r.yellow;
      if (hit == 0) {
        for (final ch in r.word.split('')) {
          d[ch] = Mark.absent;
        }
      } else if (hit == r.word.length) {
        for (final ch in letters) {
          d[ch] = r.word.contains(ch) ? Mark.present : Mark.absent;
        }
      }
    }
    // guesses that share no letter cannot count the same letter of the word
    // twice, so when the right letters of such guesses add up to the length,
    // every letter outside them is out (3 from one guess and 2 from another
    // that shares nothing with it, for a word of 5)
    final n = rows.length;
    if (n >= 2 && n <= 16) {
      final length = rows.first.word.length;
      final sets = [for (final r in rows) r.word.split('').toSet()];
      for (var m = 1; m < 1 << n; m++) {
        var sum = 0;
        final union = <String>{};
        var apart = true;
        for (var i = 0; i < n; i++) {
          if ((m >> i) & 1 == 0) continue;
          if (sets[i].any(union.contains)) {
            apart = false;
            break;
          }
          union.addAll(sets[i]);
          sum += rows[i].green + rows[i].yellow;
        }
        if (!apart || sum != length) continue;
        for (final ch in letters) {
          if (!union.contains(ch) && d[ch] != Mark.present) d[ch] = Mark.absent;
        }
      }
    }
    return d;
  }

  /// The tiles coloured for the player because the counts settle them: a letter
  /// ruled out is grey everywhere; a row whose letters are all right is green
  /// (none misplaced) or yellow (none in place). They carry a dot and cannot be changed.
  /// Keyed `ch@position`.
  Map<String, Mark> forcedTiles(List<BlindRow> rows, Map<String, Mark> d) {
    final out = <String, Mark>{};
    for (final r in rows) {
      final all = r.green + r.yellow == r.word.length;
      for (var i = 0; i < r.word.length; i++) {
        final ch = r.word[i];
        if (d[ch] == Mark.absent) {
          out['$ch@$i'] = Mark.absent;
        } else if (all && r.yellow == 0) {
          out['$ch@$i'] = Mark.correct;
        } else if (all && r.green == 0 && ch.allMatches(r.word).length == 1) {
          out['$ch@$i'] = Mark.present;
        }
      }
    }
    return out;
  }

  /// The key the colours of tile [p] of [word], the guess of row [row], are
  /// kept under: its letter, so that what is pencilled on a letter at a place
  /// holds in every row. A letter the guess has twice or more is kept apart,
  /// `e#7` for the e of row 7: its copies are not all right (the word has the
  /// letter once, say, and the other copy is grey), so what another row says
  /// of that letter at that place does not carry over to them.
  static String keyOf(String word, int row, int p) {
    final ch = word[p];
    return ch.allMatches(word).length > 1 ? '$ch#$row' : ch;
  }

  /// The letter a [key] of the pencil stands for.
  static String _letterOf(String key) {
    final i = key.indexOf('#');
    return i < 0 ? key : key.substring(0, i);
  }

  /// The colour shown on letter [ch] at position [p]: what the counts settled
  /// ([forced]), then the player's own, kept under [key] (see [keyOf]; the
  /// letter when null).
  Mark? shown(
    String ch,
    int p,
    Map<String, Mark> d, [
    Map<String, Mark> forced = const {},
    String? key,
  ]) {
    final k = key ?? ch;
    final f = forced['$ch@$p'];
    if (f != null) return f;
    if (d[ch] == Mark.absent) return Mark.absent;
    if (green[k]?.contains(p) ?? false) return Mark.correct;
    if (yellow[k]?.contains(p) ?? false) return Mark.present;
    if (grey.contains(k)) return Mark.absent;
    return null;
  }

  /// Whether the colours on the row [r] cannot match its counts: more greens
  /// or yellows than it has, or every tile coloured and the greens and yellows
  /// not equal to its counts. Its coloured tiles then carry red dots.
  bool mismatch(
    BlindRow r,
    Map<String, Mark> d, [
    Map<String, Mark> forced = const {},
    int? row,
  ]) {
    var g = 0, y = 0, set = 0;
    for (var i = 0; i < r.word.length; i++) {
      final m = shown(
        r.word[i],
        i,
        d,
        forced,
        row == null ? null : keyOf(r.word, row, i),
      );
      if (m == null) continue;
      set++;
      if (m == Mark.correct) g++;
      if (m == Mark.present) y++;
    }
    if (g > r.green || y > r.yellow) return true;
    return set == r.word.length && (g != r.green || y != r.yellow);
  }

  /// Whether the green on letter [ch] at place [p] cannot be: another letter is
  /// green at that place too (a place has one letter).
  bool _clash(String key, int p) {
    if (!(green[key]?.contains(p) ?? false)) return false;
    final ch = _letterOf(key);
    return green.entries.any(
      (e) => _letterOf(e.key) != ch && e.value.contains(p),
    );
  }

  /// Whether tile [i] of row [r] carries a red dot: not a tile the counts
  /// settled, and either coloured on a row whose colours cannot match its
  /// counts, or a green that clashes with another letter's green at its place.
  bool wrong(
    BlindRow r,
    int i,
    Map<String, Mark> d, [
    Map<String, Mark> forced = const {},
    int? row,
  ]) {
    final ch = r.word[i];
    if (forced.containsKey('$ch@$i')) return false;
    final key = row == null ? ch : keyOf(r.word, row, i);
    final m = shown(ch, i, d, forced, key);
    if (m == null) return false;
    return mismatch(r, d, forced, row) || (m == Mark.correct && _clash(key, i));
  }

  /// The colour of each letter on the keyboard: what the player pencilled and
  /// what the counts settled.
  Map<String, Mark> keyboard(
    Map<String, Mark> d, [
    Iterable<String> letters = const [],
  ]) {
    final out = <String, Mark>{};
    // a copy of a doubled letter marked green or yellow says the letter is in
    // the word; one marked grey only says it is one copy too many, which says
    // nothing of the letter
    for (final e in d.entries) {
      if (e.value == Mark.absent) out[e.key] = Mark.absent;
    }
    for (final k in green.keys) {
      final ch = _letterOf(k);
      if (d[ch] != Mark.absent) out[ch] = Mark.correct;
    }
    for (final k in yellow.keys) {
      final ch = _letterOf(k);
      if (d[ch] != Mark.absent && out[ch] != Mark.correct)
        out[ch] = Mark.present;
    }
    for (final e in d.entries) {
      if (e.value == Mark.present && out[e.key] == null) {
        out[e.key] = Mark.present;
      }
    }
    for (final k in grey) {
      if (!k.contains('#') && out[k] == null) out[k] = Mark.absent;
    }
    return out;
  }

  void _set(String ch, int p, Mark? m) {
    final gs = green[ch];
    if (gs != null) {
      gs.remove(p);
      if (gs.isEmpty) green.remove(ch);
    }
    final ys = yellow[ch];
    if (ys != null) {
      ys.remove(p);
      if (ys.isEmpty) yellow.remove(ch);
    }
    switch (m) {
      case null:
        grey.remove(ch);
      case Mark.correct:
        grey.remove(ch);
        (green[ch] ??= {}).add(p);
      case Mark.present:
        grey.remove(ch);
        (yellow[ch] ??= {}).add(p);
      case Mark.absent:
        grey.add(ch);
    }
  }

  /// Clears the player's colours on the tiles of [word] (a swipe along its row):
  /// its greens and yellows, and the grey of its letters. What the counts
  /// settled is not the pencil's, so it stays.
  void clearRow(String word, [int? row]) {
    for (var i = 0; i < word.length; i++) {
      _set(row == null ? word[i] : keyOf(word, row, i), i, null);
    }
  }

  static const _cycle = <Mark?>[Mark.correct, Mark.present, Mark.absent, null];

  /// A tap on letter [ch] at position [p]: the next colour of green, yellow,
  /// grey, none. Returns why the tile could not change, or null when it did.
  /// (The rows are kept in the signature for the callers; nothing blocks a tap
  /// but a tile the counts settled.)
  String? tap(
    String ch,
    int p,
    List<BlindRow> rows,
    Map<String, Mark> d, [
    Map<String, Mark> forced = const {},
    String? key,
  ]) {
    if (d[ch] == Mark.absent || forced.containsKey('$ch@$p')) {
      return 'ruled out by the counts';
    }
    final k = key ?? ch;
    final now = shown(ch, p, d, forced, k);
    _set(k, p, _cycle[(_cycle.indexOf(now) + 1) % _cycle.length]);
    return null;
  }
}
