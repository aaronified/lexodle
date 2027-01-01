import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/first_run/first_run_state.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/google_account.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/live_socket.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_review.dart';
import 'package:lexodle/players_ui.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/review.dart' show ReviewPage;
import 'package:lexodle/routes.dart';
import 'package:lexodle/server_cache.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/ui.dart' show MarkTile;
import 'package:lexodle/ui_kit.dart' show StatsStrip;
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/versus_table.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/daily_done.dart';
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

  // (what was asked a moment ago is not asked again: the tests move the time)
  var ahead = Duration.zero;
  void later([int minutes = 30]) => ahead += Duration(minutes: minutes);

  setUp(() async {
    ahead = Duration.zero;
    ServerCache.now = () => DateTime.now().add(ahead);
    addTearDown(() => ServerCache.now = DateTime.now);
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

  /// [name] over the boards of a versus that is over.
  Finder inWheel(String name) =>
      find.descendant(of: key('versus-viewing'), matching: find.text(name));

  /// The letters on the boards on show.
  String letters(WidgetTester tester) => tester
      .widgetList<MarkTile>(
        find.descendant(
          of: find.byType(VersusBoards),
          matching: find.byType(MarkTile),
        ),
      )
      .map((t) => t.ch)
      .join();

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
    finishDaily(appState);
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
    // back to a tab already seen, and the page opened again: nothing is asked
    await tester.tap(key('span-today'));
    await _settle(tester);
    expect(find.text('41 played today'), findsOneWidget);
    await tester.tap(key('span-week'));
    await _settle(tester);
    expect(find.text('6 of 7'), findsOneWidget);
    Navigator.of(tester.element(find.byType(LeaderboardPage))).pop();
    await _settle(tester);
    unawaited(
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .pushNamed(Routes.leaderboard),
    );
    await _settle(tester);
    expect(find.text('41 played today'), findsOneWidget);
    expect(said['GET /v1/board'], hasLength(2));
    expect(said['GET /v1/stats'] ?? const [], hasLength(lessThanOrEqualTo(2)));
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
    // (known here: the server is not asked what it would refuse)
    expect(said['GET /v1/board'], isNull);
    expect(said['GET /v1/stats'], isNull);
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

  group('the today tab', () {
    const cleo = {
      'id': 'cleo0000',
      'name': 'cleo',
      'icon': 'bulb',
      'colour': 3,
    };
    void asking(List<Map<String, Object?>> who) => answer(
      'GET /v1/friends',
      (_) => {...friendsAnswer(some: false), 'requests': who},
    );

    testWidgets('says who asks to be friends, and opens the friends', (
      tester,
    ) async {
      await show(tester, const TodayPage());
      final banner = key('today-requests');
      expect(
        find.descendant(of: banner, matching: find.text('ben')),
        findsOneWidget,
      );
      expect(find.text('wants to be your friend'), findsOneWidget);
      // above the dailies, under the count
      expect(
        tester.getTopLeft(banner).dy,
        greaterThan(tester.getBottomLeft(key('today-count')).dy),
      );
      expect(
        tester.getBottomLeft(banner).dy,
        lessThan(tester.getTopLeft(key('today-row-classic')).dy),
      );
      await tester.tap(key('today-requests-open'));
      await _settle(tester);
      expect(key('request-yes-ben00000'), findsOneWidget);
      // seen there, so not said again
      Navigator.of(tester.element(find.byType(FriendsPage))).pop();
      await _settle(tester);
      expect(banner, findsNothing);
      expect(players.friends!.requests, hasLength(1));
      await rest(tester);
    });

    testWidgets('one banner for several, closed until someone else asks', (
      tester,
    ) async {
      asking([ada, ben, cleo]);
      await show(tester, const TodayPage());
      expect(find.text('3 friend requests'), findsOneWidget);
      expect(find.text('ada, ben and cleo'), findsOneWidget);
      await tester.tap(key('today-requests-close'));
      await _settle(tester);
      expect(key('today-requests'), findsNothing);
      expect(find.byType(FriendsPage), findsNothing);
      asking([
        ada,
        ben,
        cleo,
        {'id': 'dan00000', 'name': '', 'icon': 'ghost', 'colour': 0},
      ]);
      later();
      await tester.runAsync(players.catchUp);
      await _settle(tester);
      expect(find.text('a player'), findsOneWidget);
      // swiped away, it is closed too
      await tester.drag(key('today-requests'), const Offset(500, 0));
      await _settle(tester);
      expect(key('today-requests'), findsNothing);
      expect(players.newRequests, isEmpty);
      await rest(tester);
    });

    testWidgets('waits while it says welcome back', (tester) async {
      FirstRunSignals.welcomeBack.value = true;
      addTearDown(() => FirstRunSignals.welcomeBack.value = false);
      await show(tester, const TodayPage());
      expect(key('today-requests'), findsNothing);
      await tester.tap(key('today-welcome-close'));
      await _settle(tester);
      expect(key('today-requests'), findsOneWidget);
      await rest(tester);
    });

    testWidgets('says nothing signed out, or before friends open', (
      tester,
    ) async {
      await show(tester, const TodayPage(), signedIn: false);
      expect(key('today-requests'), findsNothing);
      await show(tester, const TodayPage());
      expect(key('today-requests'), findsOneWidget);
      appState.lex.veteran = false;
      appState.stats.played = 0;
      appState.refresh();
      await _settle(tester);
      expect(key('today-requests'), findsNothing);
      await rest(tester);
    });

    testWidgets('fits a small phone with large text, in every language', (
      tester,
    ) async {
      for (final lang in enabledUiLangs) {
        applyUiLang(lang);
        for (final who in [
          [
            {...ben, 'name': 'wilhelmina_b_94'},
          ],
          [ada, ben, cleo],
        ]) {
          asking(who);
          await show(
            tester,
            const TodayPage(),
            size: const Size(360, 740),
            text: 1.3,
            signedIn: !players.signedIn,
          );
          later();
          await tester.runAsync(players.catchUp);
          await _settle(tester);
          expect(tester.takeException(), isNull, reason: lang);
          for (final p in tester.renderObjectList<RenderParagraph>(
            find.descendant(
              of: key('today-requests-open'),
              matching: find.byType(RichText),
            ),
          )) {
            expect(p.didExceedMaxLines, isFalse, reason: '$lang ${p.text}');
          }
        }
      }
      await rest(tester);
    });
  });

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
      {'row': 'xxgxg', 'word': 'crane', 'n': 0},
    ]);
    await guess(tester, 'slate');
    await until(
      tester,
      () => socket.sent.any((s) => s is Map && s['done'] == true),
    );
    expect(socket.sent, contains(equals({'done': true})));
    await until(tester, () => find.byType(VersusWheel).evaluate().isNotEmpty);
    expect(find.textContaining('ada is on row 2'), findsOneWidget);
    // yours is over: theirs is one tap away, in colours until letters come
    expect(find.byType(LiveStrip), findsNothing);
    expect(inWheel('you'), findsOneWidget);
    expect(key('versus-review-0'), findsOneWidget);
    expect(key('versus-review-1'), findsNothing);
    await tester.tap(key('versus-seat-1'));
    await tester.pump();
    expect(inWheel('ada'), findsOneWidget);
    expect(key('typed-0-1'), findsOneWidget);
    expect(key('typed-0-2'), findsNothing);
    expect(letters(tester), '');
    socket.tell({
      'them': {
        'words': ['scold'],
      },
    });
    await tester.pump();
    await tester.pump();
    expect(letters(tester), 'scold');
    socket.tell({
      'them': {
        'rows': ['gyxxx', 'gxgxg'],
        'words': ['scold', 'shape'],
        'typed': 0,
      },
    });
    await tester.pump();
    await tester.pump();
    expect(letters(tester), 'scoldshape');
    expect(find.text('on row 3 of 6'), findsNWidgets(2));
    // a swipe goes on to the next, round to yours
    await tester.fling(key('versus-live-boards'), const Offset(-200, 0), 900);
    await tester.pump();
    expect(inWheel('you'), findsOneWidget);
    await rest(tester);
  });

  /// A quartet of ten that is over: you, a hidden player who left with one row
  /// made, one who never played, and seven more.
  Map<String, Object?> ten() {
    const answers = ['ankle', 'first', 'image', 'sauce'];
    Map<String, Object?> player(Object face, int? score, List<String> g) => {
      'player': face,
      'done': g.isNotEmpty,
      if (g.isNotEmpty) ...{
        'score': score,
        'game': {'g': g},
      },
    };
    return {
      'id': 'v1',
      'lang': 'en',
      'mode': 'quartet',
      'puzzle': const VersusPuzzle(answers, length: 5, tries: 9).text,
      'ends': DateTime.now().millisecondsSinceEpoch - 1000,
      'over': true,
      'players': [
        player(me, 7, ['crane', 'slate', 'moist', ...answers]),
        for (var i = 0; i < 7; i++)
          player(
            {...ada, 'id': 'p$i', 'name': 'player $i'},
            i == 0 ? 4 : 5,
            [if (i > 0) 'raise', ...answers],
          ),
        player(const {}, null, ['crane']),
        player(ben, null, const []),
      ],
    };
  }

  testWidgets('ten in a quartet: everyone in a list, one board at a time', (
    tester,
  ) async {
    answer('GET /v1/versus', (_) => ten());
    await show(tester, '${Routes.versus}?id=v1');
    await until(tester, () => find.byType(VersusList).evaluate().isNotEmpty);
    // the first four, and you in place of the last of them
    expect(inWheel('you'), findsOneWidget);
    for (final (no, there) in [(0, true), (1, true), (3, true), (4, false)]) {
      expect(key('versus-seat-$no'), there ? findsOneWidget : findsNothing);
    }
    await tester.ensureVisible(key('versus-all'));
    await tester.tap(key('versus-all'));
    await tester.pump();
    expect(
      find.byWidgetPredicate((w) {
        final k = w.key;
        return k is ValueKey<String> && k.value.startsWith('versus-seat-');
      }),
      findsNWidgets(10),
    );
    // places are shared, and the ones who did not solve it come last
    final list = tester.widget<VersusList>(find.byType(VersusList)).table;
    expect(
      [for (final s in list.seats) s.place],
      [
        1, 2, 2, 2, 2, 2, 2, 8, 9, 9, //
      ],
    );
    expect(list.seats.last.said, 'not solved');
    expect(list.seats[8].said, '✕ 0 of 4');
    // theirs shows in place of yours, as it ended
    await tester.ensureVisible(key('versus-seat-1'));
    await tester.tap(key('versus-seat-1'));
    await _settle(tester);
    expect(inWheel('player 0'), findsOneWidget);
    expect(letters(tester), startsWith('ankle'));
    expect(letters(tester), isNot(contains('crane')));
    // (one who never played has nothing to open)
    await tester.ensureVisible(key('versus-seat-9'));
    await tester.tap(key('versus-seat-9'));
    await tester.pump();
    expect(inWheel('player 0'), findsOneWidget);
    expect(key('versus-review-9'), findsNothing);
    // the arrows go round all who have boards
    await tester.tap(key('versus-previous'));
    await _settle(tester);
    expect(inWheel('a player'), findsOneWidget);
    // the analysis of their game, from their row
    await tester.ensureVisible(key('versus-review-1'));
    await tester.tap(key('versus-review-1'));
    await _settle(tester);
    final review = tester.widget<MultiReviewPage>(find.byType(MultiReviewPage));
    expect(review.record.theirName, 'player 0');
    expect(review.record.guesses, ['ankle', 'first', 'image', 'sauce']);
    expect(tester.takeException(), isNull);
    await rest(tester);
  });

  testWidgets('the analysis of a classic game of theirs, once it is theirs', (
    tester,
  ) async {
    const puzzle = VersusPuzzle(['slate'], length: 5, tries: 6);
    final b = {'lang': 'en', 'mode': 'classic', 'puzzle': puzzle.text};
    answer('GET /v1/versus', (_) => kept(b, done: true, theirs: true));
    await show(tester, '${Routes.versus}?id=v1');
    await until(tester, () => find.byType(VersusList).evaluate().isNotEmpty);
    expect(key('versus-all'), findsNothing);
    await tester.tap(key('versus-next'));
    await _settle(tester);
    expect(inWheel('ada'), findsOneWidget);
    expect(letters(tester), 'craneplateslate');
    await tester.tap(key('versus-review-1'));
    await _settle(tester);
    final review = tester.widget<ReviewPage>(find.byType(ReviewPage));
    expect(review.record.theirName, 'ada');
    expect(review.record.guesses, ['crane', 'plate', 'slate']);
    expect(review.record.won, isTrue);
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
      finishDaily(appState);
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
      answer('GET /v1/versus', (_) => ten());
      await show(tester, '${Routes.versus}?id=v1', size: small, text: 1.3);
      await until(tester, () => find.byType(VersusList).evaluate().isNotEmpty);
      await tester.ensureVisible(key('versus-all'));
      await tester.tap(key('versus-all'));
      await tester.pump();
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
