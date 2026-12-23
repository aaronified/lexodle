import 'learn_styles.dart';
import 'logic.dart';
import 'main.dart' show appState;
import 'modes.dart' show GameMode;
import 'playstyle.dart';
import 'l10n/tr.dart';

/// What learn mode knows about one guess once the position it was made in has
/// been analysed: how it split the words that fitted, and how the best guess
/// of that position split them. Pure numbers, so the sentences below are
/// tested without any screen.
class GuessReport {
  const GuessReport({
    required this.guess,
    required this.skill,
    required this.before,
    required this.after,
    required this.yourGroups,
    required this.yourLargest,
    required this.yourExpected,
    required this.yourGain,
    required this.bestWord,
    required this.bestWords,
    required this.bestGain,
    required this.bestGroups,
    required this.bestLargest,
    required this.bestExpected,
    required this.bestCanWin,
    required this.yourCanWin,
    this.style,
    this.bestBehaviour,
  });

  final String guess;

  /// Skill, 0 to 100: the guess's expected gain against the best guess's.
  final double skill;

  /// The words that fitted the clues before the guess, and after it.
  final int before;
  final int after;

  /// How the guess split the words that fitted: groups, the words in the
  /// biggest group, the words expected to be left, and the bits expected.
  final int yourGroups;
  final int yourLargest;
  final double yourExpected;
  final double yourGain;

  /// The best guess, the best few (best first), and how the best split them.
  final String bestWord;
  final List<String> bestWords;
  final double bestGain;
  final int bestGroups;
  final int bestLargest;
  final double bestExpected;

  /// Whether each of the two could itself have been the answer.
  final bool bestCanWin;
  final bool yourCanWin;

  /// What the playstyle makes of the guess (its habit, risk, rank and luck), and
  /// the habit the best guess counts as. Null when not worked out.
  final StyleProfile? style;
  final Behaviour? bestBehaviour;

  /// Whether no guess does better.
  bool get asGoodAsAny => skill >= 99.99;

  /// Whether there was nothing to split (one word fitted, or none).
  bool get trivial => before <= 1;
}

/// The noun of [mode] as the messages select on it.
String thingKey(GameMode mode) => switch (mode) {
  GameMode.equations => 'equation',
  GameMode.themed => 'place',
  _ => 'word',
};

/// '3 words', '1 equation', '12 places': [n] of what [mode] guesses.
String countOf(GameMode mode, int n) => tr.learnCount(thingKey(mode), n, '$n');

String _words(num n) =>
    // a whole number takes its own plural form; a fraction, the few's
    tr.learnCount(
      thingKey(appState.learnMode),
      n == n.roundToDouble() ? n.round() : 2,
      _trim(n),
    );

String _trim(num n) {
  if (n == n.roundToDouble()) return n.round().toString();
  return n.toStringAsFixed(1);
}

String _bits(double b) => b.toStringAsFixed(2);

/// The one line under a guess: its skill and, unless it was as good as any,
/// what the best was.
String learnVerdict(GuessReport r) {
  final top = r.bestWords.take(3).join(', ');
  if (r.asGoodAsAny) return tr.learnVerdictAsGood(top);
  return tr.learnVerdictBest(r.skill.toStringAsFixed(0), top);
}

/// The lines that say why: how the guess split the words that fitted, how the
/// best one did, and what the difference was; then which habit of the playstyle
/// it counts as, and the luck it had (explained, as it cannot be learned). A few
/// short sentences.
List<String> learnWhy(GuessReport r) => [..._split(r), ..._styleLines(r)];

/// The playstyle and luck lines of a report (none without a profile, or when
/// there was nothing to choose).
List<String> _styleLines(GuessReport r) {
  final st = r.style;
  if (st == null || r.trivial) return const [];
  return [
    styleLine(st),
    if (r.bestBehaviour != null && r.bestWord != r.guess)
      tr.learnStyleBest(r.bestWord, r.bestBehaviour!.title),
    luckExplained(st.luck),
  ];
}

List<String> _split(GuessReport r) {
  if (r.trivial) {
    return [r.before == 1 ? tr.learnOneFitted : tr.learnNoneFitted];
  }
  final yours = [
    tr.learnYourSplit(
      r.guess,
      r.yourGroups,
      _words(r.yourLargest),
      _words(r.yourExpected),
      _bits(r.yourGain),
    ),
  ];
  if (r.asGoodAsAny) {
    return [
      ...yours,
      tr.learnNoBetterSplit(_words(r.before)),
      if (r.bestWords.length > 1)
        tr.learnOthersAsGood(
          r.bestWords.where((w) => w != r.guess).take(3).join(', '),
        ),
    ];
  }
  final best = [
    tr.learnBestSplit(
      r.bestWord,
      r.bestGroups,
      _words(r.bestLargest),
      _words(r.bestExpected),
      _bits(r.bestGain),
    ),
  ];
  final reasons = <String>[];
  if (r.bestGroups > r.yourGroups) {
    reasons.add(
      tr.learnTellsApart(_words(r.before), r.bestGroups, r.yourGroups),
    );
  }
  if (r.bestLargest < r.yourLargest) {
    reasons.add(
      tr.learnWorstCase(_words(r.bestLargest), _words(r.yourLargest)),
    );
  }
  if (r.bestCanWin && !r.yourCanWin) reasons.add(tr.learnCouldWin);
  if (reasons.isEmpty) reasons.add(tr.learnFewerLeft);
  return [...yours, ...best, tr.learnReasons(reasons.join('; '))];
}

/// How the hint ladder reads at [level]: 1 the first letter, 2 the word, 3
/// the word and why it is the best.
String learnHint(int level, List<String> bestWords, GuessReport? bestSplit) {
  if (bestWords.isEmpty || level < 1) return '';
  final w = bestWords.first;
  if (level == 1) return tr.learnHintFirstLetter(w[0]);
  if (level == 2) return tr.learnHintBest(w);
  final s = bestSplit;
  if (s == null) return tr.learnHintBest(w);
  // nothing to split: say so in a few words, not with a table of ones
  if (s.before <= 1) return tr.learnHintOnly(w);
  return tr.learnHintSplit(
    w,
    _words(s.before),
    s.bestGroups,
    _words(s.bestLargest),
    _words(s.bestExpected),
    _bits(s.bestGain),
  );
}

/// The report for [guess] made when [before] words fitted and [after] did,
/// given the [landscape] of that position (its best picks) and the weights
/// the game uses.
GuessReport reportGuess({
  required List<String> before,
  required String guess,
  required List<String> after,
  required Landscape landscape,
  Map<String, int>? weights,
  List<String> earlier = const [],
  List<List<Mark>> earlierMarks = const [],
}) {
  final measured = scoreGuess(
    before,
    guess,
    after.length,
    weights: weights,
    afterWords: after,
    provisional: true,
  ).withBest(landscape.bestGain);
  final best = landscape.top.isEmpty ? null : landscape.top.first;
  final bestStats = best == null
      ? null
      : splitStats(before, best.word, weights);
  return GuessReport(
    guess: guess,
    skill: measured.skill,
    before: before.length,
    after: after.length,
    yourGroups: measured.groups,
    yourLargest: measured.largest,
    yourExpected: measured.expected,
    yourGain: measured.expectedGain,
    bestWord: best?.word ?? guess,
    bestWords: [for (final r in landscape.top) r.word],
    bestGain: landscape.bestGain,
    bestGroups: bestStats?.groups ?? measured.groups,
    bestLargest: bestStats?.largest ?? measured.largest,
    bestExpected: bestStats?.e ?? measured.expected,
    bestCanWin: best?.canWin ?? false,
    yourCanWin: measured.possible,
    style: landscape.top.isEmpty
        ? null
        : profileGuess(
            before: before,
            guess: guess,
            after: after,
            landscape: landscape,
            weights: weights,
            earlier: earlier,
            earlierMarks: earlierMarks,
          ),
    bestBehaviour: best == null
        ? null
        : profileGuess(
            before: before,
            guess: best.word,
            after: after,
            landscape: landscape,
            weights: weights,
            earlier: earlier,
            earlierMarks: earlierMarks,
          ).behaviour,
  );
}

/// The report for the best guess alone (no guess made yet), for the hint that
/// says why it is the best.
GuessReport reportBest({
  required List<String> before,
  required Landscape landscape,
  Map<String, int>? weights,
}) {
  final best = landscape.top.first;
  final st = splitStats(before, best.word, weights);
  return GuessReport(
    guess: best.word,
    skill: 100,
    before: before.length,
    after: before.length,
    yourGroups: st.groups,
    yourLargest: st.largest,
    yourExpected: st.e,
    yourGain: st.h,
    bestWord: best.word,
    bestWords: [for (final r in landscape.top) r.word],
    bestGain: landscape.bestGain,
    bestGroups: st.groups,
    bestLargest: st.largest,
    bestExpected: st.e,
    bestCanWin: best.canWin,
    yourCanWin: best.canWin,
  );
}
