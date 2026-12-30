import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/merge.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/saved_words.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

GameRow play(
  AppState s,
  int at, {
  String answer = 'slate',
  bool won = true,
  String daily = '',
  GameMode mode = GameMode.classic,
  String lang = 'en',
  bool past = false,
}) {
  final words = ['crane', 'moist', 'pudgy', if (won) answer];
  final row = s.history.add(
    at: at,
    lang: lang,
    mode: mode,
    length: 5,
    tries: 6,
    pool: 3000,
    answers: [answer],
    won: won,
    daily: daily,
    past: past,
    guesses: [
      for (var i = 0; i < words.length; i++)
        GuessRow(game: 0, n: i, word: words[i], skill: 60, before: 9, after: 5),
    ],
  );
  s.stats
    ..played += 1
    ..wins += won ? 1 : 0;
  return row;
}

/// What [s] holds, through the text of a backup, as a device would send it.
Backup held(AppState s) => parseBackup(backupToText(s));

List<String> keysOf(Backup b) => [for (final g in b.history!.games) gameKey(g)];

/// The parts of [b] that both devices must agree on.
String agreed(Backup b) => jsonEncode({
  'history': b.history!.toJson(),
  'stats': [b.stats.played, b.stats.wins, b.stats.streak, b.stats.bestStreak],
  'dailies': {
    for (final l in b.languages!.keys.toList()..sort())
      l: [
        {
          for (final d in b.languages![l]!.dailyLog!.keys.toList()..sort())
            d: b.languages![l]!.dailyLog![d],
        },
        b.languages![l]!.dailyBest,
      ],
  },
  'lex': [b.lex!.balance, b.lex!.freeHints],
});

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  group('the game ID', () {
    test('is the same whatever number the device gave the game', () {
      final a = AppState(), b = AppState();
      play(b, 500, answer: 'mango');
      final x = play(a, 1000), y = play(b, 1000);
      expect(x.id, isNot(y.id));
      expect(gameKey(x), gameKey(y));
    });

    test('survives a backup', () {
      final s = AppState();
      final key = gameKey(play(s, 1000));
      expect(keysOf(held(s)), [key]);
    });

    test('tells apart games that differ in time, language, mode or answer', () {
      final s = AppState();
      final keys = {
        gameKey(play(s, 1000)),
        gameKey(play(s, 1001)),
        gameKey(play(s, 1000, lang: 'fr')),
        gameKey(play(s, 1000, mode: GameMode.lockdown)),
        gameKey(play(s, 1000, answer: 'mango')),
      };
      expect(keys, hasLength(5));
    });
  });

  group('games', () {
    test('of both are kept, oldest first, with their guesses', () {
      final a = AppState(), b = AppState();
      play(a, 1000);
      play(a, 3000, answer: 'mango');
      play(b, 2000, answer: 'tiger', won: false);
      final m = mergeBackups(held(a), held(b)).history!;
      expect([for (final g in m.games) g.at], [1000, 2000, 3000]);
      expect([for (final g in m.games) g.id], [0, 1, 2]);
      expect(
        [for (final r in m.guessesOf(1)) r.word],
        ['crane', 'moist', 'pudgy'],
      );
      expect(m.guessesOf(2).last.word, 'mango');
      expect(m.dirtyMonths, isNotEmpty);
    });

    test('on both are kept once', () {
      final a = AppState(), b = AppState();
      play(a, 1000);
      play(b, 1000);
      play(b, 2000);
      final m = mergeBackups(held(a), held(b));
      expect(m.history!.games, hasLength(2));
      expect(m.stats.played, 2);
      expect(m.stats.wins, 2);
    });

    test('come out the same from either device, and joining again changes '
        'nothing', () {
      final a = AppState(), b = AppState();
      play(a, 1000, daily: '2026-12-01');
      play(a, 4000, won: false);
      a.recordDaily('2026-12-01', dailySolved, lang: 'en');
      a.lex.balance = 40;
      play(b, 900, daily: '2026-12-01', won: false);
      play(b, 5000, daily: '2026-12-02');
      b.recordDaily('2026-12-01', dailyMissed, lang: 'en');
      b.recordDaily('2026-12-02', dailySolved, lang: 'en');
      b.lex.balance = 15;
      final x = held(a), y = held(b);
      final ab = mergeBackups(x, y), ba = mergeBackups(y, x);
      expect(agreed(ab), agreed(ba));
      expect(agreed(mergeBackups(ab, y)), agreed(ab));
      expect(agreed(mergeBackups(x, ab)), agreed(ab));
    });

    test('join the same way in any order of three devices', () {
      final states = [AppState(), AppState(), AppState()];
      for (var i = 0; i < 3; i++) {
        play(states[i], 1000 - i, daily: '2026-12-01');
        play(states[i], 2000 + i);
      }
      final [x, y, z] = [for (final s in states) held(s)];
      final one = mergeBackups(mergeBackups(x, y), z);
      final two = mergeBackups(x, mergeBackups(z, y));
      expect(one.history!.toJson(), two.history!.toJson());
      expect(one.stats.played, two.stats.played);
    });

    test('stop at the cap, and the oldest go', () {
      final a = AppState(), b = AppState();
      a.history = History(
        games: [
          for (var i = 0; i < historyCap; i++)
            GameRow(
              id: i,
              at: 10 + i,
              lang: 'en',
              mode: GameMode.classic,
              length: 5,
              tries: 6,
              pool: 1,
              answers: const ['slate'],
              won: true,
            ),
        ],
        // (a scored game with no guesses is refused as damaged)
        guesses: [
          for (var i = 0; i < historyCap; i++)
            GuessRow(game: i, n: 0, word: 'slate'),
        ],
      );
      play(b, 1);
      play(b, 1000000);
      final m = mergeBackups(held(a), held(b)).history!;
      expect(m.games, hasLength(historyCap));
      expect(m.games.first.at, 11);
      expect(m.games.last.at, 1000000);
    });
  });

  group('a daily played on both', () {
    test('counts as the first one finished', () {
      final a = AppState(), b = AppState();
      play(a, 2000, daily: '2026-12-01');
      a.recordDaily('2026-12-01', dailySolved, lang: 'en');
      play(b, 1000, daily: '2026-12-01', won: false);
      b.recordDaily('2026-12-01', dailyMissed, lang: 'en');
      final m = mergeBackups(held(a), held(b));
      expect([for (final g in m.history!.games) g.unscored], [false, true]);
      expect(m.history!.scoredGames.single.won, isFalse);
      expect(m.languages!['en']!.dailyLog, {'2026-12-01': dailyMissed});
    });

    test('leaves the dailies of other modes, languages and days alone', () {
      final a = AppState(), b = AppState();
      play(a, 1000, daily: '2026-12-01');
      play(b, 1100, daily: '2026-12-01', lang: 'fr');
      play(b, 1200, daily: '2026-12-01', mode: GameMode.lockdown);
      play(b, 1300, daily: '2026-12-02');
      // (that day's puzzle from a link is an ordinary game)
      play(b, 1400, daily: '2026-12-01', past: true);
      final m = mergeBackups(held(a), held(b));
      expect(m.history!.scoredGames, hasLength(5));
    });

    test('joins two halves of a streak', () {
      final a = AppState(), b = AppState();
      for (final (s, day, at) in [
        (a, '2026-12-01', 1000),
        (b, '2026-12-02', 2000),
        (a, '2026-12-03', 3000),
      ]) {
        play(s, at, daily: day);
        s.recordDaily(day, dailySolved, lang: 'en');
      }
      final en = mergeBackups(held(a), held(b)).languages!['en']!;
      expect(en.dailyLog, hasLength(3));
      expect(en.dailyBest, 3);
    });

    test('keeps the calendar of the other modes too', () {
      final a = AppState(), b = AppState();
      a.recordDaily(
        '2026-12-01',
        dailySolved,
        lang: 'en',
        mode: GameMode.lockdown,
      );
      b.recordDaily(
        '2026-12-02',
        dailyDouble,
        lang: 'en',
        mode: GameMode.lockdown,
      );
      final (log, best) = mergeBackups(
        held(a),
        held(b),
      ).languages!['en']!.dailyModes[GameMode.lockdown.name]!;
      expect(log, {'2026-12-01': dailySolved, '2026-12-02': dailyDouble});
      expect(best, 2);
    });
  });

  group('counts', () {
    test('include games no history holds any more, once', () {
      final a = AppState(), b = AppState();
      play(a, 1000);
      play(b, 2000);
      a.stats
        ..played += 10
        ..wins += 7;
      b.stats
        ..played += 4
        ..wins += 4;
      final m = mergeBackups(held(a), held(b));
      expect(m.stats.played, 12);
      expect(m.stats.wins, 9);
    });

    test('never go down when a second daily loses its score', () {
      final a = AppState(), b = AppState();
      play(a, 2000, daily: '2026-12-01');
      play(b, 1000, daily: '2026-12-01', won: false);
      final m = mergeBackups(held(a), held(b));
      expect(m.stats.played, greaterThanOrEqualTo(1));
      expect(m.stats.wins, 1);
      expect(m.stats.wins, lessThanOrEqualTo(m.stats.played));
    });

    test('of achievements are the higher of the two', () {
      final a = AppState(), b = AppState();
      a.ach['wins'] = AchState(times: 1, dates: ['2026-10-01'], value: 3);
      b.ach['wins'] = AchState(
        times: 2,
        dates: ['2026-10-02', '2026-10-09'],
        value: 30,
      );
      a.ach['dailies'] = AchState(value: 4);
      b.ach['dailies'] = AchState(value: 2);
      for (final m in [
        mergeBackups(held(a), held(b)),
        mergeBackups(held(b), held(a)),
      ]) {
        final en = m.languages!['en']!.achievements;
        expect(en['wins']!.times, 2);
        expect(en['dailies']!.value, 4);
      }
    });

    test('add up once the joined games are worked out again', () {
      final a = AppState(), b = AppState();
      for (var i = 0; i < 3; i++) {
        play(a, 1000 + i);
        play(b, 2000 + i, answer: 'mango');
      }
      final m = mergeBackups(held(a), held(b));
      final s = AppState()
        ..restore(
          settings: m.settings,
          stats: m.stats,
          ach: m.achievements,
          languages: m.languages,
          history: m.history,
          learn: m.learn,
          words: m.words,
          collected: m.collected,
          lex: m.lex,
          linkGames: m.linkGames,
        )
        ..rebuildAchievements();
      expect(s.stats.played, 6);
      expect(s.achOf('en')['wins']!.value, 6);
    });
  });

  test('lex: joined before, what was spent since stays spent', () {
    final a = AppState(), b = AppState();
    a.lex.balance = 75; // (both had 100: 25 were spent here)
    b.lex.balance = 110;
    final m = mergeBackups(held(a), held(b), lexBase: 100);
    expect(m.lex!.balance, 85);
    a.lex.balance = 250;
    expect(mergeBackups(held(a), held(b), lexBase: 0).lex!.balance, 250);
  });

  test('lex: the larger balance is kept, and nothing is paid twice', () {
    final a = AppState(), b = AppState();
    a.lex = Lex.fromJson({
      'balance': 40,
      'free': 0,
      'activated': true,
      'paid': {'en|wins': '2026-12-01|3|3'},
    });
    b.lex = Lex.fromJson({
      'balance': 90,
      'free': 1,
      'paid': {'en|wins': '2026-11-01|5|5', 'en|quick': '2026-12-01|2|2'},
    });
    for (final m in [
      mergeBackups(held(a), held(b)),
      mergeBackups(held(b), held(a)),
    ]) {
      expect(m.lex!.balance, 90);
      expect(m.lex!.freeHints, 0);
      expect(m.lex!.activated, isTrue);
      expect(m.lex!.toJson()['paid'], {
        'en|wins': '2026-12-01|3|3',
        'en|quick': '2026-12-01|2|2',
      });
    }
  });

  test('learning: events of both, by day, one on both kept once', () {
    LearnEvent event(String date, int right) => LearnEvent(
      kind: LearnKind.closing,
      language: 'en',
      length: 5,
      date: date,
      questions: 10,
      right: right,
      avgSkill: 50,
    );
    final a = AppState(), b = AppState();
    a.learnLog = LearnLog([
      event('2026-12-01', 5),
      event('2026-12-01', 5),
      event('2026-12-03', 6),
    ]);
    b.learnLog = LearnLog([event('2026-12-01', 5), event('2026-12-02', 7)]);
    final log = mergeBackups(held(a), held(b)).learn!;
    expect(
      [for (final e in log.events) (e.date, e.right)],
      [
        ('2026-12-01', 5),
        ('2026-12-01', 5),
        ('2026-12-02', 7),
        ('2026-12-03', 6),
      ],
    );
  });

  test('collected words and places are joined', () {
    final a = AppState(), b = AppState();
    a.collection.addWord('en', 'slate');
    b.collection
      ..addWord('en', 'mango')
      ..addWord('fr', 'livre')
      ..addPlace('paris');
    final c = mergeBackups(held(a), held(b)).collected!;
    expect(c.wordsOf('en'), unorderedEquals(['slate', 'mango']));
    expect(c.wordsOf('fr'), ['livre']);
    expect(c.places, ['paris']);
  });

  test('settings and saved words stay as they are here', () {
    final a = AppState()..length = 6, b = AppState()..length = 7;
    b.savedWords = SavedWords();
    b.saveWord('en', 'mango', null);
    final m = mergeBackups(held(a), held(b));
    expect(m.settings['length'], 6);
    expect(m.words!.contains('en', 'mango'), isFalse);
  });

  test('a game counted from a link points at its row in the joined games', () {
    final a = AppState(), b = AppState();
    play(a, 1000);
    final g = play(b, 500, answer: 'mango');
    a.linkGames = LinkGames(counted: {'lost': LinkGames.noRow}, made: {'mine'});
    b.linkGames = LinkGames(counted: {'link': g.id});
    final m = mergeBackups(held(a), held(b));
    expect(m.linkGames!.counted['lost'], LinkGames.noRow);
    expect(m.linkGames!.made, {'mine'});
    final row = m.history!.byId(m.linkGames!.counted['link']!)!;
    expect(row.answers, ['mango']);
  });

  test('a finished game is stamped with the checked time, not the device '
      'clock', () {
    addTearDown(TrustedClock.reset);
    TrustedClock.deviceNow = () => DateTime.utc(2026, 12, 5, 9);
    final s = AppState();
    final id = s.recordHistory(
      lang: 'en',
      mode: GameMode.classic,
      length: 5,
      tries: 6,
      pool: 3000,
      answers: const ['slate'],
      won: true,
      guesses: const [],
    );
    expect(
      s.history.byId(id)!.at,
      DateTime.utc(2026, 12, 5, 9).millisecondsSinceEpoch,
    );
  });
}
