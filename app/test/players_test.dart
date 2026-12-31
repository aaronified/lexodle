import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/players.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/share_link.dart' show dailyGameKey;
import 'package:lexodle/store.dart';
import 'package:lexodle/sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  setUp(() async {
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

  test('the name is sent hidden until it is turned on', () async {
    await signIn();
    expect(await players.loadMe(), Asked.done);
    expect(said['PUT /v1/player']!.single['named'], isFalse);
    expect(await players.setNamed(true), Asked.done);
    expect(said['PUT /v1/player']!.last, {
      'name': 'zed',
      'icon': profileIcons[2],
      'colour': 1,
      'named': true,
    });
    // nothing changed, nothing sent
    await players.profileChanged();
    expect(said['PUT /v1/player'], hasLength(2));
    state.profile = Profile();
    await players.profileChanged();
    // (the name nobody chose is no name)
    expect(said['PUT /v1/player']!.last['name'], '');
    server.offline = true;
    expect(await players.setNamed(false), Asked.offline);
    expect(players.named, isTrue);
  });

  test('a choice made before signing in goes with it', () async {
    expect(players.anonymous, isTrue);
    expect(await players.setNamed(true), Asked.done);
    expect(players.anonymous, isFalse);
    expect(said, isEmpty);
    // (kept when the app is closed before)
    final again = Players(sync, state);
    await again.start();
    expect(again.named, isTrue);
    again.dispose();
    await signIn();
    expect(said['PUT /v1/player']!.single['named'], isTrue);
    expect(players.named, isTrue);
    // sent once: from then on it is the account's
    await players.catchUp();
    expect(said['PUT /v1/player'], hasLength(1));
  });

  test('so does one to stay anonymous, over what the account had', () async {
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    await players.setNamed(true);
    await players.setNamed(false);
    await signIn();
    expect(said['PUT /v1/player']!.single['named'], isFalse);
    expect(players.named, isFalse);
  });

  test('with none made here the account keeps its own', () async {
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    await signIn();
    expect(players.named, isTrue);
    // (a player who only syncs gives no name)
    expect(said['PUT /v1/player'], isNull);
    expect(players.id, isEmpty);
  });

  test('a choice the connection lost is sent later', () async {
    answer('PUT /v1/player', (_) => throw (500, 'down'));
    await players.setNamed(true);
    await signIn();
    expect(players.named, isTrue);
    answer('PUT /v1/player', (b) => {'id': 'me000000', ...b});
    await players.catchUp();
    expect(said['PUT /v1/player']!.last['named'], isTrue);
  });

  test('without a name a player is anonymous', () async {
    await signIn();
    await players.setNamed(true);
    expect(players.anonymous, isFalse);
    for (final name in ['player', '', '  ']) {
      state.profile = Profile(name: name);
      expect(players.anonymous, isTrue, reason: '"$name"');
    }
  });

  test('the question on the games shows the choice of the account', () async {
    play();
    expect(await sync.signIn(idToken('me')), SignInResult.askGames);
    // (one made just now has none)
    expect(await players.pickedNamed(), isFalse);
    expect(said['GET /v1/player'], isNull);
    sync.addGames();
    await settle();
    await sync.signOut(clear: true);
    play();
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    expect(await sync.signIn(idToken('me')), SignInResult.askGames);
    expect(await players.pickedNamed(), isTrue);
    answer('GET /v1/player', (_) => throw (500, 'down'));
    expect(await players.pickedNamed(), isNull);
    players.choose(false);
    expect(await players.pickedNamed(), isFalse);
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
      await players.catchUp();
      expect(fresh(), ['cleo0000']);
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
        await players.catchUp();
        expect(fresh(), isEmpty);
        asking = ['ada00000', 'ben00000'];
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

  test('an account deleted leaves nothing to the next', () async {
    await signIn();
    await players.setNamed(true);
    expect(await sync.deleteAccount(), isTrue);
    expect(players.named, isFalse);
    expect(players.id, isEmpty);
    await signIn();
    expect(players.named, isFalse);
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
