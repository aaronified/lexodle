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

/// The colours of the keys: only a row the player has marked says anything (as
/// they read it), and the winning row. A letter that is grey in one row and has
/// a colour in another stays blank, as one of the two is wrong.
Map<String, Mark> liarKeys(List<LiarRow> rows, List<LiarTile?> marks) {
  final out = <String, Mark>{};
  final torn = <String>{};
  for (var r = 0; r < rows.length; r++) {
    final mark = r < marks.length ? marks[r] : null;
    if (mark == null && !rows[r].won) continue;
    // a letter twice in the row has the better of its two colours
    final row = <String, Mark>{};
    final colours = readRow(rows[r], mark);
    for (var i = 0; i < colours.length; i++) {
      final ch = rows[r].guess[i], old = row[ch];
      if (old == null || colours[i].index < old.index) row[ch] = colours[i];
    }
    for (final e in row.entries) {
      final old = out[e.key];
      if (old != null && (old == Mark.absent) != (e.value == Mark.absent)) {
        torn.add(e.key);
      }
      if (old == null || e.value.index < old.index) out[e.key] = e.value;
    }
  }
  return out..removeWhere((ch, _) => torn.contains(ch));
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
