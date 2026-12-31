/// The worked example of "the maths behind it", with no screen: a real clue of
/// the language's words, the words it leaves, and four guesses against them.
library;

import 'dart:math';

import 'logic.dart';

/// Words checked between two breaths, so the screen keeps drawing.
const _chunk = 1500;

/// One of the four guesses: its expected gain H, its D (the chance of gaining
/// less than H less that of gaining more, at least 0, in percent), and the
/// words left grouped by the colours it would show them.
class MathsGuess {
  const MathsGuess(this.word, this.h, this.d, this.groups);
  final String word;
  final double h;
  final double d;

  /// The biggest group first.
  final List<MathsGroup> groups;

  int groupOf(String answer) =>
      groups.indexWhere((g) => g.words.contains(answer));
}

class MathsGroup {
  const MathsGroup(this.marks, this.words);
  final List<Mark> marks;
  final List<String> words;
}

class MathsScene {
  const MathsScene({
    required this.clue,
    required this.pattern,
    required this.words,
    required this.all,
    required this.bestH,
    required this.bestD,
    required this.guesses,
  });

  /// The guess that gave the clue, and its colours.
  final String clue;
  final List<Mark> pattern;

  /// The words the clue leaves.
  final List<String> words;

  /// The words there were before it.
  final int all;

  /// H* and D* (percent): the largest of any accepted guess.
  final double bestH;
  final double bestD;

  final List<MathsGuess> guesses;
}

/// [words] grouped by the colours
/// [guess] would show them, the biggest group first.
List<MathsGroup> groupsOf(
  List<String> words,
  String guess, {
  bool plain = false,
}) {
  final found = <int, MathsGroup>{};
  for (final w in words) {
    final marks = evaluate(w, guess, plain: plain);
    found
        .putIfAbsent(markCode(marks), () => MathsGroup(marks, []))
        .words
        .add(w);
  }
  return found.values.toList()
    ..sort((a, b) => b.words.length.compareTo(a.words.length));
}

/// Luck of landing in the group of [size] words among [groups].
double luckIn(List<MathsGroup> groups, int size) =>
    chanceLuck([for (final g in groups) g.words.length], size);

/// The chances of gaining less, and more, than [h] bits, in percent: every
/// word as likely as the next, and a gain within [riskTolerance] of H neither.
(double, double) lessAndMore(List<MathsGroup> groups, double h) {
  final n = groups.fold<int>(0, (s, g) => s + g.words.length);
  var less = 0, more = 0;
  for (final g in groups) {
    final gain = bitsOf(g.words.length / n);
    if (gain < h - riskTolerance) {
      less += g.words.length;
    } else if (gain > h + riskTolerance) {
      more += g.words.length;
    }
  }
  return (less / n * 100, more / n * 100);
}

/// Builds the example from the words of the language: [answers] likeliest first,
/// [accepted] every word the game takes. A common first guess is chosen whose
/// colours leave about a dozen words, most of them common. Null when there is
/// none, or [cancelled] said to stop.
Future<MathsScene?> buildMathsScene({
  required List<String> answers,
  required List<String> accepted,
  bool plain = false,
  int clues = 120,
  bool Function()? cancelled,
}) async {
  if (answers.isEmpty || accepted.isEmpty) return null;
  bool stop() => cancelled?.call() ?? false;
  Future<void> breathe() => Future<void>.delayed(Duration.zero);
  final rank = {for (var i = 0; i < answers.length; i++) answers[i]: i};
  int rankOf(String w) => rank[w] ?? 1 << 30;

  String? clue;
  List<Mark>? pattern;
  List<String>? left;
  // about a dozen words is wanted; a short list takes what it has
  for (final (low, high, greens) in const [(10, 18, 2), (4, 30, 0)]) {
    var best = double.negativeInfinity;
    for (final (i, guess) in answers.take(clues).indexed) {
      final groups = <int, List<String>>{};
      for (var j = 0; j < accepted.length; j++) {
        if (j % (_chunk * 4) == 0) {
          await breathe();
          if (stop()) return null;
        }
        final w = accepted[j];
        (groups[patternCode(w, guess)] ??= []).add(w);
      }
      for (final words in groups.values) {
        if (words.length < low || words.length > high) continue;
        final marks = evaluate(words.first, guess, plain: plain);
        final right = marks.where((m) => m == Mark.correct).length;
        if (right < greens || right == marks.length) continue;
        final common = words.where((w) => rankOf(w) < 3500).length;
        final score =
            common / words.length * 1000 +
            words.length * 4 +
            right * 3 -
            i / 100;
        if (score > best) {
          best = score;
          clue = guess;
          pattern = marks;
          left = words;
        }
      }
    }
    if (clue != null) break;
  }
  if (clue == null || pattern == null || left == null) return null;
  final words = left..sort((a, b) => rankOf(a).compareTo(rankOf(b)));

  // every accepted word against the words left: H* and D*, and the four shown
  final context = SplitContext(words, null);
  final all = <({String word, double h, double d})>[];
  for (var j = 0; j < accepted.length; j++) {
    if (j % _chunk == 0) {
      await breathe();
      if (stop()) return null;
    }
    final s = context.stats(accepted[j]);
    all.add((word: accepted[j], h: s.h, d: max(0.0, s.d)));
  }
  final bestH = all.fold(0.0, (m, s) => max(m, s.h));
  final bestD = all.fold(0.0, (m, s) => max(m, s.d));
  final fit = words.toSet();

  ({String word, double h, double d})? top(
    bool Function(({String word, double h, double d})) where,
    double Function(({String word, double h, double d})) score,
  ) {
    ({String word, double h, double d})? found;
    for (final s in all) {
      if (!where(s)) continue;
      if (found == null ||
          score(s) > score(found) ||
          (score(s) == score(found) && rankOf(s.word) < rankOf(found.word))) {
        found = s;
      }
    }
    return found;
  }

  final strongest = top(
    (_) => true,
    (s) => s.h + (fit.contains(s.word) ? 1e-9 : 0),
  );
  final fits = top((s) => fit.contains(s.word), (s) => s.h);
  final risky = top((s) => rankOf(s.word) < 3000, (s) => s.d * 10 + s.h / 10);
  final middling = top(
    (s) =>
        rankOf(s.word) < 300 &&
        !fit.contains(s.word) &&
        s.word != strongest?.word &&
        s.word != risky?.word &&
        s.h > 0.5 &&
        s.h < (fits?.h ?? 0) - .3,
    (s) => -rankOf(s.word).toDouble(),
  );
  final picked = <String>{};
  final guesses = [
    for (final s in [strongest, fits, middling, risky])
      if (s != null && picked.add(s.word))
        MathsGuess(s.word, s.h, s.d, groupsOf(words, s.word, plain: plain)),
  ];
  if (guesses.isEmpty) return null;
  return MathsScene(
    clue: clue,
    pattern: pattern,
    words: words,
    all: accepted.length,
    bestH: bestH,
    bestD: bestD,
    guesses: guesses,
  );
}
