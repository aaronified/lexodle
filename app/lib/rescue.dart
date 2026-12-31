import 'dart:math';

import 'logic.dart';

/// The rules of rescue, with no screen: a game opens with [rescueWords] words
/// already played, drawn at random, and between them they colour (green or
/// yellow) no more than [rescueLetters] different letters. The player goes on
/// from there. The words are given: they are no guesses of the player's.
///
/// Nothing here knows of a mode: a game can have any number of boards, any
/// length and any list of words, so that a mode made by a player can be a rescue
/// too. The same words open every board, and the limit holds on each.

/// How many words a game opens with.
const rescueWords = 3;

/// The most different letters they may colour on a board, all of them together.
const rescueLetters = 3;

/// The letters [given] colour on the board of [answer]: the ones shown green or
/// yellow in any of them, each once.
Set<String> colouredLetters(
  String answer,
  Iterable<String> given, {
  bool plain = false,
}) {
  final out = <String>{};
  for (final w in given) {
    final marks = evaluate(answer, w, plain: plain);
    for (var i = 0; i < marks.length; i++) {
      if (marks[i] != Mark.absent) out.add(w[i]);
    }
  }
  return out;
}

/// Draws a word of [words] each time it is asked, by chance: [weights] are how
/// likely each is, and one of weight 0 never comes. For [pickRescue].
String Function(int k) randomDraw(
  List<String> words,
  List<int> weights,
  Random rng,
) {
  final totals = <int>[];
  var total = 0;
  for (final w in weights) {
    totals.add(total += w);
  }
  return (_) {
    final r = rng.nextDouble() * total;
    var lo = 0, hi = totals.length - 1;
    while (lo < hi) {
      final mid = (lo + hi) >> 1;
      totals[mid] > r ? hi = mid : lo = mid + 1;
    }
    return words[lo];
  };
}

/// The words a rescue of [answers] (one a board) opens with: [count] different
/// words, none of them an answer, that colour one to [most] different letters on
/// every board.
///
/// [draw] gives the [k]th word to try. When it is worked out from a date, so are
/// the words: a daily opens the same for everyone. A word [skip] says yes to is
/// never used.
///
/// A word is taken when the limit still holds with it, so the words are as
/// random as the limit lets them be. Some games leave little room (four boards
/// of eight letters): the words are then the ones found that go over by the
/// least, and [rescueFits] says whether they kept to it.
List<String> pickRescue(
  List<String> answers,
  String Function(int k) draw, {
  int count = rescueWords,
  int most = rescueLetters,
  bool plain = false,
  bool Function(String word)? skip,
}) {
  final taken = {...answers};
  var k = 0;

  /// The letters coloured on each board with [w] played after [seen].
  List<Set<String>> with_(List<Set<String>> seen, String w) => [
    for (final (b, a) in answers.indexed)
      {
        ...seen[b],
        ...colouredLetters(a, [w], plain: plain),
      },
  ];

  final none = [for (final _ in answers) <String>{}];
  for (var round = 0; round < 40; round++) {
    final picks = <String>[];
    var seen = none;
    for (var t = 0; t < 150 && picks.length < count; t++) {
      final w = draw(k++);
      if (taken.contains(w) || picks.contains(w) || (skip?.call(w) ?? false)) {
        continue;
      }
      final next = with_(seen, w);
      if (next.any((l) => l.length > most)) continue;
      // (the last word colours something on a board that has nothing yet)
      if (picks.length == count - 1 && next.any((l) => l.isEmpty)) continue;
      picks.add(w);
      seen = next;
    }
    if (picks.length == count) return picks;
  }

  // little room: of many words, the one that adds the least each time
  int cost(List<Set<String>> seen) => seen.fold<int>(
    0,
    (n, l) =>
        n +
        100 * max<int>(0, l.length - most) +
        l.length +
        (l.isEmpty ? 50 : 0),
  );
  final picks = <String>[];
  var seen = none;
  while (picks.length < count) {
    String? best;
    List<Set<String>>? after;
    for (var t = 0; t < 4000 && (t < 1500 || best == null); t++) {
      final w = draw(k++);
      if (taken.contains(w) || picks.contains(w) || (skip?.call(w) ?? false)) {
        continue;
      }
      final next = with_(seen, w);
      if (after == null || cost(next) < cost(after)) {
        best = w;
        after = next;
      }
    }
    // (a list with fewer words than that)
    if (best == null) break;
    picks.add(best);
    seen = after!;
  }
  return picks;
}

/// Whether [given] keep to the limit on every board of [answers].
bool rescueFits(
  List<String> answers,
  List<String> given, {
  int most = rescueLetters,
  bool plain = false,
}) => answers.every((a) {
  final n = colouredLetters(a, given, plain: plain).length;
  return n >= 1 && n <= most;
});
