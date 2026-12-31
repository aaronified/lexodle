/// The boards of "spot the lie", with no screen: rows of liar against a hidden
/// word, where one set of lies, and only one, fits the accepted words.
library;

import 'dart:math';

import 'liar.dart';
import 'logic.dart';

/// The smallest and largest boards.
const spotMinRows = 3;
const spotMaxRows = 6;

/// How many of the likeliest answers the rows are drawn from.
const spotCommon = 500;

/// Words checked between two breaths, so the screen keeps drawing.
const _chunk = 1500;

/// A board: the hidden word, its rows, and how many accepted words fit them
/// (all of them with the same lies).
class SpotBoard {
  const SpotBoard(this.answer, this.rows, this.fits);
  final String answer;
  final List<LiarRow> rows;
  final int fits;
}

/// The tile of [row] that lies if [word] is the answer: the one tile where the
/// colours [word] would give differ from the shown ones. -1 when none or more
/// than one does, so [word] cannot be the answer.
int lieIfAnswer(String word, LiarRow row, {bool plain = false}) {
  final real = evaluate(word, row.guess, plain: plain);
  var at = -1;
  for (var i = 0; i < real.length; i++) {
    if (real[i] != row.shown[i]) {
      if (at >= 0) return -1;
      at = i;
    }
  }
  return at;
}

/// Whether every one of [fit] puts each row's lie on the same tile.
bool _agree(List<String> fit, List<LiarRow> rows, bool plain) {
  if (fit.isEmpty) return false;
  final first = [for (final r in rows) lieIfAnswer(fit.first, r, plain: plain)];
  for (final w in fit.skip(1)) {
    for (var i = 0; i < rows.length; i++) {
      if (lieIfAnswer(w, rows[i], plain: plain) != first[i]) return false;
    }
  }
  return true;
}

/// Draws a board of exactly [size] rows, or null when [attempts] draws gave
/// none (a short list) or [cancelled] said to stop.
///
/// Rows are added one at a time: an answer is drawn by [weights], then common
/// guesses of liar. From [spotMinRows] rows on, the first board on which every
/// word of [accepted] that still fits agrees on every lie is the board; it is
/// kept when it has [size] rows, else the draw starts over, and after
/// [spotMaxRows] rows too.
Future<SpotBoard?> makeSpotBoard({
  required List<String> answers,
  required List<int> weights,
  required List<String> accepted,
  required int size,
  required Random rng,
  bool plain = false,
  int attempts = 300,
  bool Function()? cancelled,
}) async {
  assert(size >= spotMinRows && size <= spotMaxRows);
  if (answers.isEmpty || accepted.isEmpty) return null;
  final common = answers.take(spotCommon).toList();
  final total = weights.fold<int>(0, (a, b) => a + b);
  String draw() {
    if (total <= 0) return answers[rng.nextInt(answers.length)];
    var at = rng.nextInt(total);
    for (var i = 0; i < answers.length; i++) {
      at -= weights[i];
      if (at < 0) return answers[i];
    }
    return answers.last;
  }

  bool stop() => cancelled?.call() ?? false;
  Future<void> breathe() => Future<void>.delayed(Duration.zero);

  for (var attempt = 0; attempt < attempts; attempt++) {
    final answer = draw();
    final rows = <LiarRow>[];
    var fit = accepted;
    var tries = 0;
    while (rows.length < size && tries++ < 200) {
      final guess = common[rng.nextInt(common.length)];
      if (guess == answer || rows.any((r) => r.guess == guess)) continue;
      final row = LiarRow.of(answer, guess, plain: plain);
      // a row with fewer than two colours tells too little to reason with
      if (row.lie == null ||
          row.shown.where((m) => m != Mark.absent).length < 2) {
        continue;
      }
      rows.add(row);
      final next = <String>[];
      for (var i = 0; i < fit.length; i += _chunk) {
        await breathe();
        if (stop()) return null;
        final end = min(i + _chunk, fit.length);
        for (var j = i; j < end; j++) {
          if (lieIfAnswer(fit[j], row, plain: plain) >= 0) next.add(fit[j]);
        }
      }
      fit = next;
      // (an open board is told from its first words that disagree)
      if (rows.length >= spotMinRows && _agree(fit, rows, plain)) {
        break;
      }
    }
    if (rows.length == size &&
        fit.contains(answer) &&
        _agree(fit, rows, plain)) {
      return SpotBoard(answer, rows, fit.length);
    }
    await breathe();
    if (stop()) return null;
  }
  return null;
}
