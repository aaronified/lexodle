/// Why a key of the keyboard is coloured as it is, for a long press on it
/// (issue #281): only what the boards already say, never the words that fit,
/// a chance or anything else of the solver. In a blind game it is also how
/// the app worked the colour out from the counts (`blind_obvious.dart`).
library;

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'blind_pencil.dart';
import 'equations.dart' show faceOf;
import 'hint_pick.dart';
import 'lex.dart' show HintKind;
import 'logic.dart' show Mark;
import 'ui.dart';
import 'l10n/tr.dart';

/// What is said of a letter no board says anything of.
String get notGuessed => tr.helpWhyNotGuessed;

/// Shows [text] as the reason of key [ch], in a dialog.
void showKeyWhy(BuildContext context, String ch, String text) =>
    showHairlineDialog<void>(
      context,
      title: tr.helpWhyTitle(faceOf(ch)),
      children: [
        Text(
          text,
          key: const ValueKey('key-why'),
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
      ],
    );

/// (the first [given] rows are words the game opened with, not guesses)
String _tile(int r, int i, [int given = 0]) => r < given
    ? tr.rescueWhyTile(r + 1, i + 1)
    : tr.helpWhyTile(r - given + 1, i + 1);

/// What one board says of [ch], a line for each thing it says: its tiles in
/// [guesses] with their [marks], and the [hints] bought on it. [ruled] is
/// whether its key is grey because every letter of the word is found. The first
/// [given] of the guesses are the words a rescue opened with. Empty when the
/// board says nothing.
List<String> keyLines(
  String ch,
  List<String> guesses,
  List<List<Mark>> marks, {
  Iterable<HintPick> hints = const [],
  bool ruled = false,
  bool equation = false,
  int given = 0,
}) {
  final right = <String>[], wrong = <String>[], extra = <String>[];
  final out = <String>[];
  for (var r = 0; r < guesses.length && r < marks.length; r++) {
    final grey = <String>[];
    var found = false;
    for (var i = 0; i < guesses[r].length && i < marks[r].length; i++) {
      if (guesses[r][i] != ch) continue;
      switch (marks[r][i]) {
        case Mark.correct:
          right.add(_tile(r, i, given));
          found = true;
        case Mark.present:
          wrong.add(_tile(r, i, given));
          found = true;
        case Mark.absent:
          grey.add(_tile(r, i, given));
      }
    }
    // a grey copy beside a coloured one says there are no more copies
    if (found) {
      extra.addAll(grey);
    } else if (grey.isNotEmpty) {
      out.add(
        r < given ? tr.rescueWhyGuess(r + 1) : tr.helpWhyGuess(r - given + 1),
      );
    }
  }
  final mine = [
    for (final h in hints)
      if (h.letter == ch) h,
  ];
  final lines = [
    if (right.isNotEmpty) tr.helpWhyRight(right.join('; ')),
    for (final h in mine)
      if (h.kind == HintKind.green) tr.helpWhyRightHint(h.pos + 1),
    if (wrong.isNotEmpty) tr.helpWhyWrong(wrong.join('; ')),
    if (mine.any((h) => h.kind == HintKind.yellow))
      equation ? tr.helpWhyInEquationHint : tr.helpWhyInWordHint,
    if (extra.isNotEmpty) tr.helpWhyExtra(extra.join('; ')),
    if (out.isNotEmpty)
      equation
          ? tr.helpWhyNotInEquationAt(out.join('; '))
          : tr.helpWhyNotInWordAt(out.join('; ')),
    if (mine.any((h) => h.kind == HintKind.grey))
      equation ? tr.helpWhyNotInEquationHint : tr.helpWhyNotInWordHint,
  ];
  if (lines.isEmpty && ruled) {
    return [equation ? tr.helpWhyAllEquation : tr.helpWhyAllWord];
  }
  return lines;
}

/// The colour a tile's reason starts with ("grey: "), said already.
final _colourPrefix = RegExp(r'^[^:]*:\s*');

/// The reason of key [ch] in a blind game: the tiles the app coloured, each
/// with the rule it applied to the counts, and the tiles the player marked
/// ([own], null for a plain one). With the colour logic off, [facts] is
/// [BlindFacts.none] and the player's marks are all there is.
String blindKeyWhy(
  String ch,
  List<String> guesses,
  BlindFacts facts,
  Mark? Function(int r, int i) own,
) {
  if (facts.letters[ch] == Mark.absent) {
    final why = facts.whyOut(ch);
    return why == null
        ? tr.helpWhyNotInWord
        : '${tr.helpWhyNotInWord}\n${tr.helpWhyFromCounts(why)}';
  }
  final names = {
    Mark.correct: tr.helpWhyRightPlace,
    Mark.present: tr.helpWhyWrongPlace,
    Mark.absent: tr.helpWhyGrey,
  };
  final app = {for (final m in Mark.values) m: <(int, int)>[]};
  final player = {for (final m in Mark.values) m: <(int, int)>[]};
  final plain = <String>[];
  for (var r = 0; r < guesses.length; r++) {
    for (var i = 0; i < guesses[r].length; i++) {
      if (guesses[r][i] != ch) continue;
      final settled = facts.tile(r, i);
      final mine = settled == null ? own(r, i) : null;
      if (settled != null) {
        app[settled]!.add((r, i));
      } else if (mine != null) {
        player[mine]!.add((r, i));
      } else {
        plain.add(_tile(r, i));
      }
    }
  }
  final parts = <String>[];
  // in the word by the counts, with no tile of it settled as such
  final inWhy =
      facts.letters[ch] == Mark.present &&
          app[Mark.correct]!.isEmpty &&
          app[Mark.present]!.isEmpty
      ? facts.whyIn(ch)
      : null;
  if (inWhy != null) {
    parts.add('${tr.helpWhyInWord}\n${tr.helpWhyFromCounts(inWhy)}');
  }
  for (final m in Mark.values) {
    for (final (r, i) in app[m]!) {
      // the sentence starts with the colour, which is said already
      final why = facts.why(r, i)?.replaceFirst(_colourPrefix, '');
      parts.add(
        '${names[m]}: ${_tile(r, i)}'
        '${why == null ? '' : '\n${tr.helpWhyFromCounts(why)}'}',
      );
    }
    if (player[m]!.isNotEmpty) {
      parts.add(
        tr.helpWhyMarked(
          names[m]!,
          player[m]!.map((t) => _tile(t.$1, t.$2)).join('; '),
        ),
      );
    }
  }
  if (plain.isNotEmpty) parts.add(tr.helpWhyNoColour(plain.join('; ')));
  return parts.isEmpty ? notGuessed : parts.join('\n\n');
}

/// Runs [text] and shows it for key [ch]; what goes wrong is logged.
void explainKey(BuildContext context, String ch, String Function() text) {
  try {
    showKeyWhy(context, ch, text());
  } catch (e) {
    appLog.w('keyboard', 'could not explain a key: ${e.runtimeType}');
  }
}
