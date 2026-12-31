import 'daily.dart' show dailyClock;
import 'history.dart';
import 'main.dart';
import 'modes.dart';
import 'players.dart' show resultOf;
import 'versus_game.dart';
import 'words.dart';

/// Ends a game of a bank for adults ([WordBank.adult]), of which nothing is
/// kept: no history, count, achievement, playstyle or collected word. Only the
/// others of a versus are told how it went, and [linkKey] that it was played.
void endUnkept(
  WordBank bank, {
  required GameMode mode,
  required int length,
  required int tries,
  required List<String> answers,
  required bool won,
  required List<GuessRow> guesses,
  Map<String, Object?> extra = const {},
  VersusGame? versus,
  String? linkKey,
}) {
  // (one with no guess in it went as it ended: see VersusGame.ended)
  if (guesses.isNotEmpty) {
    final row = GameRow(
      id: 0,
      at: dailyClock().toUtc().millisecondsSinceEpoch,
      lang: bank.language.code,
      mode: mode,
      length: length,
      tries: tries,
      pool: bank.answers(length).length,
      answers: answers,
      won: won,
    );
    versus?.recorded(resultOf(row, guesses, extra: extra));
  }
  if (linkKey != null) appState.countLinkGame(linkKey, null);
}
