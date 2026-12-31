import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/players.dart';
import 'package:lexodle/playstyle.dart';
import 'package:lexodle/stats.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const classic = GameMode.classic;
  late FakeServer server;
  late AppState state;
  late Sync sync;
  late Players players;
  late SocialStats stats;
  final said = <String, List<Map<String, dynamic>>>{};

  void answer(String route, Object Function(Map<String, dynamic> b) a) =>
      server.others[route] = (b) {
        (said[route] ??= []).add(b);
        return a(b);
      };

  Future<void> settle() async {
    do {
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
    } while (sync.status == SyncStatus.syncing);
  }

  SocialStats fresh() {
    final s = SocialStats(sync, state, players);
    addTearDown(s.dispose);
    return s;
  }

  setUp(() async {
    said.clear();
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    Sync.clientFactory = server.client;
    state = AppState();
    sync = Sync(state, wait: Duration.zero);
    players = Players(sync, state);
    answer('PUT /v1/styles', (_) => {});
    answer('PUT /v1/medals', (_) => {});
    addTearDown(() {
      players.dispose();
      sync.dispose();
    });
    stats = fresh();
    await stats.start();
    await sync.start();
  });

  Future<void> signIn([String who = 'me']) async {
    final r = await sync.signIn(idToken(who));
    if (r == SignInResult.askGames) sync.addGames();
    await settle();
  }

  void play() => state.recordHistory(
    lang: 'en',
    mode: classic,
    length: 5,
    tries: 6,
    pool: 3000,
    answers: const ['slate'],
    won: true,
    daily: '',
    guesses: const [
      GuessRow(
        game: 0,
        n: 0,
        word: 'crane',
        skill: 60,
        luck: 10,
        risk: 80,
        before: 90,
        after: 8,
      ),
      GuessRow(
        game: 0,
        n: 1,
        word: 'slate',
        skill: 70,
        luck: -4,
        risk: 20,
        before: 8,
        after: 1,
        fits: true,
      ),
    ],
  );

  test('the today tab: friends, and the share of who played', () async {
    answer(
      'GET /v1/today',
      (_) => {
        'players': 8,
        'dailies': {
          'classic': {'friends': 2, 'done': 6},
          'aModeOfLater': {'friends': 1, 'done': 1},
        },
      },
    );
    await stats.loadDay('en');
    expect(stats.day('en'), isNull, reason: 'signed out: nothing is asked');
    expect(said['GET /v1/today'], isNull);

    await signIn();
    await stats.loadDay('en');
    expect(said['GET /v1/today']!.single, {'lang': 'en', 'day': dailyDate()});
    final day = stats.day('en')!;
    expect(day.friends(classic), 2);
    expect(day.share(classic), .75);
    // (a daily nobody finished)
    expect(day.friends(GameMode.duo), 0);
    expect(day.share(GameMode.duo), 0);
    expect(stats.day('fr'), isNull);

    // an answer just given is not asked for again
    await stats.loadDay('en');
    expect(said['GET /v1/today'], hasLength(1));
  });

  test('too few players: the friends only', () async {
    answer(
      'GET /v1/today',
      (_) => {
        'dailies': {
          'classic': {'friends': 1},
        },
      },
    );
    await signIn();
    await stats.loadDay('en');
    expect(stats.day('en')!.friends(classic), 1);
    expect(stats.day('en')!.share(classic), isNull);
  });

  test('what the results of a daily add up to', () async {
    answer(
      'GET /v1/stats',
      (_) => {
        'everyone': {
          'players': 5,
          'played': 5,
          'solved': 4,
          'mean': 3.5,
          'scores': [
            [3, 2],
            [4, 2],
            [null, 1],
          ],
          'skill': 70,
          'luck': -1.5,
          'risk': null,
        },
        'friends': null,
      },
    );
    await signIn();
    await stats.loadGroup('en', classic, '2026-12-29', days: 7);
    expect(said['GET /v1/stats']!.single, {
      'lang': 'en',
      'mode': 'classic',
      'day': '2026-12-29',
      'days': '7',
    });
    expect(stats.group('en', classic, '2026-12-29'), isNull);
    final g = stats.group('en', classic, '2026-12-29', days: 7)!;
    expect(g.friends, isNull);
    expect(g.everyone!.share, .8);
    expect(g.everyone!.scores, {3: 2, 4: 2, null: 1});
    expect((g.everyone!.luck, g.everyone!.risk), (-1.5, null));
  });

  test('trends, with the periods of too few players left out', () async {
    answer(
      'GET /v1/trends',
      (_) => {
        'everyone': [
          null,
          {'players': 5, 'games': 2.5, 'skill': 66.5, 'luck': 0, 'risk': 9},
        ],
        'friends': [null, null],
      },
    );
    await signIn();
    const from = ['2026-12-01', '2026-12-08'];
    await stats.loadTrend(from, mode: classic);
    expect(said['GET /v1/trends']!.single, {
      'from': '2026-12-01,2026-12-08',
      'day': dailyDate(),
      'mode': 'classic',
    });
    expect(stats.trend(from), isNull);
    final t = stats.trend(from, mode: classic)!;
    expect(t.friends, isNull);
    expect(t.everyone!.first, isNull);
    expect((t.everyone!.last!.games, t.everyone!.last!.skill), (2.5, 66.5));
  });

  test('playstyles: how many have each, and those of a player', () async {
    answer(
      'GET /v1/styles',
      (b) => b.containsKey('id')
          ? {
              'styles': [
                {
                  'mode': 'classic',
                  'style': 'maverick',
                  'games': 64,
                  'skill': 84,
                  'luck': 9,
                  'risk': 21,
                  'habits': {'gambler': 14, 'maximiser': 56, 'closer': 66},
                },
                {'mode': 'aModeOfLater', 'style': null, 'habits': {}},
              ],
            }
          : {
              'everyone': {'maverick': 4, 'sweeper': 2},
              'friends': null,
            },
    );
    await signIn();
    await stats.loadStyleShare('en', classic);
    expect(stats.styleShare('en', classic)!.everyone, {
      'maverick': 4,
      'sweeper': 2,
    });
    await stats.loadStylesOf('ada00000', 'en');
    final s = stats.stylesOf('ada00000', 'en')!.single;
    expect((s.mode, s.style, s.games), (classic, maverick, 64));
    expect(s.habits[Behaviour.maximiser], 56);
    expect(s.habits[Behaviour.prober], 0);
  });

  test('achievements: who has each', () async {
    answer(
      'GET /v1/medals',
      (_) => {
        'players': 10,
        'have': {
          'wins_1': [2, 9],
          'wins_2': [0, 4],
        },
      },
    );
    await signIn();
    await stats.loadMedals('en');
    final m = stats.medals('en')!;
    // (each level by itself)
    expect((m.friends('wins', 0), m.share('wins', 0)), (2, .9));
    expect((m.friends('wins', 1), m.share('wins', 1)), (0, .4));
    expect((m.friends('wins', 2), m.share('wins', 2)), (0, 0));
    // every language together is a question of its own
    expect(stats.medals(null), isNull);
    await stats.loadMedals(null);
    expect(said['GET /v1/medals']!.last, isEmpty);
    expect(stats.medals(null)!.players, 10);
  });

  test('no answer leaves the last one, and is asked again', () async {
    SocialStats.retryAfter = Duration.zero;
    addTearDown(() => SocialStats.retryAfter = const Duration(seconds: 15));
    answer('GET /v1/today', (_) => throw (500, 'internal'));
    await signIn();
    await stats.loadDay('en');
    expect(stats.day('en'), isNull);
    server.offline = true;
    await stats.loadDay('en');
    server.offline = false;
    answer('GET /v1/today', (_) => {'players': 5, 'dailies': {}});
    await stats.loadDay('en');
    expect(stats.day('en')!.players, 5);
  });

  test('with no connection it is not asked at every drawing', () async {
    answer('GET /v1/today', (_) => throw (500, 'internal'));
    await signIn();
    await stats.loadDay('en');
    await stats.loadDay('en');
    expect(said['GET /v1/today'], hasLength(1));
  });

  test('the today tab is asked again after a game was sent', () async {
    answer('GET /v1/today', (_) => {'players': 5, 'dailies': {}});
    await signIn();
    await stats.loadDay('en');
    play();
    await settle();
    await stats.loadDay('en');
    expect(said['GET /v1/today'], hasLength(2));
  });

  test('nothing of one account is shown to another', () async {
    answer('GET /v1/today', (_) => {'players': 5, 'dailies': {}});
    await signIn();
    await stats.loadDay('en');
    await sync.signOut();
    expect(stats.day('en'), isNull);
  });

  test('the playstyles and achievements are sent when they change', () async {
    state.achOf('en')['wins'] = AchState(times: 2);
    state.achOf('en')['perfect'] = AchState();
    play();
    await signIn();
    final style = said['PUT /v1/styles']!.single;
    expect(style, {
      'lang': 'en',
      'mode': 'classic',
      'style': null,
      'games': 1,
      'skill': 65,
      'luck': 3,
      'risk': 50,
      'habits': {
        'gambler': 100,
        'maximiser': 0,
        'eliminator': 0,
        'closer': 100,
        'prober': 0,
      },
    });
    expect(said['PUT /v1/medals']!.single, {
      'lang': 'en',
      'ids': ['wins_1', 'wins_2'],
    });

    // the same again is not sent, also after a restart
    await sync.sync();
    await settle();
    await fresh().start();
    await settle();
    expect(said['PUT /v1/styles'], hasLength(1));

    play();
    await settle();
    expect(said['PUT /v1/styles']!.last['games'], 2);
    expect(said['PUT /v1/medals'], hasLength(1));
  });

  test('every achievement and playstyle has an ID the server takes', () {
    // (as in server/src/stats.js)
    for (final a in allAchievements) {
      final id = MedalShare.level(a.id, a.count - 1);
      expect(id, matches(RegExp(r'^[a-z0-9_]{1,40}$')));
    }
    for (final p in playstyles) {
      expect(p.id, matches(RegExp(r'^[a-z]{1,20}$')));
    }
    for (final m in GameMode.standard) {
      expect(m.name, matches(RegExp(r'^[a-zA-Z]{1,20}$')));
    }
  });
}
