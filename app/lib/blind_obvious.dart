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
///
/// So the rules read one guess's counts at a time, with the letters that are
/// out and the greens found: a tile that is not green in one guess says nothing
/// of the same letter at that place in another, and rule 5 is the one place
/// where guesses are added. What only follows from several guesses together
/// is left to the player, and to the exact logic (`blind_logic.dart`). Every
/// tile these rules settle, the exact logic settles too, with the same colour.
library;

import 'blind_logic.dart' show BlindRow;
import 'logic.dart' show Mark;

/// What the obvious rules settle of [rows], and why.
class BlindObvious {
  BlindObvious(this.rows, {Iterable<String>? alphabet})
    : _alphabet = alphabet?.toSet() {
    tiles = [for (final r in rows) List<Mark?>.filled(r.word.length, null)];
    why = [for (final r in rows) List<String?>.filled(r.word.length, null)];
    if (rows.isEmpty) return;
    final n = rows.first.word.length;
    if (n == 0 || rows.any((r) => r.word.length != n)) return;
    _together();
    var guard = 0;
    while (_pass() && ++guard < 1000) {}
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

  /// Why each settled tile has its colour, in plain words.
  late final List<List<String?>> why;

  /// The letters settled: out of the word ([Mark.absent]) or in it.
  final letters = <String, Mark>{};

  /// A letter that is out: the sentence that says why, and the rows used.
  final _out = <String, String>{};
  final _outRows = <String, List<int>>{};
  final _in = <String>{};

  /// Why a letter is out of the word, or in it by rule 3, by letter: a
  /// sentence for the key of the letter.
  final outWhy = <String, String>{};
  final inWhy = <String, String>{};

  /// A letter known at a place (by the row that showed it).
  final _at = <int, (String, int)>{};

  static String _guess(int r) => 'guess ${r + 1}';

  /// a, b and c.
  static String _list(Iterable<String> xs) {
    final l = xs.toList();
    if (l.length <= 1) return l.join();
    return '${l.sublist(0, l.length - 1).join(', ')} and ${l.last}';
  }

  void _rule(String ch, String text, List<int> from, {String? key}) {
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
        _rule(
          ch,
          '${_guess(r)} has no right letter, so $ch is out.',
          [r],
          key:
              '${_guess(r)} scored 0 and 0, so none of its letters is in '
              'the word.',
        );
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
        final who = used.length == 1
            ? '${_guess(used[0])} has $length right letters, as many as the '
                  'word has letters'
            : 'guesses ${_list(used.map((r) => '${r + 1}'))} share no letter '
                  'and have $length right letters together, as many as the '
                  'word has letters';
        final from = List.of(used);
        for (final ch in all) {
          if (!union.contains(ch)) {
            _rule(ch, '$who: $ch is not among them, so it is out.', from);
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
  String _outOf(int r) {
    final word = rows[r].word;
    final gone = <String>[];
    final from = <int>{};
    for (var i = 0; i < word.length; i++) {
      final ch = word[i];
      if (!_out.containsKey(ch) || gone.contains(ch)) continue;
      gone.add(ch);
      from.addAll(_outRows[ch]!.where((x) => x != r));
    }
    if (gone.isEmpty) return '';
    final rowsText = from.isEmpty
        ? ''
        : ' (${from.length == 1 ? 'guess' : 'guesses'} '
              '${_list((from.toList()..sort()).map((x) => '${x + 1}'))})';
    return '${_list(gone)} ${gone.length == 1 ? 'is' : 'are'} out$rowsText; ';
  }

  /// One round of the rules over every row. True when something new followed.
  bool _pass() {
    var changed = false;
    for (var r = 0; r < rows.length; r++) {
      final row = rows[r];
      final word = row.word;
      final n = word.length;
      final t = tiles[r], w = why[r];
      void set(int i, Mark m, String text) {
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
          set(i, Mark.absent, 'grey: $out');
        } else if (at != null && at.$1 == ch) {
          set(
            i,
            Mark.correct,
            'right place: $ch is in place ${i + 1}, as ${_guess(at.$2)} shows.',
          );
        }
      }
      // a place a green of another guess holds cannot be green for another
      // letter; what a guess says is not there is not carried to the others
      bool canGreen(int i) => _at[i] == null || _at[i]!.$1 == word[i];
      String notHere(int i) {
        final at = _at[i];
        return 'place ${i + 1} holds ${at!.$1} (${_guess(at.$2)})';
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
      final g = _guess(r);
      final hits = row.green + row.yellow;
      final rightText = '$hits right letter${hits == 1 ? '' : 's'}';
      final allFound = hits == 1
          ? 'the right letter of $g is found'
          : 'the $hits right letters of $g are all found';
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
                ? 'grey: $allFound '
                      '(${_list(found)}), so this $ch is a copy too many.'
                : 'grey: $allFound '
                      '(${_list(found)}), so $ch is not one more.',
          );
        }
      } else if (gMiss > 0 && gMiss == can.length) {
        // rule 4
        final cannot = [
          for (final i in open)
            if (!can.contains(i)) notHere(i),
        ];
        final left = _list(can.map((i) => '${word[i]} (place ${i + 1})'));
        for (final i in can) {
          set(
            i,
            Mark.correct,
            'right place: ${_outOf(r)}$g has ${row.green} in place'
            '${gFix > 0 ? ', $gFix found' : ''}, and only $left can still '
            'be${cannot.isEmpty ? '' : ': ${cannot.join(', ')}'}.',
          );
        }
      } else if (open.isNotEmpty && miss == open.length) {
        // rule 3
        final left = _list(open.map((i) => word[i]));
        final lead =
            '${_outOf(r)}$g has $rightText and only $left '
            '${open.length == 1 ? 'is' : 'are'} left, so '
            '${open.length == 1
                ? 'it is'
                : open.length == 2
                ? 'both are'
                : 'all are'} in the word';
        for (final i in open) {
          _in.add(word[i]);
          inWhy[word[i]] ??= '$lead.';
          if (can.contains(i)) continue;
          set(
            i,
            Mark.present,
            gMiss == 0
                ? 'wrong place: $lead; '
                      '${row.green == 0 ? '0 in place' : 'its ${row.green} in place '
                                '${row.green == 1 ? 'is' : 'are'} found'}, so '
                      'it is elsewhere.'
                : 'wrong place: $lead; ${notHere(i)}.',
          );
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
          _rule(ch, '$allFound, and $ch is not among them: it is out.', [r]);
          changed = true;
        }
      }
    }
    return changed;
  }
}
