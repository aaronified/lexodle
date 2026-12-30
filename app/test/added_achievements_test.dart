import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Achievements of duo, liar and blitz: as a game is played, and rebuilt from
/// the history.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
  });

  GameResult game(
    GameMode mode, {
    int used = 5,
    bool won = true,
    bool caught = false,
    BlitzTally? run,
    int ms = 100000,
  }) => GameResult(
    lang: 'en',
    length: 5,
    tries: dailyTriesOf(mode),
    used: used,
    won: won,
    pool: 2000,
    mode: mode,
    ms: ms,
    liesCaught: caught,
    run: run,
  );

  /// The levels of [id] earned.
  int level(String id) => [
    for (var i = 0; i < 4; i++)
      if (appState.earnedAnywhere(id, i)) i,
  ].length;

  test('duo has its own, and leaves those of the quartet alone', () {
    appState.recordGame(game(GameMode.duo, used: 4));
    expect(level('duo_wins'), 1);
    expect(level('duo_twin'), 1);
    expect(level('duo_fast'), 3);
    expect(level('duo_last'), 0);
    expect(level('quartet_wins'), 0);
    appState.recordGame(game(GameMode.duo, used: 7));
    expect(level('duo_last'), 1);
    appState.recordGame(game(GameMode.duo, used: 7));
    expect(level('duo_win_streak'), 1);
  });

  test('liar counts the lies caught', () {
    appState.recordGame(game(GameMode.liar, used: 6, caught: true));
    expect(level('liar_wins'), 1);
    expect(level('liar_quick'), 1);
    expect(level('liar_caught'), 1);
    appState.recordGame(game(GameMode.liar, used: 9));
    appState.recordGame(game(GameMode.liar, caught: true));
    appState.recordGame(game(GameMode.liar, caught: true));
    expect(level('liar_catch_streak'), 0);
    appState.recordGame(game(GameMode.liar, caught: true));
    expect(level('liar_catch_streak'), 1);
  });

  test('blitz counts words, not games', () {
    BlitzTally run(int n, {int missed = 0, int quick = 0, int? fastest}) =>
        (solved: n, missed: missed, quick: quick, fastest: fastest);
    appState.recordGame(
      game(GameMode.blitz, used: 20, run: run(6, quick: 1, fastest: 19000)),
    );
    expect(level('blitz_words'), 0);
    expect(level('blitz_run'), 2);
    expect(level('blitz_quick'), 1);
    expect(level('blitz_time'), 2);
    expect(level('blitz_clean'), 1);
    appState.recordGame(
      game(GameMode.blitz, used: 20, run: run(5, missed: 1)),
    );
    expect(level('blitz_words'), 1);
    expect(level('blitz_win_streak'), 0);
    appState.recordGame(game(GameMode.blitz, used: 20, run: run(5)));
    expect(level('blitz_win_streak'), 1);
    // a short run ends the row of good ones
    appState.recordGame(game(GameMode.blitz, used: 8, run: run(1)));
    appState.recordGame(game(GameMode.blitz, used: 20, run: run(5)));
    appState.recordGame(game(GameMode.blitz, used: 20, run: run(5)));
    expect(level('blitz_win_streak'), 1);
  });

  test('the history keeps what they are rebuilt from', () {
    final h = appState.history;
    h.add(
      at: DateTime(2027, 1, 10).millisecondsSinceEpoch,
      lang: 'en',
      mode: GameMode.liar,
      length: 5,
      tries: 20,
      pool: 2000,
      answers: const ['crane'],
      won: true,
      guesses: const [
        GuessRow(game: 0, n: 0, word: 'slate', fits: true),
        GuessRow(game: 0, n: 1, word: 'crane'),
      ],
    );
    h.add(
      at: DateTime(2027, 1, 10).millisecondsSinceEpoch,
      lang: 'en',
      mode: GameMode.blitz,
      length: 5,
      tries: 6,
      pool: 2000,
      answers: const ['crane', 'clamp', 'moist'],
      won: true,
      guesses: const [
        GuessRow(game: 0, n: 0, word: 'crane', ms: 5000),
        GuessRow(game: 0, n: 1, word: 'crimp', ms: 5000),
        GuessRow(game: 0, n: 2, word: 'clamp', ms: 3000),
      ],
    );
    expect(h.blitzBest('en', 5), 2);
    expect(h.blitzBest('fr', 5), 0);
    appState.rebuildAchievements();
    expect(level('liar_caught'), 1);
    expect(level('blitz_quick'), 1);
    expect(level('blitz_time'), 4);
  });
}
