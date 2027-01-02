import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/players.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/server_cache.dart';
import 'package:lexodle/share_link.dart' show dailyGameKey;
import 'package:lexodle/store.dart';
import 'package:lexodle/sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/boards.dart' as together;
import 'support/fake_sync_server.dart';

/// Two rows of friends and everyone, as the server gives them after a result.
Map<String, Object?> standing() => {
  'place': 2,
  'of': 3,
  'everyone': [
    [3, 80, 1.5, 20],
    [null, 40, -3, null],
  ],
  'friends': [
    {
      'player': {'id': 'ada00000', 'name': 'ada', 'icon': 'star', 'colour': 2},
      'score': 3,
      'skill': 80,
      'luck': 1.5,
      'risk': 20,
      'hinted': true,
      'game': {
        'g': ['crane', 'moist', 'slate'],
        'x': [1],
      },
    },
  ],
};

Map<String, Object?> versus({
  String id = 'v1',
  bool done = false,
  bool over = false,
  String mode = 'classic',
}) => {
  'id': id,
  'lang': 'en',
  'mode': mode,
  'puzzle': 'n=5&t=6&w=x',
  'ends': 1767000000000,
  'over': over,
  'players': [
    {
      'player': {
        'id': 'me000000',
        'name': 'me',
        'icon': 'ghost',
        'colour': 0,
        'you': true,
      },
      'done': done,
      if (done) 'score': 4,
    },
    {'player': <String, Object?>{}, 'done': false},
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  late AppState state;
  late Sync sync;
  late Players players;
  final said = <String, List<Map<String, dynamic>>>{};

  void answer(String route, Object Function(Map<String, dynamic> b) a) =>
      server.others[route] = (b) {
        (said[route] ??= []).add(b);
        return a(b);
      };

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    while (sync.status == SyncStatus.syncing) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
  }

  // (what was asked a moment ago is not asked again: the tests move the time)
  var ahead = Duration.zero;
  void later([int minutes = 30]) => ahead += Duration(minutes: minutes);

  setUp(() async {
    ahead = Duration.zero;
    ServerCache.now = () => DateTime.now().add(ahead);
    Fresh.read(null);
    addTearDown(() => ServerCache.now = DateTime.now);
    said.clear();
    SharedPreferences.setMockInitialValues({});
    server = FakeServer();
    Sync.clientFactory = server.client;
    state = AppState()
      ..profile = Profile(name: 'zed', icon: profileIcons[2], bg: 1);
    state.lex.activated = true;
    sync = Sync(state, wait: Duration.zero);
    players = Players(sync, state);
    answer(
      'GET /v1/player',
      (_) => {'id': 'me000000', 'name': '', 'named': false},
    );
    answer('PUT /v1/player', (b) => {'id': 'me000000', ...b});
    answer('POST /v1/results', (_) => standing());
    addTearDown(() {
      players.dispose();
      sync.dispose();
    });
    await players.start();
    await sync.start();
  });

  Future<void> signIn([String who = 'me']) async {
    final r = await sync.signIn(idToken(who));
    if (r == SignInResult.askGames) sync.addGames();
    await settle();
  }

  int play({
    String? daily,
    GameMode mode = GameMode.classic,
    bool won = true,
    List<String> answers = const ['slate'],
    List<String>? words,
    bool past = false,
  }) => state.recordHistory(
    lang: 'en',
    mode: mode,
    length: 5,
    tries: 6,
    pool: 3000,
    answers: answers,
    won: won,
    daily: daily ?? dailyDate(),
    past: past,
    hinted: true,
    guesses: [
      for (final (i, w) in (words ?? ['crane', 'slate']).indexed)
        GuessRow(
          game: 0,
          n: i,
          word: w,
          skill: 60,
          luck: i == 0 ? 10 : -4,
          risk: 30.0 + i * 20,
          before: i == 0 ? 90 : 1,
          after: 1,
        ),
    ],
  );

  test(
    'a finished daily is sent once, and says how it went for others',
    () async {
      await signIn();
      final key = dailyGameKey('en', GameMode.classic, dailyDate());
      players.note(key, {
        'x': [1],
      });
      play();
      await settle();
      final sent = said['POST /v1/results']!.single;
      expect(sent['score'], 2);
      expect(sent['skill'], 60);
      expect(sent['luck'], 3);
      // (one word was left at the second: no gamble)
      expect(sent['risk'], 30);
      expect(sent['hinted'], isTrue);
      expect(sent['game'], {
        'g': ['crane', 'slate'],
        'x': [1],
      });
      final s = players.standing(key)!;
      expect((s.place, s.of), (2, 3));
      expect(s.everyone.rows.last.score, isNull);
      final ada = s.friends.single;
      expect(ada.numbers.guesses, 3);
      expect(ada.numbers.hinted, isTrue);
      expect(ada.sender.shown, 'ada');
      expect(ada.sender.guesses, hasLength(3));

      // not again, neither here nor after the app is opened anew
      await players.sendResults();
      final again = Players(sync, state);
      addTearDown(again.dispose);
      await again.start();
      await settle();
      expect(said['POST /v1/results'], hasLength(1));
      expect(again.id, 'me000000');
    },
  );

  test('what was played before signing in goes too, but nothing old', () async {
    play();
    play(daily: dailyShift(dailyDate(), -2), mode: GameMode.lockdown);
    play(daily: dailyShift(dailyDate(), -3), mode: GameMode.blind);
    play(mode: GameMode.duo, past: true);
    play(daily: '', mode: GameMode.relay);
    await settle();
    expect(said['POST /v1/results'], isNull);
    await signIn();
    expect(
      {for (final r in said['POST /v1/results']!) r['mode']},
      {'classic', 'lockdown'},
    );
  });

  test('a daily waits while there is no connection', () async {
    await signIn();
    server.offline = true;
    play();
    await settle();
    expect(said['POST /v1/results'], isNull);
    server.offline = false;
    await players.sendResults();
    expect(said['POST /v1/results'], hasLength(1));
    await sync.sync();
  });

  test('a daily the server refuses is not sent for ever', () async {
    answer('POST /v1/results', (_) => throw (400, 'bad_day'));
    await signIn();
    play();
    await settle();
    await players.sendResults();
    expect(said['POST /v1/results'], hasLength(1));
  });

  for (final status in [426, 429]) {
    test('a result refused for now ($status) is sent later', () async {
      // (a 426 makes the app ask nothing until it is opened anew)
      Future<Players> opened() async {
        final sync2 = Sync(state, wait: Duration.zero);
        final again = Players(sync2, state);
        addTearDown(() {
          again.dispose();
          sync2.dispose();
        });
        await again.start();
        await sync2.start();
        await settle();
        return again;
      }

      var refuses = true;
      int sent(String route) => said[route]?.length ?? 0;
      answer(
        'POST /v1/results',
        (_) => refuses ? throw (status, 'later') : standing(),
      );
      answer(
        'POST /v1/versus/result',
        (_) => refuses ? throw (status, 'later') : versus(done: true),
      );
      await signIn();
      players.note(dailyGameKey('en', GameMode.classic, dailyDate()), {
        'x': [1],
      });
      play();
      play(mode: GameMode.duo);
      await settle();
      // (the others wait too, and looking again does not ask again)
      await players.sendResults();
      await players.catchUp();
      expect(sent('POST /v1/results'), 1);
      await players.finishVersus('v1', {'score': 4});
      await players.sendResults();
      expect(sent('POST /v1/versus/result'), status == 429 ? 1 : 0);

      refuses = false;
      later(6);
      if (status == 429) {
        await players.sendResults();
        expect(said['POST /v1/results']!.last['mode'], 'classic');
        expect((said['POST /v1/results']!.last['game'] as Map)['x'], [1]);
      } else {
        await opened();
      }
      expect(sent('POST /v1/results'), 3);
      expect(sent('POST /v1/versus/result'), status == 429 ? 2 : 1);
      // once
      later(6);
      await opened();
      expect(sent('POST /v1/results'), 3);
      expect(sent('POST /v1/versus/result'), status == 429 ? 2 : 1);
    });
  }

  test('blitz sends the words solved, liar the tries alone', () async {
    final blitz = play(
      mode: GameMode.blitz,
      answers: ['slate', 'plate', 'crown'],
      words: ['crane', 'slate', 'plate', 'moist'],
    );
    final liar = play(mode: GameMode.liar);
    Map<String, Object?> of(int id) =>
        resultOf(state.history.byId(id)!, state.history.guessesOf(id));
    expect(of(blitz)['score'], 2);
    expect(of(liar)['score'], 2);
    expect(of(liar)['skill'], isNull);
    expect(of(play(won: false, words: ['crane']))['score'], isNull);
  });

  test(
    'the name is sent with what is shared, and again when changed',
    () async {
      await signIn();
      expect(await players.loadMe(), Asked.done);
      expect(said['PUT /v1/player']!.single, {
        'name': 'zed',
        'icon': profileIcons[2],
        'colour': 1,
        'named': true,
      });
      // nothing changed, nothing sent
      await players.profileChanged();
      expect(said['PUT /v1/player'], hasLength(1));
      state.profile = Profile();
      await players.profileChanged();
      // (the name nobody chose is no name)
      expect(said['PUT /v1/player']!.last['name'], '');
    },
  );

  test('a player who only syncs gives no name', () async {
    await signIn();
    expect(said['PUT /v1/player'], isNull);
    expect(players.id, isEmpty);
  });

  test('a player without a name is a ghost, by the same four digits', () {
    final ghost = const PlayerFace(id: 'ada00000').shown;
    expect(ghost, matches(RegExp(r'^ghost \d{4}$')));
    expect(const PlayerFace(id: 'ada00000', icon: 'cat').shown, ghost);
    expect(const PlayerFace(id: 'ben00000').shown, isNot(ghost));
    expect(const PlayerFace(id: 'ada00000', name: 'ada').shown, 'ada');
    // (across a block not even the ID is told)
    expect(const PlayerFace().shown, '');
  });

  group('friend requests', () {
    var asking = <String>[];
    setUp(() {
      asking = ['ada00000', 'ben00000'];
      state.stats.played = 500;
      answer(
        'GET /v1/friends',
        (_) => {
          'friends': const [],
          'requests': [
            for (final id in asking)
              {'id': id, 'name': 'x$id', 'icon': 'star', 'colour': 1},
          ],
          'asked': const [],
          'blocked': const [],
        },
      );
      answer('GET /v1/versus', (_) => {'versus': const []});
    });
    List<String> fresh() => [for (final f in players.newRequests) f.id];

    test('are new until they are closed, and then only another is', () async {
      expect(fresh(), isEmpty);
      await signIn();
      expect(fresh(), ['ada00000', 'ben00000']);
      players.closeRequests();
      expect(fresh(), isEmpty);
      // (still there to answer)
      expect(players.friends!.requests, hasLength(2));
      asking = ['ada00000', 'ben00000', 'cleo0000'];
      later();
      await players.catchUp();
      expect(fresh(), ['cleo0000']);
    });

    test(
      'another account is not held up by what the one before asked',
      () async {
        await signIn();
        later();
        // (the answer to the one before is still on its way)
        final held = Completer<void>();
        addTearDown(() {
          if (!held.isCompleted) held.complete();
        });
        server.waits['GET /v1/friends'] = held.future;
        final before = players.catchUp();
        await settle();
        expect(server.waits, isEmpty);
        await sync.signOut();
        asking = ['cleo0000'];
        await signIn('you');
        expect(fresh(), ['cleo0000']);
        expect(said['GET /v1/versus'], hasLength(2));
        // (and when it ends it does not end the one that runs now)
        later();
        server.waits['GET /v1/versus'] = Future.delayed(
          const Duration(milliseconds: 60),
        );
        final now = players.catchUp();
        held.complete();
        await before;
        expect(identical(players.catchUp(), now), isTrue);
        await now;
        expect(fresh(), ['cleo0000']);
      },
    );

    test('a versus of yours that changed is asked for again', () async {
      var list = [versus()];
      answer('GET /v1/versus', (_) => {'versus': list});
      answer('POST /v1/versus/result', (_) => versus(done: true));
      answer('DELETE /v1/versus', (_) => {});
      Future<Players> restarted() async {
        final p = Players(sync, state);
        addTearDown(p.dispose);
        await p.start();
        await settle();
        return p;
      }

      await signIn();
      expect(players.versusOf('v1')!.done, isFalse);
      expect(said['GET /v1/versus'], hasLength(1));
      // (finished: the list kept a moment ago is not shown after a restart)
      list = [versus(done: true)];
      expect(await players.finishVersus('v1', {'score': 4}), Asked.done);
      var p = await restarted();
      expect(said['GET /v1/versus'], hasLength(2));
      expect(p.versusOf('v1')!.done, isTrue);
      // (left)
      list = [];
      expect(await p.leaveVersus('v1'), Asked.done);
      p = await restarted();
      expect(said['GET /v1/versus'], hasLength(3));
      expect(p.versus, isEmpty);
      // (and with nothing done it is not asked for again)
      p = await restarted();
      expect(said['GET /v1/versus'], hasLength(3));
      expect(p.versus, isEmpty);
    });

    test('a list of versus games from before a change is not new', () async {
      await signIn();
      answer('POST /v1/versus/join', (_) => versus());
      final gate = Completer<void>();
      server.waits['GET /v1/versus'] = gate.future;
      final listed = players.loadVersus();
      await players.openVersus('v1', join: true);
      gate.complete();
      await listed;
      expect(players.cache.due('versus', Fresh.versus), isTrue);
      await players.loadVersus();
      expect(players.cache.due('versus', Fresh.versus), isFalse);
    });

    test('are not asked for each time the app comes back', () async {
      await signIn();
      server.asked.clear();
      // (a dialog of the system, another app for a moment)
      for (var i = 0; i < 5; i++) {
        await sync.resumed();
        await players.catchUp();
      }
      expect(server.asked, isEmpty);
      // the versus games sooner than the friends
      later(6);
      await players.catchUp();
      expect(server.asked, ['GET /v1/versus']);
      later(10);
      await Future.wait([players.catchUp(), players.catchUp()]);
      expect(server.asked.where((r) => r == 'GET /v1/friends'), hasLength(1));
      // and the page that shows them asks at once
      server.asked.clear();
      await players.loadFriends();
      await players.loadVersus();
      // (with the profile the first time, as that page shares the name)
      expect(server.asked.where((r) => !r.endsWith('/player')), [
        'GET /v1/friends',
        'GET /v1/versus',
      ]);
    });

    test('are there at once when the app is opened again', () async {
      await signIn();
      await settle();
      server.asked.clear();
      final sync2 = Sync(state, wait: Duration.zero);
      final again = Players(sync2, state);
      addTearDown(() {
        again.dispose();
        sync2.dispose();
      });
      await again.start();
      await sync2.start();
      await settle();
      expect(again.friends!.requests, hasLength(2));
      expect(again.versus, isEmpty);
      expect(server.asked, isEmpty);
    });

    test('stay closed when the app is opened again', () async {
      await signIn();
      players.closeRequests();
      final again = Players(sync, state);
      await again.start();
      await settle();
      expect(again.friends!.requests, hasLength(2));
      expect(again.newRequests, isEmpty);
      again.dispose();
    });

    test(
      'are new again from one who took it back and asks once more',
      () async {
        await signIn();
        players.closeRequests();
        asking = ['ben00000'];
        later();
        await players.catchUp();
        expect(fresh(), isEmpty);
        asking = ['ada00000', 'ben00000'];
        later();
        await players.catchUp();
        expect(fresh(), ['ada00000']);
      },
    );

    test('closed by one account are new to another', () async {
      await signIn();
      players.closeRequests();
      await sync.signOut();
      await settle();
      expect(fresh(), isEmpty);
      await signIn('you');
      expect(fresh(), ['ada00000', 'ben00000']);
    });
  });

  group('a leaderboard', () {
    Map<String, Object?> line(int place, String name) => {
      'place': place,
      'player': {'id': '${name}00000', 'name': name, 'icon': 'star'},
      'score': 3,
      'solved': 5,
      'mean': 3.5,
    };
    var lines = <Map<String, Object?>>[];
    int boards() => said['GET /v1/board']?.length ?? 0;
    Future<(Asked, PlayerBoard?)> classic([BoardSpan span = BoardSpan.today]) =>
        players.board('en', GameMode.classic, span);

    setUp(() {
      lines = [line(1, 'ada')];
      answer('GET /v1/board', (_) {
        final board = {'of': lines.length, 'rows': lines};
        return together.boards(board, board);
      });
    });

    test("of today is not asked for before the daily is finished", () async {
      await signIn();
      expect(await classic(), (Asked.refused, null));
      expect(boards(), 0);
      // (the ones of more days are for everyone)
      expect((await classic(BoardSpan.week)).$2!.rows, hasLength(1));
      expect(boards(), 1);
    });

    test('is asked for once, however often it is opened', () async {
      await signIn();
      play();
      await settle();
      final (asked, board) = await classic();
      expect(
        (asked, board!.of, board.rows.single.player.name),
        (Asked.done, 1, 'ada'),
      );
      // opened again, a tab gone back to, two pages at once
      await classic();
      await classic(BoardSpan.week);
      await classic(BoardSpan.month);
      await Future.wait([classic(), classic(BoardSpan.week)]);
      expect(boards(), 1);
      expect(said['GET /v1/board']!.single, isNot(contains('days')));
      expect(
        players.boardKept('en', GameMode.classic, BoardSpan.week),
        isNotNull,
      );
      // (another mode is another question)
      expect(players.boardKept('en', GameMode.duo, BoardSpan.week), isNull);
    });

    test(
      'is asked for again when the app comes back to a connection',
      () async {
        await signIn();
        play();
        await settle();
        server.offline = true;
        expect(await classic(), (Asked.offline, null));
        server.offline = false;
        // (not at every look while it waits)
        expect(await classic(), (Asked.offline, null));
        expect(boards(), 0);
        await players.catchUp();
        expect((await classic()).$1, Asked.done);
        expect(boards(), 1);
      },
    );

    test('is asked for again when it is old: today sooner', () async {
      await signIn();
      play();
      await settle();
      await classic();
      await classic(BoardSpan.week);
      later(11);
      lines = [line(1, 'ben'), line(2, 'ada')];
      expect((await classic()).$2!.rows, hasLength(2));
      await classic(BoardSpan.week);
      expect(boards(), 2);
      later(50);
      await classic(BoardSpan.week);
      expect(boards(), 2);
      later(11);
      await classic(BoardSpan.week);
      expect(boards(), 3);
    });

    test('is asked for once after a daily, and a change of the name', () async {
      await signIn();
      await classic(BoardSpan.week);
      await classic(BoardSpan.month);
      expect(boards(), 1);
      play();
      await settle();
      // (you are on them now)
      await classic(BoardSpan.week);
      await classic(BoardSpan.week);
      await classic();
      await classic();
      expect(boards(), 2);
      // (the standing came with sending the daily)
      await players.loadStanding('en', GameMode.classic, dailyDate());
      expect(said['GET /v1/results'], isNull);
      state.profile = Profile(name: 'zoe');
      await players.profileChanged();
      await classic();
      await classic();
      expect(boards(), 3);
    });

    test('of today is not shown before the daily is finished here', () async {
      await signIn();
      // (the server gives it: another device finished the daily)
      await classic(BoardSpan.week);
      PlayerBoard? kept() =>
          players.boardKept('en', GameMode.classic, BoardSpan.today);
      expect(kept(), isNull);
      expect(await classic(), (Asked.refused, null));
      play();
      expect(kept(), isNotNull);
      await settle();
    });

    test('has today at once when the daily was finished elsewhere', () async {
      final board = {'of': 1, 'rows': lines};
      var known = false;
      answer(
        'GET /v1/board',
        (_) => together.boards(known ? board : null, board),
      );
      await signIn();
      await classic(BoardSpan.week);
      expect(boards(), 1);
      // (as when its games were fetched: what is kept is from before)
      play();
      await settle();
      players.cache.put('board|en|classic|${dailyDate()}', {
        ...together.boards(null, board),
        'finished': false,
      });
      // the server does not have the result yet: not asked at every look
      expect(await classic(), (Asked.refused, null));
      expect(await classic(), (Asked.refused, null));
      expect(boards(), 2);
      known = true;
      players.cache.put('board|en|classic|${dailyDate()}', {
        ...together.boards(null, board),
        'finished': false,
      });
      // with no connection it is not said to be unfinished
      server.offline = true;
      expect(await classic(), (Asked.offline, null));
      expect(await classic(), (Asked.offline, null));
      server.offline = false;
      later(1);
      expect((await classic()).$2!.of, 1);
      await classic(BoardSpan.month);
      expect(boards(), 3);
    });

    test('of a server that gives one at a time is put together', () async {
      answer('GET /v1/board', (b) {
        if (b['days'] == null) throw (400, 'bad_days');
        return {'of': int.parse(b['days'] as String), 'rows': lines};
      });
      await signIn();
      expect((await classic(BoardSpan.week)).$2!.of, 7);
      expect((await classic(BoardSpan.month)).$2!.of, 30);
      // (the one it refuses, and two: today's is not asked for before its time)
      expect(
        [for (final b in said['GET /v1/board']!) b['days']],
        [null, '7', '30'],
      );
      play();
      await settle();
      final (asked, board) = await classic();
      expect((asked, board!.of), (Asked.done, 1));
      expect(board.rows.single.player.name, 'ada');
      await classic(BoardSpan.week);
      expect(boards(), 7);
    });

    test('is asked for again after a change of the name or icon', () async {
      await signIn();
      expect(await players.loadMe(), Asked.done);
      await classic(BoardSpan.week);
      expect(boards(), 1);
      // (nothing changed: nothing sent, nothing asked)
      await players.profileChanged();
      await classic(BoardSpan.week);
      expect(boards(), 1);
      state.profile = Profile(name: 'zoe', icon: profileIcons[3], bg: 1);
      await players.profileChanged();
      await classic(BoardSpan.week);
      await classic(BoardSpan.week);
      expect(boards(), 2);
    });

    test('and every count of friends are asked for again when who is a '
        'friend changed', () async {
      var friends = <String>[];
      answer(
        'GET /v1/friends',
        (_) => {
          'friends': [
            for (final id in friends)
              {
                'id': id,
                'name': 'x$id',
                'icon': 'star',
                'colour': 1,
                'done': 0,
                'plays': 0,
                'streak': 0,
                'wins': 0,
                'ties': 0,
                'losses': 0,
              },
          ],
          'requests': const [],
          'asked': const [],
          'blocked': const [],
        },
      );
      answer('GET /v1/versus', (_) => {'versus': const []});
      answer('POST /v1/friends/accept', (_) => const <String, Object?>{});
      state.stats.played = 500;
      await signIn();
      await players.loadFriends();
      const keys = [
        'medals|en',
        'styles|en|classic',
        'trend|en||7|x',
        'day|en|x',
      ];
      void keep() {
        for (final k in keys) {
          players.cache.put(k, const {});
        }
      }

      List<bool> due() => [
        for (final k in keys) players.cache.due(k, Fresh.slow),
      ];
      keep();
      await classic(BoardSpan.week);
      expect(due(), everyElement(isFalse));
      // one accepted here
      friends = ['ada00000'];
      expect(await players.acceptFriend('ada00000'), Asked.done);
      expect(due(), everyElement(isTrue));
      await classic(BoardSpan.week);
      expect(boards(), 2);
      // the same friends: nothing to ask again
      keep();
      await players.loadFriends();
      expect(due(), everyElement(isFalse));
      // one who accepted, or left, from their side
      friends = ['ada00000', 'ben00000'];
      await players.loadFriends();
      expect(due(), everyElement(isTrue));
      await classic(BoardSpan.week);
      expect(boards(), 3);
      keep();
      friends = ['ben00000'];
      await players.loadFriends();
      expect(due(), everyElement(isTrue));
    });

    test('is asked for again when a friend changed while the app was '
        'closed', () async {
      var blocked = <String>[];
      answer(
        'GET /v1/friends',
        (_) => {
          'friends': const [],
          'requests': const [],
          'asked': const [],
          'blocked': [
            for (final id in blocked)
              {'id': id, 'name': 'x', 'icon': 'star', 'colour': 1},
          ],
        },
      );
      answer('GET /v1/versus', (_) => {'versus': const []});
      state.stats.played = 500;
      await signIn();
      await classic(BoardSpan.week);
      await settle();

      Future<void> opened() async {
        final sync2 = Sync(state, wait: Duration.zero);
        final again = Players(sync2, state);
        addTearDown(() {
          again.dispose();
          sync2.dispose();
        });
        await again.start();
        await sync2.start();
        await settle();
        await again.board('en', GameMode.classic, BoardSpan.week);
        await settle();
      }

      // (the same friends: what is kept is good)
      later(16);
      await opened();
      expect(said['GET /v1/friends'], hasLength(2));
      expect(boards(), 1);
      blocked = ['ada00000'];
      later(16);
      await opened();
      expect(said['GET /v1/friends'], hasLength(3));
      expect(boards(), 2);
    });

    test('is not asked for again after a restart', () async {
      await signIn();
      play();
      await settle();
      await classic();
      await classic(BoardSpan.week);
      await settle();
      server.asked.clear();
      final sync2 = Sync(state, wait: Duration.zero);
      final again = Players(sync2, state);
      addTearDown(() {
        again.dispose();
        sync2.dispose();
      });
      await again.start();
      await sync2.start();
      await settle();
      expect(
        again.boardKept('en', GameMode.classic, BoardSpan.today),
        isNotNull,
      );
      final (asked, board) = await again.board(
        'en',
        GameMode.classic,
        BoardSpan.week,
      );
      expect((asked, board!.rows.single.player.name), (Asked.done, 'ada'));
      expect(server.asked, isEmpty);
    });

    test(
      'with no answer keeps the last one, and waits before it asks',
      () async {
        await signIn();
        await classic(BoardSpan.week);
        later(61);
        server.offline = true;
        expect((await classic(BoardSpan.week)).$1, Asked.done);
        server.offline = false;
        // (not at every look)
        await classic(BoardSpan.week);
        expect(boards(), 1);
        later(1);
        await classic(BoardSpan.week);
        expect(boards(), 2);
      },
    );

    test('that the server refuses is not asked for at every look', () async {
      answer('GET /v1/board', (_) => throw (403, 'not_finished'));
      await signIn();
      play();
      await settle();
      expect(await classic(), (Asked.refused, null));
      expect(await classic(), (Asked.refused, null));
      expect(boards(), 1);
    });

    test('of one account is not shown to another', () async {
      await signIn();
      await classic(BoardSpan.week);
      await sync.signOut();
      await settle();
      expect(players.boardKept('en', GameMode.classic, BoardSpan.week), isNull);
      await signIn('you');
      await classic(BoardSpan.week);
      expect(boards(), 2);
    });
  });

  test('an account deleted leaves nothing to the next', () async {
    await signIn();
    await players.loadMe();
    expect(await sync.deleteAccount(), isTrue);
    expect(players.id, isEmpty);
    await signIn();
    expect(players.id, isEmpty);
  });

  test('nothing of one account is shown to another', () async {
    answer(
      'GET /v1/versus',
      (_) => {
        'versus': [versus()],
      },
    );
    await signIn();
    play();
    await settle();
    await players.loadVersus();
    final key = dailyGameKey('en', GameMode.classic, dailyDate());
    expect(players.standing(key), isNotNull);
    await sync.signOut(clear: false);
    expect(players.signedIn, isFalse);
    expect(players.standing(key), isNull);
    expect(players.versus, isNull);
  });

  test('a versus is read, and one of a mode not known is left out', () async {
    answer(
      'GET /v1/versus',
      (_) => {
        'versus': [versus(), versus(id: 'v2', mode: 'chess')],
      },
    );
    await signIn();
    expect(await players.loadVersus(), Asked.done);
    final v = players.versus!.single;
    expect(v.yours, isTrue);
    expect(v.others.single.face.named, isFalse);
  });

  test('how a versus went is kept until it can be sent', () async {
    answer('POST /v1/versus/result', (_) => versus(done: true));
    await signIn();
    server.offline = true;
    expect(await players.finishVersus('v1', {'score': 4}), Asked.offline);
    server.offline = false;
    final later = Players(sync, state);
    addTearDown(later.dispose);
    await later.start();
    await settle();
    expect(said['POST /v1/versus/result']!.single, {'id': 'v1', 'score': 4});
    expect(later.versusOf('v1')!.done, isTrue);
  });

  test('the server says why not', () async {
    await signIn();
    for (final (code, asked) in [
      ('full', Asked.full),
      ('over', Asked.over),
      ('no_versus', Asked.gone),
      ('too_many', Asked.tooMany),
      ('bad_versus', Asked.refused),
    ]) {
      answer('POST /v1/versus/join', (_) => throw (409, code));
      expect((await players.openVersus('v1', join: true)).$1, asked);
    }
  });

  test('a versus is ranked by tries, the unsolved last', () {
    final v = Versus.read(versus(done: true, over: true))!;
    expect(v.rank(v.players.first), 4);
    expect(v.rank(v.players.last), 1000);
  });
}
