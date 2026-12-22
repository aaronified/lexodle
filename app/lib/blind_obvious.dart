/// The obvious rules of a blind game: what one guess's counts settle, given
/// the tiles already settled, repeated until nothing new follows. They are
/// what a player sees at a glance, each one sentence:
///
///  1. NONE RIGHT. A guess with no right letter rules all its letters out,
///     and a letter that is out is grey on every tile.
///  2. ALL FOUND. When the tiles settled in a guess already make up all its
///     right letters, its other tiles are grey; a letter whose tiles in that
///     guess are all grey is out.
///  3. ALL RIGHT. When the tiles of a guess still open are as many as the
///     right letters it still lacks, each of them is right: its letter is in
///     the word, and it is yellow when it cannot be green.
///  4. IN PLACE. A green tile is its letter at its place, so that letter at
///     that place is green in every guess and no other letter is green there.
///     When the tiles of a guess that can still be green are as many as the
///     greens it still lacks, they are green.
///  5. TOGETHER. Guesses that share no letter and whose right letters add up
///     to the length of the word hold every letter of it: every other letter
///     is out.
///  6. ALL KNOWN. When the letters found in the word, with their copies, add
///     up to its length, every other letter is out.
///
/// So the rules read one guess's counts at a time, with the letters that are
/// out and the greens found: a tile that is not green in one guess says nothing
/// of the same letter at that place in another, and rule 5 is the one place
/// where guesses are added. What only follows from several guesses together
/// is left to the player, and to the exact logic (`blind_logic.dart`). Every
/// tile these rules settle, the exact logic settles too, with the same colour.
library;

import 'blind_logic.dart' show BlindRow;
import 'l10n/tr.dart';
import 'logic.dart' show Mark;

/// What the obvious rules settle of [rows], and why.
class BlindObvious {
  BlindObvious(this.rows, {Iterable<String>? alphabet})
    : _alphabet = alphabet?.toSet() {
    tiles = [for (final r in rows) List<Mark?>.filled(r.word.length, null)];
    why = [
      for (final r in rows)
        List<String Function()?>.filled(r.word.length, null),
    ];
    if (rows.isEmpty) return;
    final n = rows.first.word.length;
    if (n == 0 || rows.any((r) => r.word.length != n)) return;
    _together();
    var guard = 0;
    while ((_pass() | _allKnown()) && ++guard < 1000) {}
    for (final e in _out.keys) {
      letters[e] = Mark.absent;
    }
    for (final e in _in) {
      letters[e] ??= Mark.present;
    }
  }

  final List<BlindRow> rows;
  final Set<String>? _alphabet;

  /// The colour settled for each tile of each row, or null.
  late final List<List<Mark?>> tiles;

  /// Why each settled tile has its colour, in plain words. A sentence is made
  /// when it is asked for, in the interface's language of that moment.
  late final List<List<String Function()?>> why;

  /// The letters settled: out of the word ([Mark.absent]) or in it.
  final letters = <String, Mark>{};

  /// A letter that is out: the sentence that says why, and the rows used.
  final _out = <String, String Function()>{};
  final _outRows = <String, List<int>>{};
  final _in = <String>{};

  /// Why a letter is out of the word, or in it by rule 3, by letter: a
  /// sentence for the key of the letter.
  final outWhy = <String, String Function()>{};
  final inWhy = <String, String Function()>{};

  /// A letter known at a place (by the row that showed it).
  final _at = <int, (String, int)>{};

  /// a, b and c.
  static String _list(Iterable<String> xs) {
    final l = xs.toList();
    if (l.length <= 1) return l.join();
    return tr.reviewAnd(l.sublist(0, l.length - 1).join(', '), l.last);
  }

  void _rule(
    String ch,
    String Function() text,
    List<int> from, {
    String Function()? key,
  }) {
    if (_out.containsKey(ch)) return;
    _out[ch] = text;
    outWhy[ch] = key ?? text;
    _outRows[ch] = from;
  }

  /// Rule 5, and rule 1 as its neighbour: they read the counts alone.
  void _together() {
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      if (row.green + row.yellow != 0) continue;
      for (final ch in row.word.split('')) {
        _rule(ch, () => tr.reviewWhyNoRight(r + 1, ch), [
          r,
        ], key: () => tr.reviewWhyZero(r + 1));
      }
    }
    // rows that share no letter, taken one more at a time while their right
    // letters do not pass the length (a row with none adds nothing)
    final length = rows.first.word.length;
    final sets = [for (final r in rows) r.word.split('').toSet()];
    final all = <String>{...?_alphabet, for (final s in sets) ...s};
    final used = <int>[];
    final union = <String>{};
    var steps = 0;
    void grow(int from, int sum) {
      if (sum == length) {
        final from = List.of(used);
        for (final ch in all) {
          if (!union.contains(ch)) {
            _rule(
              ch,
              from.length == 1
                  ? () => tr.reviewWhyTogetherOne(from[0] + 1, length, ch)
                  : () => tr.reviewWhyTogetherMany(
                      _list(from.map((r) => '${r + 1}')),
                      length,
                      ch,
                    ),
              from,
            );
          }
        }
        return;
      }
      for (var i = from; i < rows.length; i++) {
        final hits = rows[i].green + rows[i].yellow;
        if (hits == 0 || sum + hits > length) continue;
        if (sets[i].any(union.contains)) continue;
        if (++steps > 20000) return;
        used.add(i);
        union.addAll(sets[i]);
        grow(i + 1, sum + hits);
        union.removeAll(sets[i]);
        used.removeLast();
      }
    }

    grow(0, 0);
  }

  /// The letters of row [r] that are out, with the guesses that say so: the
  /// start of a sentence about what is left of the row.
  String Function() _outOf(int r) {
    final word = rows[r].word;
    final gone = <String>[];
    final from = <int>{};
    for (var i = 0; i < word.length; i++) {
      final ch = word[i];
      if (!_out.containsKey(ch) || gone.contains(ch)) continue;
      gone.add(ch);
      from.addAll(_outRows[ch]!.where((x) => x != r));
    }
    if (gone.isEmpty) return () => '';
    final rowList = from.toList()..sort();
    return () => tr.reviewWhyGone(
      gone.length,
      _list(gone),
      rowList.isEmpty
          ? ''
          : tr.reviewWhyGuessesIn(
              rowList.length,
              _list(rowList.map((x) => '${x + 1}')),
            ),
    );
  }

  /// Rule 6: true when a letter was newly ruled out by it.
  bool _allKnown() {
    final most = <String, int>{for (final ch in _in) ch: 1};
    void atLeast(String ch, int k) {
      if (k > (most[ch] ?? 0)) most[ch] = k;
    }

    for (var r = 0; r < rows.length; r++) {
      final here = <String, int>{};
      for (var i = 0; i < rows[r].word.length; i++) {
        final m = tiles[r][i];
        if (m == Mark.correct || m == Mark.present) {
          final ch = rows[r].word[i];
          atLeast(ch, here[ch] = (here[ch] ?? 0) + 1);
        }
      }
    }
    final places = <String, int>{};
    for (final (ch, _) in _at.values) {
      atLeast(ch, places[ch] = (places[ch] ?? 0) + 1);
    }
    final length = rows.first.word.length;
    if (most.values.fold(0, (a, b) => a + b) != length) return false;
    final found = [
      for (final e in most.entries) ...List.filled(e.value, e.key),
    ];
    final all = <String>{
      ...?_alphabet,
      for (final r in rows) ...r.word.split(''),
    };
    var changed = false;
    for (final ch in all) {
      if (most.containsKey(ch) || _out.containsKey(ch)) continue;
      _rule(ch, () => tr.reviewWhyAllKnown(length, _list(found), ch), const []);
      changed = true;
    }
    return changed;
  }

  /// One round of the rules over every row. True when something new followed.
  bool _pass() {
    var changed = false;
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final word = row.word;
      final n = word.length;
      final t = tiles[r], w = why[r];
      void set(int i, Mark m, String Function() text) {
        t[i] = m;
        w[i] = text;
        changed = true;
      }

      // what is known of the letters and the places
      for (var i = 0; i < n; i++) {
        if (t[i] != null) continue;
        final ch = word[i];
        final out = _out[ch];
        final at = _at[i];
        if (out != null) {
          set(i, Mark.absent, () => tr.reviewWhyGreyOut(out()));
        } else if (at != null && at.$1 == ch) {
          final shownBy = at.$2;
          set(i, Mark.correct, () => tr.reviewWhyShows(ch, i + 1, shownBy + 1));
        }
      }
      // a place a green of another guess holds cannot be green for another
      // letter; what a guess says is not there is not carried to the others
      bool canGreen(int i) => _at[i] == null || _at[i]!.$1 == word[i];
      String Function() notHere(int i) {
        final (held, by) = _at[i]!;
        return () => tr.reviewWhyHolds(i + 1, held, by + 1);
      }

      var gFix = 0, yFix = 0;
      final open = <int>[];
      for (var i = 0; i < n; i++) {
        if (t[i] == Mark.correct) gFix++;
        if (t[i] == Mark.present) yFix++;
        if (t[i] == null) open.add(i);
      }
      final gMiss = row.green - gFix, yMiss = row.yellow - yFix;
      final miss = gMiss + yMiss;
      // with every green of the guess found, no other tile can be green
      final can = [
        for (final i in open)
          if (gMiss > 0 && canGreen(i)) i,
      ];
      // counts that contradict what is settled: nothing follows
      if (gMiss < 0 || yMiss < 0 || miss > open.length || gMiss > can.length) {
        continue;
      }
      final g = r + 1;
      final hits = row.green + row.yellow;
      if (open.isNotEmpty && miss == 0) {
        // rule 2
        final found = [
          for (var i = 0; i < n; i++)
            if (t[i] == Mark.correct || t[i] == Mark.present) word[i],
        ];
        for (final i in open) {
          final ch = word[i];
          set(
            i,
            Mark.absent,
            found.contains(ch)
                ? () => tr.reviewWhyCopy(hits, g, _list(found), ch)
                : () => tr.reviewWhyNotOneMore(hits, g, _list(found), ch),
          );
        }
      } else if (gMiss > 0 && gMiss == can.length) {
        // rule 4
        final cannot = [
          for (final i in open)
            if (!can.contains(i)) notHere(i),
        ];
        final places = List.of(can);
        final found = gFix;
        for (final i in can) {
          final gone = _outOf(r);
          set(
            i,
            Mark.correct,
            () => tr.reviewWhyInPlace(
              gone(),
              g,
              row.green,
              '$found',
              _list(places.map((i) => tr.reviewWhyAtPlace(word[i], i + 1))),
              cannot.isEmpty ? 'none' : cannot.map((c) => c()).join(', '),
            ),
          );
        }
      } else if (open.isNotEmpty && miss == open.length) {
        // rule 3
        final letterList = [for (final i in open) word[i]];
        final gone = _outOf(r);
        String lead() => tr.reviewWhyLead(
          gone(),
          g,
          hits,
          _list(letterList),
          letterList.length,
        );
        for (final i in open) {
          _in.add(word[i]);
          inWhy[word[i]] ??= () => tr.reviewWhyIn(lead());
          if (can.contains(i)) continue;
          if (gMiss == 0) {
            set(
              i,
              Mark.present,
              () => tr.reviewWhyWrongFound(lead(), row.green),
            );
          } else {
            final holds = notHere(i);
            set(i, Mark.present, () => tr.reviewWhyWrongHolds(lead(), holds()));
          }
        }
      }
      // what the row now says of the places and the letters
      for (var i = 0; i < n; i++) {
        final ch = word[i];
        if (t[i] == Mark.correct) {
          if (!_at.containsKey(i)) {
            _at[i] = (ch, r);
            changed = true;
          }
          _in.add(ch);
        }
        if (t[i] == Mark.present) _in.add(ch);
      }
      for (final ch in word.split('').toSet()) {
        if (_out.containsKey(ch)) continue;
        var grey = true;
        for (var i = 0; i < n; i++) {
          if (word[i] == ch && t[i] != Mark.absent) grey = false;
        }
        if (grey) {
          _rule(ch, () => tr.reviewWhyNotAmong(hits, g, ch), [r]);
          changed = true;
        }
      }
    }
    return changed;
  }
}
