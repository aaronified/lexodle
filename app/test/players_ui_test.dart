import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/google_account.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/live_socket.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/players_ui.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/ui_kit.dart' show StatsStrip;
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';
import 'support/fonts.dart';

class _Google extends GoogleAccount {
  _Google(this.token);
  final String token;
  @override
  Future<String?> pick() async => token;
  @override
  Future<void> forget() async {}
  @override
  Future<Uint8List?> mark() async => null;
}

class _Socket implements LiveSocket {
  final _in = StreamController<String>();
  final sent = <Object?>[];
  @override
  int? closeCode;
  @override
  Stream<String> get said => _in.stream;
  @override
  void send(String text) => sent.add(text == 'ping' ? text : jsonDecode(text));
  @override
  void close() {}
  void tell(Object? value) => _in.add(jsonEncode(value));
}

const ada = {'id': 'ada00000', 'name': 'ada', 'icon': 'flame', 'colour': 1};
const ben = {'id': 'ben00000', 'name': 'ben', 'icon': 'bolt', 'colour': 2};
const me = {
  'id': 'me000000',
  'name': 'zed',
  'icon': 'ghost',
  'colour': 0,
  'you': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = FakeServer();
  final said = <String, List<Map<String, dynamic>>>{};
  final webClientId = GoogleAccount.webClientId;
  var who = 0;
  late _Socket socket;

  void answer(String route, Object Function(Map<String, dynamic> b) a) =>
      server.others[route] = (b) {
        (said[route] ??= []).add(b);
        return a(b);
      };

  Map<String, Object?> friendsAnswer({bool some = true}) => {
    'friends': some
        ? [
            {
              ...ada,
              'done': 2,
              'plays': 5,
              'streak': 21,
              'wins': 3,
              'ties': 1,
              'losses': 2,
            },
          ]
        : const [],
    'requests': some ? [ben] : const [],
    'asked': const [],
    'blocked': const [],
  };

  setUpAll(() async {
    await loadAppFonts();
    Sync.clientFactory = server.client;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    server
      ..accounts.clear()
      ..sessions.clear()
      ..others.clear();
    said.clear();
    GoogleAccount.webClientId = 'an.apps.googleusercontent.com';
    GoogleAccount.current = _Google(idToken('social${++who}'));
    await WordBank.languages();
    await appState.load();
    appState.forgetProgress();
    appState.history = History();
    // (a veteran: every step of the ladder is open)
    appState.stats.played = 500;
    appState.lex
      ..activated = true
      ..veteran = true
      ..freeHints = 2;
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    answer('PUT /v1/player', (b) => {'id': 'me000000', ...b});
    answer('GET /v1/friends', (_) => friendsAnswer());
    answer('GET /v1/versus', (_) => {'versus': const []});
    await players.start();
    await appSync.start();
    socket = _Socket();
    VersusGame.connector = (_, _) async => socket;
    addTearDown(() => VersusGame.connector = connectLive);
  });

  tearDown(() async {
    GoogleAccount.webClientId = webClientId;
    applyUiLang('en');
    await appSync.signOut();
  });

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> signIn() async {
    final r = await appSync.signIn(idToken('social$who'));
    if (r == SignInResult.askGames) appSync.addGames();
  }

  Future<void> show(
    WidgetTester tester,
    Object page, {
    Size size = const Size(412, 1500),
    double text = 1,
    bool signedIn = true,
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    if (signedIn) {
      await tester.runAsync(() async {
        await signIn();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: buildTheme(Brightness.dark),
        scaffoldMessengerKey: appMessengerKey,
        onGenerateRoute: onGenerateRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: page is Widget ? Scaffold(body: page) : const Scaffold(),
      ),
    );
    if (page is String) {
      unawaited(
        tester.state<NavigatorState>(find.byType(Navigator)).pushNamed(page),
      );
    }
    await _settle(tester);
  }

  /// Until [so]: a game's scores are worked out in real time, off its thread.
  Future<void> until(WidgetTester tester, bool Function() so) async {
    for (var i = 0; i < 100 && !so(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await _settle(tester);
  }

  /// Ends the timers of toasts, analyses and pages.
  Future<void> rest(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  }

  Future<void> guess(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
  }

  testWidgets('signed out, a door asks to sign in and then opens', (
    tester,
  ) async {
    await show(tester, const YouPage(), signedIn: false);
    expect(find.text('everyone, by language and mode'), findsOneWidget);
    await tester.ensureVisible(key('you-row-friends'));
    await tester.tap(key('you-row-friends'));
    await _settle(tester);
    expect(find.text('play with others'), findsOneWidget);
    await tester.tap(key('google-button').last);
    await _settle(tester);
    expect(find.text('play with others'), findsNothing);
    expect(find.byType(FriendsPage), findsOneWidget);
    expect(find.text('#me000000'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('a leaderboard shows names of those who show them', (
    tester,
  ) async {
    answer(
      'GET /v1/board',
      (b) => b['days'] == '1'
          ? {
              'of': 41,
              'rows': [
                {
                  'place': 1,
                  'player': {...ada, 'friend': true},
                  'score': 3,
                  'skill': 94,
                  'luck': 12,
                  'risk': 4,
                  'hinted': true,
                },
                {
                  'place': 2,
                  'player': const <String, Object?>{},
                  'score': 4,
                  'skill': 80,
                  'luck': 1,
                  'risk': null,
                },
                {'place': 3, 'player': me, 'score': null},
              ],
            }
          : {
              'of': 50,
              'rows': [
                {'place': 1, 'player': me, 'solved': 6, 'mean': 3.66},
              ],
            },
    );
    await show(tester, Routes.leaderboard);
    expect(find.text('41 played today'), findsOneWidget);
    expect(find.text('ada'), findsOneWidget);
    expect(find.text('a player'), findsOneWidget);
    expect(find.text('3/6'), findsOneWidget);
    expect(find.text('✕'), findsOneWidget);
    await tester.tap(key('span-week'));
    await _settle(tester);
    expect(find.text('6 of 7'), findsOneWidget);
    expect(find.text('3.7 tries on average'), findsOneWidget);
    expect(said['GET /v1/board']!.last['days'], '7');
    await rest(tester);
  });

  testWidgets("today's leaderboard waits for the daily to be finished", (
    tester,
  ) async {
    appState.profile = Profile(name: 'zed');
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': false});
    answer('GET /v1/board', (_) => throw (403, 'not_finished'));
    await show(tester, Routes.leaderboard);
    expect(find.textContaining('finish today'), findsOneWidget);
    // and the name can be turned on right there, and off again
    final choice = find.descendant(
      of: key('board-name'),
      matching: find.byType(Switch),
    );
    expect(tester.widget<Switch>(choice).value, isTrue);
    await tester.tap(choice);
    await _settle(tester);
    expect(said['PUT /v1/player']!.last['named'], isTrue);
    expect(
      find.text('everyone sees your name, icon and playstyle'),
      findsOneWidget,
    );
    await tester.tap(choice);
    await _settle(tester);
    expect(said['PUT /v1/player']!.last['named'], isFalse);
    expect(tester.widget<Switch>(choice).value, isTrue);
    await rest(tester);
  });

  testWidgets('the leaderboard lets go of the choice, and says where it is', (
    tester,
  ) async {
    appState.profile = Profile(name: 'zed');
    answer('GET /v1/board', (_) => throw (403, 'not_finished'));
    await show(tester, Routes.leaderboard);
    final where = find.text(
      'you can change this any time in the you tab, under your name',
    );
    // (the name shows: it can be hidden again)
    expect(
      find.text('everyone sees your name, icon and playstyle'),
      findsOneWidget,
    );
    expect(where, findsOneWidget);
    await tester.tap(key('board-name-close'));
    await _settle(tester);
    expect(key('board-name'), findsNothing);
    // (the toast, on the page and on the one under it)
    expect(where, findsWidgets);
    await rest(tester);
    await show(tester, Routes.leaderboard, signedIn: false);
    expect(key('board-name'), findsNothing);
    // the other state has not been let go of
    await tester.runAsync(() => players.setNamed(false));
    await _settle(tester);
    expect(key('board-name'), findsOneWidget);
    await tester.tap(key('board-name-close'));
    await _settle(tester);
    expect(key('board-name'), findsNothing);
    await rest(tester);
  });

  testWidgets('friends: accept one, find one, look at one', (tester) async {
    answer('POST /v1/friends/accept', (_) => const {});
    answer('POST /v1/friends', (_) => const {});
    answer(
      'GET /v1/players',
      (_) => {
        'players': [
          {'id': 'cleo0000', 'name': 'cleo', 'icon': 'bulb', 'colour': 3},
        ],
      },
    );
    answer(
      'GET /v1/friends/day',
      (_) => {
        'dailies': [
          {'mode': 'classic', 'score': 3, 'hinted': true},
          {'mode': 'duo'},
        ],
      },
    );
    appState.recordHistory(
      lang: 'en',
      mode: GameMode.classic,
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
    await show(tester, Routes.friends);
    expect(find.text('2 of 5 dailies today'), findsOneWidget);
    await tester.tap(key('request-yes-ben00000'));
    await _settle(tester);
    expect(said['POST /v1/friends/accept'], [
      {'id': 'ben00000'},
    ]);

    await tester.tap(key('friend-ada00000'));
    await _settle(tester);
    expect(find.text('2/6'), findsOneWidget); // yours
    expect(find.text('3/6'), findsOneWidget); // theirs, seen as you finished
    expect(find.text('done'), findsOneWidget); // the duo is not finished here
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);

    await tester.enterText(key('player-search'), '#cl');
    await tester.pump(const Duration(milliseconds: 400));
    await _settle(tester);
    expect(said['GET /v1/players']!.single, {'q': 'cl'});
    await tester.tap(key('found-cleo0000'));
    await _settle(tester);
    expect(said['POST /v1/friends'], [
      {'id': 'cleo0000'},
    ]);
    await rest(tester);
  });

  /// Starts a versus in the new versus sheet and answers for the server.
  Map<String, Object?> kept(
    Map<String, dynamic> b, {
    bool done = false,
    bool theirs = false,
  }) => {
    'id': 'v1',
    'lang': b['lang'],
    'mode': b['mode'],
    'puzzle': b['puzzle'],
    if (b['live'] == true) 'live': true,
    'ends': DateTime.now()
        .add(const Duration(days: 6, hours: 20))
        .millisecondsSinceEpoch,
    'over': done && theirs,
    'players': [
      {
        'player': me,
        'done': done,
        if (done) ...{
          'score': 2,
          'game': {
            'g': ['crane', 'slate'],
          },
        },
      },
      {
        'player': {...ada, 'friend': true},
        'done': theirs,
        if (done && theirs) ...{
          'score': 3,
          'skill': 70,
          'luck': 2,
          'risk': 10,
          'game': {
            'g': ['crane', 'plate', 'slate'],
          },
        },
      },
    ],
  };

  testWidgets('a new versus: pick a friend, play it, see how it stands', (
    tester,
  ) async {
    late Map<String, dynamic> made;
    answer('POST /v1/versus', (b) => kept(made = b));
    answer(
      'GET /v1/versus',
      (b) => b['id'] == null ? {'versus': const []} : kept(made),
    );
    answer(
      'POST /v1/versus/result',
      (_) => kept(made, done: true, theirs: true),
    );
    await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    );
    await show(tester, Routes.versus);
    await tester.tap(key('versus-new'));
    await _settle(tester);
    expect(find.textContaining('5 letters · 6 tries'), findsOneWidget);
    // (nobody picked: only a link can go)
    expect(tester.widget<FilledButton>(key('versus-play')).onPressed, isNull);
    await tester.tap(key('found-ada00000'));
    await tester.pump();
    await tester.tap(key('versus-play'));
    await until(tester, () => said['POST /v1/versus'] != null);
    expect(made['with'], ['ada00000']);
    expect(made['live'], isFalse);
    final answers = VersusPuzzle.parse(
      made['puzzle'] as String,
      GameMode.classic,
    )!.answers;
    await until(tester, () => find.byType(GamePage).evaluate().isNotEmpty);
    expect(find.byType(GamePage), findsOneWidget);
    expect(find.text('not yet'), findsOneWidget);
    expect(find.textContaining('hint'), findsNothing);
    if (answers.single != 'crane') await guess(tester, 'crane');
    await guess(tester, answers.single);
    await until(tester, () => said['POST /v1/versus/result'] != null);
    final sent = said['POST /v1/versus/result']!.single;
    expect(sent['id'], 'v1');
    expect((sent['game'] as Map)['g'], contains(answers.single));
    expect(find.text('you beat ada, who took 3.'), findsOneWidget);
    // it is an ordinary game of the history, and counts once
    expect(appState.history.games.single.daily, '');
    expect(appState.linkGames.counted, contains('v|v1'));
    await rest(tester);
  });

  testWidgets('a live versus: the lobby, the count, their colours', (
    tester,
  ) async {
    const puzzle = VersusPuzzle(['slate'], length: 5, tries: 6);
    final b = {
      'lang': 'en',
      'mode': 'classic',
      'puzzle': puzzle.text,
      'live': true,
    };
    answer('GET /v1/versus', (_) => kept(b));
    answer('POST /v1/versus/result', (_) => kept(b, done: true));
    await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    );
    await show(tester, '${Routes.versus}?id=v1');
    await until(tester, () => find.byType(LiveLobby).evaluate().isNotEmpty);
    expect(find.text('live versus'), findsOneWidget);
    expect(find.text('not here yet'), findsOneWidget);
    int now() => DateTime.now().millisecondsSinceEpoch;
    // (the test's clock is not the pump's: it has started by now)
    socket.tell({
      'now': now(),
      'starts': now() - 1000,
      'ends': now() + 299000,
      'you': {'rows': const [], 'done': false},
      'them': {
        'rows': ['gyxxx'],
        'typed': 2,
        'done': false,
        'here': true,
      },
    });
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(LiveStrip), findsOneWidget);
    expect(find.text('on row 2 of 6'), findsOneWidget);
    await guess(tester, 'crane');
    expect(socket.sent, contains(equals({'typed': 5})));
    expect(socket.sent.whereType<Map>().where((m) => m.containsKey('row')), [
      {'row': 'xxgxg', 'n': 0},
    ]);
    await guess(tester, 'slate');
    await until(
      tester,
      () => socket.sent.any((s) => s is Map && s['done'] == true),
    );
    expect(socket.sent, contains(equals({'done': true})));
    expect(find.textContaining('ada is on row 2'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('a link to a versus joins it; one that is full says so', (
    tester,
  ) async {
    answer(
      'GET /v1/versus',
      (b) => {
        'id': 'v1',
        'lang': 'en',
        'mode': 'classic',
        'ends': 4000000000000,
        'over': false,
        'players': [
          {'player': ada, 'done': false},
        ],
      },
    );
    answer('POST /v1/versus/join', (_) => throw (409, 'full'));
    await show(tester, '${Routes.versus}?id=v1');
    expect(said['POST /v1/versus/join'], [
      {'id': 'v1'},
    ]);
    expect(find.text('this versus is full.'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('a link to a friend asks them', (tester) async {
    answer('POST /v1/friends', (_) => const {});
    await show(tester, '${Routes.friend}?id=ada00000');
    expect(said['POST /v1/friends'], [
      {'id': 'ada00000'},
    ]);
    expect(find.text('you are friends now'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('the end of a daily shows everyone and the friends', (
    tester,
  ) async {
    answer(
      'POST /v1/results',
      (_) => {
        'place': 1,
        'of': 3,
        'everyone': [
          [4, 80, 1, 20],
          [null, 40, -3, null],
        ],
        'friends': [
          {
            'player': ada,
            'score': 4,
            'skill': 80,
            'luck': 1,
            'risk': 20,
            'hinted': false,
            'game': {
              'g': ['crane', 'moist', 'plate', 'slate'],
            },
          },
        ],
      },
    );
    answer('GET /v1/results', (_) => throw (500, 'later'));
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final daily = Daily.of(bank)!;
    await show(tester, GamePage(bank: bank, daily: daily));
    await guess(tester, daily.answer);
    await until(tester, () => said['POST /v1/results'] != null);
    expect(find.text('friends'), findsWidgets); // the strip
    final compare = find.byKey(
      const ValueKey('compare-section'),
      skipOffstage: false,
    );
    await tester.scrollUntilVisible(
      key('compare-tries'),
      200,
      scrollable: find
          .descendant(
            of: find.byType(GamePage),
            matching: find.byType(Scrollable),
          )
          .last,
    );
    expect(compare, findsOneWidget);
    expect(find.text('1st of 3'), findsWidgets); // everyone
    expect(find.text('1st of 2'), findsWidgets); // friends
    await rest(tester);
  });

  // the pages on a small phone, with large text, in the longest languages
  for (final code in ['de', 'ru', 'hu', 'tr']) {
    testWidgets('nothing is cut off on a small phone in $code', (tester) async {
      applyUiLang(code);
      final open = {
        'lang': 'en',
        'mode': 'quartet',
        'puzzle': 'x',
        'live': true,
      };
      answer(
        'GET /v1/versus',
        (_) => {
          'versus': [
            kept(open),
            {...kept(open), 'id': 'v2', 'live': false},
            {...kept(open, done: true), 'id': 'v3'},
            {...kept(open, done: true, theirs: true), 'id': 'v4'},
          ],
        },
      );
      answer(
        'GET /v1/friends/day',
        (_) => {
          'dailies': [
            {'mode': 'classic'},
          ],
        },
      );
      answer(
        'GET /v1/board',
        (_) => {
          'of': 41,
          'rows': [
            {
              'place': 123,
              'player': {...ada, 'name': 'wwwwwwwwwwwwwwww'},
              'score': 3,
              'skill': 94,
              'luck': -12,
              'risk': 4,
              'hinted': true,
            },
          ],
        },
      );
      const small = Size(320, 640);
      for (final page in [Routes.leaderboard, Routes.friends, Routes.versus]) {
        await show(tester, page, size: small, text: 1.3);
        expect(tester.takeException(), isNull, reason: page);
      }
      await tester.tap(key('versus-new'));
      await _settle(tester);
      expect(tester.takeException(), isNull);
      await show(tester, Routes.friends, size: small, text: 1.3);
      await tester.scrollUntilVisible(
        key('friend-ada00000'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(FriendsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(key('friend-ada00000'));
      await tester.pump();
      await tester.tap(key('friend-ada00000'));
      await _settle(tester);
      expect(find.byType(StatsStrip), findsOneWidget);
      expect(tester.takeException(), isNull);
      await rest(tester);
    });
  }
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 120));
  }
}
