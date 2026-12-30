import 'package:flutter/material.dart';

import 'app_log.dart';
import 'diy.dart' show DiyPuzzle;
import 'daily.dart';
import 'equations.dart';
import 'game.dart';
import 'history.dart';
import 'liar_page.dart';
import 'modes.dart';
import 'multi_game.dart';
import 'versus_game.dart';
import 'words.dart';

/// A game finished on this phone as its own page, played back from the history
/// with its end sheet: nothing is scored, saved or counted again. Null when the
/// history cannot be turned into that page. [linkKey] is the identity of the
/// shared game that opens it (its senders are kept under it). [words] are the
/// guesses of a game that is not in the history.
Widget? playedGamePage(
  WordBank bank,
  History history,
  GameRow g, {
  required String linkKey,
  DiyPuzzle? diy,
  Duration? limit,
  VersusGame? versus,
  List<String>? words,
}) {
  try {
    final rows = [...history.guessesOf(g.id)]
      ..sort((a, b) => a.n.compareTo(b.n));
    words ??= [for (final r in rows) r.word];
    final answers = g.answers;
    // a blitz run cannot be played back as one game
    if (g.mode == GameMode.blitz) return null;
    if (words.isEmpty ||
        answers.length != (g.mode.multi ? g.mode.boards : 1) ||
        answers.any((a) => a.length != g.length)) {
      return null;
    }
    if (g.mode == GameMode.equations) {
      bank = Equations.bankOfGame(bank, g.daily, g.at);
    }
    bank = bank.onDayOf(g.daily, g.at);
    // (an answer since taken out of the list is still a guess of this game)
    for (final a in answers) {
      bank = bank.withWord(a);
    }
    // (liar has no limit on tries)
    if ((g.tries > 0 && words.length > g.tries && g.mode != GameMode.liar) ||
        words.any((w) => w.length != g.length || !bank.valid.contains(w)) ||
        (g.won && !answers.every(words.contains))) {
      return null;
    }
    // (a daily has its own rule for how its words were drawn)
    final draw = g.daily.isEmpty ? g.draw : null;
    if (g.mode == GameMode.liar) {
      return LiarPage(
        bank: bank,
        date: g.daily,
        answer: answers.single,
        practice: true,
        past: g.past,
        linkKey: linkKey,
        replay: words,
        played: g,
        versus: versus,
      );
    }
    return g.mode.multi
        ? MultiGamePage(
            bank: bank,
            daily: DailyMulti(
              g.daily,
              g.mode,
              answers,
              length: g.length,
              tries: g.tries,
            ),
            practice: true,
            linkKey: linkKey,
            draw: draw,
            replay: words,
            played: g,
            diy: diy,
            limit: limit,
            versus: versus,
          )
        : GamePage(
            bank: bank,
            mode: g.mode,
            daily: Daily(
              g.daily,
              answers.single,
              length: g.length,
              tries: g.mode == GameMode.mastermind && g.daily.isEmpty
                  ? 0
                  : g.tries,
            ),
            practice: true,
            linkKey: linkKey,
            draw: draw,
            replay: words,
            played: g,
            diy: diy,
            limit: limit,
            versus: versus,
          );
  } catch (e) {
    appLog.w('share', 'could not play a game back: ${e.runtimeType}');
    return null;
  }
}
