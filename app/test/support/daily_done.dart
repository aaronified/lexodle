import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';

/// Today's daily of [mode], finished on this device: the app asks for today's
/// leaderboard only then, as the server gives it to nobody else.
void finishDaily(
  AppState state, {
  String lang = 'en',
  GameMode mode = GameMode.classic,
}) => state.recordHistory(
  lang: lang,
  mode: mode,
  length: 5,
  tries: 6,
  pool: 10,
  answers: ['slate'],
  won: true,
  daily: dailyDate(),
  guesses: const [
    GuessRow(game: 0, n: 0, word: 'crane'),
    GuessRow(game: 0, n: 1, word: 'slate'),
  ],
);
