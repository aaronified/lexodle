import 'daily.dart' show dailyHash;
import 'logic.dart';

/// The rules of liar, with no screen: in every row but the winning one exactly
/// one tile shows a false colour. Which tile, and what it shows, comes from the
/// answer and the guess alone, so a guess made again lies the same way, and so
/// does everyone's daily.

/// What liar has in the place of its tries, which have no limit: its links, its
/// history rows and what is kept of it name this number, and nothing counts it.
const liarTries = 20;

/// A tile of a row and the colour it is given: the lie of the row, or the tile
/// the player marked and the colour they think is true.
typedef LiarTile = ({int at, Mark mark});

/// What [guess] shows against [answer]: the true colours ([real]), the colours
/// on the board ([shown]) and the tile that lies, which shows [lie].mark. A
/// winning guess has no lie.
class LiarRow {
  LiarRow(this.guess, this.real, this.lie)
    : shown = [
        for (var i = 0; i < real.length; i++)
          lie != null && lie.at == i ? lie.mark : real[i],
      ];

  factory LiarRow.of(String answer, String guess, {bool plain = false}) {
    final real = evaluate(answer, guess, plain: plain);
    final options = _options(real);
    return LiarRow(
      guess,
      real,
      options.isEmpty
          ? null
          : options[dailyHash('lexodle-liar|$answer|$guess') % options.length],
    );
  }

  final String guess;
  final List<Mark> real;
  final LiarTile? lie;
  final List<Mark> shown;

  bool get won => real.every((m) => m == Mark.correct);

  /// Whether [mark] is the lie of the row, with its true colour.
  bool caught(LiarTile? mark) =>
      lie != null &&
      mark != null &&
      mark.at == lie!.at &&
      mark.mark == real[lie!.at];

  /// Every lie the row may tell: each tile in each colour it does not have,
  /// but for two that would give it away: a row all green, and one with a
  /// single yellow among greens (that letter has nowhere else to be).
  static List<LiarTile> _options(List<Mark> real) {
    if (real.every((m) => m == Mark.correct)) return const [];
    return [
      for (var i = 0; i < real.length; i++)
        for (final m in Mark.values)
          if (m != real[i] && _believable(real, i, m)) (at: i, mark: m),
    ];
  }

  static bool _believable(List<Mark> real, int at, Mark mark) {
    var green = 0, yellow = 0;
    for (var i = 0; i < real.length; i++) {
      final m = i == at ? mark : real[i];
      if (m == Mark.correct) green++;
      if (m == Mark.present) yellow++;
    }
    return green < real.length && !(green == real.length - 1 && yellow == 1);
  }
}

/// The order the colours come in as a tile is tapped.
const _cycle = [Mark.absent, Mark.present, Mark.correct];

/// The mark of a row after a tap on tile [at], which shows [shown] there: the
/// first colour it does not show, then the other, then no mark. A tap on
/// another tile moves the mark, as only one tile of a row lies.
LiarTile? tapLie(LiarTile? mark, int at, Mark shown) {
  final others = [
    for (final m in _cycle)
      if (m != shown) m,
  ];
  if (mark == null || mark.at != at) return (at: at, mark: others.first);
  return mark.mark == others.first ? (at: at, mark: others.last) : null;
}

/// [rows]' colours as the player reads them: what is shown, with the marked
/// tile of each row ([marks]) in the colour they gave it.
List<Mark> readRow(LiarRow row, LiarTile? mark) => [
  for (var i = 0; i < row.shown.length; i++)
    mark != null && mark.at == i ? mark.mark : row.shown[i],
];

/// The colours of the keys, which follow the board as it stands: every row,
/// marked or not, as the player reads it. A letter that is grey in one row and
/// has a colour in another is in [split], with the best colour it has; the
/// winning row settles its own letters.
({Map<String, Mark> marks, Map<String, Mark> split}) liarKeys(
  List<LiarRow> rows,
  List<LiarTile?> marks,
) {
  final best = <String, Mark>{};
  final grey = <String>{};
  var won = const <String, Mark>{};
  for (var r = 0; r < rows.length; r++) {
    // a letter twice in the row has the better of its two colours
    final row = <String, Mark>{};
    final colours = readRow(rows[r], r < marks.length ? marks[r] : null);
    for (var i = 0; i < colours.length; i++) {
      final ch = rows[r].guess[i], old = row[ch];
      if (old == null || colours[i].index < old.index) row[ch] = colours[i];
    }
    if (rows[r].won) won = row;
    for (final e in row.entries) {
      if (e.value == Mark.absent) grey.add(e.key);
      final old = best[e.key];
      if (old == null || e.value.index < old.index) best[e.key] = e.value;
    }
  }
  final split = <String, Mark>{
    for (final e in best.entries)
      if (e.value != Mark.absent &&
          grey.contains(e.key) &&
          !won.containsKey(e.key))
        e.key: e.value,
  };
  best.removeWhere((ch, _) => split.containsKey(ch));
  return (marks: best..addAll(won), split: split);
}

/// A tile by its place on the board: its row, and its place in the row.
typedef LiarPlace = ({int row, int at});

/// The tiles that cannot all be right: those of two marked rows, as the player
/// reads them, that contradict each other. It says only that, never which of
/// them lies. None once a row has won.
Set<LiarPlace> liarRed(List<LiarRow> rows, List<LiarTile?> marks) {
  final out = <LiarPlace>{};
  if (rows.any((r) => r.won)) return out;
  final read = [
    for (var r = 0; r < rows.length; r++)
      if (r < marks.length && marks[r] != null)
        (row: r, guess: rows[r].guess, colours: readRow(rows[r], marks[r])),
  ];
  for (var x = 0; x < read.length; x++) {
    for (var y = x + 1; y < read.length; y++) {
      final a = read[x], b = read[y];
      for (var i = 0; i < a.colours.length; i++) {
        for (var j = 0; j < b.colours.length; j++) {
          if (!_clash(a.guess, a.colours, i, b.guess, b.colours, j)) continue;
          out.add((row: a.row, at: i));
          out.add((row: b.row, at: j));
        }
      }
    }
  }
  return out;
}

/// Whether tile [i] of one row and tile [j] of another cannot both be true: two
/// letters green in one place; a letter green in a place in one row and not in
/// the other; a letter out of the word in one row and in it in the other.
bool _clash(String a, List<Mark> ca, int i, String b, List<Mark> cb, int j) {
  final green = ca[i] == Mark.correct, other = cb[j] == Mark.correct;
  if (a[i] != b[j]) return i == j && green && other;
  if (i == j && green != other) return true;
  return _saysOut(a, ca, i) && cb[j] != Mark.absent ||
      _saysOut(b, cb, j) && ca[i] != Mark.absent;
}

/// Whether tile [i] says its letter is not in the word: grey, with no copy of
/// the letter coloured in the row.
bool _saysOut(String guess, List<Mark> colours, int i) {
  if (colours[i] != Mark.absent) return false;
  for (var j = 0; j < colours.length; j++) {
    if (guess[j] == guess[i] && colours[j] != Mark.absent) return false;
  }
  return true;
}

/// How many of [rows]' lies [marks] caught, and how many were told.
({int caught, int told}) liesCaught(List<LiarRow> rows, List<LiarTile?> marks) {
  var caught = 0, told = 0;
  for (var r = 0; r < rows.length; r++) {
    if (rows[r].lie == null) continue;
    told++;
    if (rows[r].caught(r < marks.length ? marks[r] : null)) caught++;
  }
  return (caught: caught, told: told);
}
