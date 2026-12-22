// logic.dart has the function that counts fresh letters, playstyle.dart the
// threshold of the same name
import 'logic.dart' hide freshLetters;
import 'logic.dart' as logic show freshLetters;
import 'playstyle.dart';
import 'l10n/tr.dart';

/// What the playstyle would make of a guess: the numbers it reads (risk, rank,
/// fresh letters, whether the guess fits, the phase) and the habit they add up
/// to. Worked out for a guess that learn mode shows, with the same rule
/// ([behaviourFor]) the app uses on the guesses a player has made.
class StyleProfile {
  const StyleProfile({
    required this.guess,
    required this.behaviour,
    required this.phase,
    required this.before,
    required this.greens,
    required this.fresh,
    required this.fits,
    required this.risk,
    required this.rank,
    required this.skill,
    required this.luck,
  });

  final String guess;

  /// The habit it counts as, or null when it counts as none.
  final Behaviour? behaviour;

  /// The phase the position is in (null with one word left).
  final Phase? phase;

  /// The words that fitted before it, the greens known, the letters it used
  /// that had not been tried, and whether it fits every clue.
  final int before;
  final int greens;
  final int fresh;
  final bool fits;

  /// Risk (0 to 100) and rank (percent of guesses that gain more; 0 is the
  /// best); null when the position leaves no choice.
  final double? risk;
  final double? rank;

  /// Skill, and luck (-100 to 100): what the answer did for the guess, which is
  /// not a choice.
  final double skill;
  final double luck;
}

/// Profiles [guess], made when [before] words fitted and [after] still do, given
/// the analysis of the position ([landscape]); [earlier] and [earlierMarks] are
/// the guesses of the game so far (for the fresh letters and the greens).
StyleProfile profileGuess({
  required List<String> before,
  required String guess,
  required List<String> after,
  required Landscape landscape,
  Map<String, int>? weights,
  List<String> earlier = const [],
  List<List<Mark>> earlierMarks = const [],
}) {
  final fresh = logic.freshLetters(guess, earlier);
  final greens = knownGreens(earlierMarks);
  final m = scoreGuess(
    before,
    guess,
    after.length,
    weights: weights,
    afterWords: after,
    provisional: true,
    fresh: fresh,
    greens: greens,
  ).withLandscape(landscape);
  return StyleProfile(
    guess: guess,
    behaviour: behaviourFor(
      before: before.length,
      greens: greens,
      risk: m.risk,
      rank: m.rank,
      fresh: fresh,
      fits: m.possible,
    ),
    phase: phaseOf(before.length, greens),
    before: before.length,
    greens: greens,
    fresh: fresh,
    fits: m.possible,
    risk: m.risk,
    rank: m.rank,
    skill: m.skill,
    luck: m.luck,
  );
}

String _n(double? v) => v == null ? tr.learnUnknown : v.round().toString();

/// The line that says which habit a guess counts as and the numbers behind it,
/// or why it counts as none.
String styleLine(StyleProfile p) {
  final b = p.behaviour;
  if (b != null) {
    final why = switch (b) {
      Behaviour.gambler => tr.learnWhyGambler(_n(p.risk), b.rule),
      Behaviour.maximiser => tr.learnWhyMaximiser(_n(p.rank), b.rule),
      Behaviour.eliminator => tr.learnWhyEliminator(p.fresh, b.rule),
      Behaviour.closer => tr.learnWhyCloser,
      Behaviour.prober => tr.learnWhyProber(_n(p.rank), p.before),
    };
    return tr.learnStyleLine(b.title, why);
  }
  switch (p.phase) {
    case null:
      return tr.learnStyleNoneOne;
    case Phase.middle:
      return tr.learnStyleNoneMiddle(endUpTo, earlyFrom - 1, endGreens);
    case Phase.early:
      return tr.learnStyleNoneEarly(
        _n(p.risk),
        gamblerRisk,
        topRank,
        _n(p.rank),
        p.fresh,
        freshLetters,
      );
    case Phase.end:
      return tr.learnStyleNoneEnd(topRank, _n(p.rank), p.before);
  }
}

/// Luck, explained: what it was, and that it is the answer's doing. Luck cannot
/// be learned, so the line only says what happened.
String luckExplained(double luck) {
  final r = luck.round();
  if (r == 0) return tr.learnLuckZero;
  return r > 0 ? tr.learnLuckGood('+$r') : tr.learnLuckBad('−${-r}');
}
