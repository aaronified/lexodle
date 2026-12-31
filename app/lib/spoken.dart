import 'package:flutter/widgets.dart';

import 'equations.dart' show faceOf;
import 'guess_input.dart' show GuessInput;
import 'logic.dart';
import 'l10n/tr.dart';

/// What a screen reader says of the boards and the keys (#343): a row of a
/// board is one sentence, not a letter at a time, and the colours are said by
/// what they mean ("right place", "wrong place", "not in").

/// What the colour [m] of a tile means.
String markWords(Mark m) => switch (m) {
  Mark.correct => tr.sharedMarkRight,
  Mark.present => tr.sharedMarkWrong,
  Mark.absent => tr.sharedMarkAbsent,
};

/// A guess made, as one sentence: "guess 1, after: a right place, f not in, t
/// wrong place, e not in, r not in". [n] counts from one; a tile with no mark
/// (a blind game's) is only its letter. [board] comes first in the games of
/// several boards, and [counts] are a blind row's right and wrong places.
String guessRowLabel(
  int n,
  String word,
  List<Mark?> marks, {
  String board = '',
  (int right, int wrong)? counts,
}) {
  var row = tr.sharedSpokenGuess(
    n,
    word.split('').map(faceOf).join(),
    tilesLabel(word, marks),
  );
  if (counts != null) {
    row = tr.sharedSpokenCounts(row, counts.$1, counts.$2);
  }
  return board.isEmpty ? row : tr.sharedSpokenBoard(board, row);
}

/// A row a rescue opens with, as [guessRowLabel] says a guess: "given word 1,
/// after: a right place, ...". [n] counts from one.
String givenRowLabel(int n, String word, List<Mark> marks) =>
    tr.rescueSpokenGiven(
      n,
      word,
      [for (final (i, m) in marks.indexed) '${word[i]} ${markWords(m)}']
          .join(', '),
    );

/// The tiles of [word], one after the other: "c grey, r in the word".
String tilesLabel(String word, List<Mark?> marks) => [
  for (var i = 0; i < word.length; i++)
    [
      faceOf(word[i]),
      if (i < marks.length && marks[i] != null) markWords(marks[i]!),
    ].join(' '),
].join(', ');

/// The row being typed: "typing: a, b, blank, u, t; cursor on 3". A slot not
/// reached yet is "empty"; the cursor is left out when the row is full.
String typedRowLabel(GuessInput input, {String board = ''}) {
  final slots = input.slots;
  final what = slots.every((s) => s.isEmpty)
      ? tr.sharedSpokenNothing
      : [
          for (final s in slots)
            s.isEmpty
                ? tr.sharedSpokenEmpty
                : s == GuessInput.blank
                ? tr.sharedKeyBlank
                : faceOf(s),
        ].join(', ');
  final row = input.cursor < input.length
      ? tr.sharedSpokenTypingCursor(what, input.cursor + 1)
      : tr.sharedSpokenTyping(what);
  return board.isEmpty ? row : tr.sharedSpokenBoard(board, row);
}

/// A key of the keyboard: its letter, and what the game has said of it ("e,
/// not in the word"). [boards] are what each board of a quartet says.
String keyLabel(String face, {Mark? mark, List<Mark?>? boards}) {
  String words(Mark m) =>
      m == Mark.absent ? tr.sharedMarkAbsentWord : markWords(m);
  return [
    face,
    if (mark != null) words(mark),
    if (boards != null)
      for (final (i, m) in boards.indexed)
        if (m != null) tr.sharedSpokenBoardState(i + 1, words(m)),
  ].join(', ');
}

/// One row of a board as one stop of a screen reader, saying [label]; its
/// tiles are not read one by one. With no [label] (a row not reached yet) it
/// is not read at all. Every row is wrapped the same way whatever it says, so
/// its tiles keep their place in the tree, and the flips that run in them.
class SpokenRow extends StatelessWidget {
  const SpokenRow({super.key, required this.label, required this.child});
  final String? label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
    container: label != null,
    label: label,
    excludeSemantics: true,
    child: child,
  );
}
