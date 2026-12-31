import 'package:flutter/material.dart';

import 'app_log.dart';
import 'daily.dart';
import 'equations.dart';
import 'geography.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'blitz_page.dart' show blitzHistoryPage;
import 'liar_page.dart';
import 'modes.dart';
import 'motion.dart';
import 'replay.dart';
import 'routes.dart';
import 'words.dart';

/// Opens the review of the game [g] kept in the history, rebuilt from its
/// guesses (the way the history list does it). Returns why it could not, or
/// null when it did (or when the game has nothing to review).
Future<String?> openGameReview(
  BuildContext context,
  History history,
  GameRow g,
  Language lang,
) async {
  // (a practice game timed out before any guess has nothing to review)
  if (history.guessesOf(g.id).isEmpty) return null;
  final navigator = Navigator.of(context);
  try {
    // liar and blitz have no skill to step through: each has its own page
    if (!g.mode.scored) {
      final bank = await WordBank.load(lang);
      if (!navigator.mounted) return null;
      await navigator.push<void>(
        AppPageRoute<void>(
          builder: (_) => g.mode == GameMode.liar
              ? LiarPage(
                  bank: bank.withWord(g.answers.single),
                  date: g.daily,
                  answer: g.answers.single,
                  practice: true,
                  past: g.past,
                  replay: [for (final r in history.guessesOf(g.id)) r.word],
                  played: g,
                )
              : blitzHistoryPage(bank, history, g),
        ),
      );
      return null;
    }
    final bank = g.mode == GameMode.themed
        ? await Geography.load(lang)
        : g.mode == GameMode.equations
        ? await Equations.load(lang)
        : await WordBank.load(lang);
    final record = reviewRecordOf(bank, history, g);
    if (!navigator.mounted) return null;
    await navigator.pushNamed(Routes.review, arguments: record);
    return null;
  } catch (e) {
    appLog.w('review', 'could not rebuild a game: ${e.runtimeType}');
    return tr.homeCouldNotRebuild;
  }
}

/// Opens the analysis of another player's game [g] ([guesses], in [bank]),
/// named for them. The one way in to it, whatever the analysis looks like.
/// Returns why it could not, or null when it did.
Future<String?> openTheirReview(
  BuildContext context,
  WordBank bank,
  GameRow g,
  List<String> guesses, {
  required String name,
}) async {
  try {
    final rows = [
      for (final (n, word) in guesses.indexed)
        GuessRow(game: 0, n: n, word: word),
    ];
    await Navigator.pushNamed(
      context,
      Routes.review,
      arguments: g.mode.multi
          ? replayMulti(bank, g, rows, theirName: name)
          : replayClassic(bank, g, rows, theirName: name),
    );
    return null;
  } catch (e) {
    appLog.w('review', 'could not open a player\'s game: ${e.runtimeType}');
    return tr.homeCouldNotRebuild;
  }
}

/// The review of [g], rebuilt from its guesses in [bank]: a GameRecord, or a
/// MultiRecord for a quartet or a relay race (what Routes.review opens).
Object reviewRecordOf(WordBank bank, History history, GameRow g) {
  final rows = history.guessesOf(g.id);
  return !g.mode.multi
      ? replayClassic(bank, g, rows)
      : replayMulti(bank, g, rows);
}

/// How a day of a daily already played on this phone opens, as it ended: its
/// own save when it has one, or else played back from the history. Null when
/// the day was not played here (nothing finished is kept for it).
DailyDay? keptDailyDay(String lang, GameMode mode, String date) {
  try {
    final entry = appState.dailyFor(lang, date, mode);
    if (entry != null && entry.over) return DailyDay(mode, date);
    final kept = dailyGamesOf(appState.history, lang, mode)[date];
    if (kept == null) return null;
    final words = [for (final r in appState.history.guessesOf(kept.id)) r.word];
    if (words.isEmpty) return null;
    return DailyDay(
      mode,
      date,
      answers: kept.answers,
      given: kept.given,
      replay: words,
      length: kept.length,
      tries: kept.tries,
      past: kept.past && !kept.unscored,
    );
  } catch (e) {
    appLog.w('review', 'could not find a day kept: ${e.runtimeType}');
    return null;
  }
}

/// The games kept for the dailies of [mode] in [lang], by date: where a day has
/// several, the one that was the day's own daily, the latest.
Map<String, GameRow> dailyGamesOf(History history, String lang, GameMode mode) {
  final out = <String, GameRow>{};
  try {
    for (final g in history.games) {
      if (g.daily.isEmpty || g.lang != lang || g.mode != mode) continue;
      final best = out[g.daily];
      if (best == null ||
          (!best.countsAsDaily && g.countsAsDaily) ||
          (best.countsAsDaily == g.countsAsDaily && g.at >= best.at)) {
        out[g.daily] = g;
      }
    }
  } catch (e) {
    appLog.w('review', 'could not list the daily games: ${e.runtimeType}');
  }
  return out;
}
