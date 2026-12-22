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

/// What is said of a letter no board says anything of.
const notGuessed = 'not guessed yet';

/// Shows [text] as the reason of key [ch], in a dialog.
void showKeyWhy(BuildContext context, String ch, String text) =>
    showHairlineDialog<void>(
      context,
      title: '${faceOf(ch)} · the key',
      children: [
        Text(
          text,
          key: const ValueKey('key-why'),
          style: const TextStyle(fontSize: 13, height: 1.5),
        ),
      ],
    );

String _tile(int r, int i) => 'guess ${r + 1}, place ${i + 1}';

/// What one board says of [ch], a line for each thing it says: its tiles in
/// [guesses] with their [marks], and the [hints] bought on it. [ruled] is
/// whether its key is grey because every letter of the word is found. Empty
/// when the board says nothing.
List<String> keyLines(
  String ch,
  List<String> guesses,
  List<List<Mark>> marks, {
  Iterable<HintPick> hints = const [],
  bool ruled = false,
  bool equation = false,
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
          right.add(_tile(r, i));
          found = true;
        case Mark.present:
          wrong.add(_tile(r, i));
          found = true;
        case Mark.absent:
          grey.add(_tile(r, i));
      }
    }
    // a grey copy beside a coloured one says there are no more copies
    if (found) {
      extra.addAll(grey);
    } else if (grey.isNotEmpty) {
      out.add('guess ${r + 1}');
    }
  }
  final noun = equation ? 'equation' : 'word';
  final mine = [
    for (final h in hints)
      if (h.letter == ch) h,
  ];
  final lines = [
    if (right.isNotEmpty) 'right place: ${right.join('; ')}',
    for (final h in mine)
      if (h.kind == HintKind.green) 'right place: place ${h.pos + 1}, a hint',
    if (wrong.isNotEmpty) 'wrong place: ${wrong.join('; ')}',
    if (mine.any((h) => h.kind == HintKind.yellow)) 'in the $noun: a hint',
    if (extra.isNotEmpty) 'a copy too many: ${extra.join('; ')}',
    if (out.isNotEmpty) 'not in the $noun: ${out.join('; ')}',
    if (mine.any((h) => h.kind == HintKind.grey)) 'not in the $noun: a hint',
  ];
  if (lines.isEmpty && ruled) {
    return [
      equation
          ? 'not in the equation: all its digits and signs are found'
          : 'not in the word: all its letters are found',
    ];
  }
  return lines;
}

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
  const how = 'worked out from the counts: ';
  if (facts.letters[ch] == Mark.absent) {
    final why = facts.whyOut(ch);
    return why == null ? 'not in the word' : 'not in the word\n$how$why';
  }
  const names = {
    Mark.correct: 'right place',
    Mark.present: 'wrong place',
    Mark.absent: 'grey',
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
  if (inWhy != null) parts.add('in the word\n$how$inWhy');
  for (final m in Mark.values) {
    for (final (r, i) in app[m]!) {
      // the sentence starts with the colour, which is said already
      final why = facts.why(r, i)?.replaceFirst('${names[m]}: ', '');
      parts.add(
        '${names[m]}: ${_tile(r, i)}${why == null ? '' : '\n$how$why'}',
      );
    }
    if (player[m]!.isNotEmpty) {
      parts.add(
        'you marked it ${names[m]}: '
        '${player[m]!.map((t) => _tile(t.$1, t.$2)).join('; ')}',
      );
    }
  }
  if (plain.isNotEmpty) parts.add('no colour yet: ${plain.join('; ')}');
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
