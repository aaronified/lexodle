import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/google_account.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/profile.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/boards.dart';
import 'support/daily_done.dart';
import 'support/fake_sync_server.dart';
import 'support/fonts.dart';

/// The friends' and everyone's numbers on the screens that show them.

class _Google extends GoogleAccount {
  @override
  Future<String?> pick() async => null;
  @override
  Future<void> forget() async {}
  @override
  Future<Uint8List?> mark() async => null;
}

const ada = {'id': 'ada00000', 'name': 'ada', 'icon': 'flame', 'colour': 1};
const cleo = {'id': 'cleo0000', 'name': 'cleo', 'icon': 'bulb', 'colour': 3};
const me = {
  'id': 'me000000',
  'name': 'zed',
  'icon': 'ghost',
  'colour': 0,
  'you': true,
};

Map<String, Object?> style(String? id, {String mode = 'classic'}) => {
  'mode': mode,
  'style': id,
  'games': 64,
  'skill': 84,
  'luck': 9,
  'risk': 21,
  'habits': {
    'gambler': 14,
    'maximiser': 56,
    'eliminator': 11,
    'closer': 66,
    'prober': 12,
  },
};

Map<String, Object?> group(int players, {List<Object?>? scores}) => {
  'players': players,
  'played': players,
  'solved': players - 1,
  'mean': 4.1,
  'scores':
      scores ??
      [
        [3, players - 2],
        [4, 1],
        [null, 1],
      ],
  'skill': 77.4,
  'luck': -2,
  'risk': 18,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = FakeServer();
  final said = <String, List<Map<String, dynamic>>>{};
  final webClientId = GoogleAccount.webClientId;
  var who = 0;

  void answer(String route, Object Function(Map<String, dynamic> b) a) =>
      server.others[route] = (b) {
        (said[route] ??= []).add(b);
        return a(b);
      };

  void friends({bool some = true}) => answer(
    'GET /v1/friends',
    (_) => {
      'friends': [
        if (some)
          {
            ...ada,
            'done': 2,
            'plays': 5,
            'streak': 21,
            'wins': 3,
            'ties': 1,
            'losses': 2,
          },
      ],
      'requests': const [],
      'asked': const [],
      'blocked': const [],
    },
  );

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
    GoogleAccount.current = _Google();
    who++;
    await WordBank.languages();
    await appState.load();
    appState.forgetProgress();
    appState.history = History();
    // (a veteran: every step of the ladder is open)
    appState.stats.played = 500;
    appState.lex
      ..activated = true
      ..veteran = true;
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    answer('PUT /v1/player', (b) => {'id': 'me000000', ...b});
    answer('GET /v1/versus', (_) => {'versus': const []});
    answer('PUT /v1/styles', (_) => {});
    answer('PUT /v1/medals', (_) => {});
    friends();
    answer(
      'GET /v1/today',
      (_) => {
        'players': 8,
        'dailies': {
          'classic': {'friends': 1, 'done': 6},
        },
      },
    );
    answer(
      'GET /v1/stats',
      (b) => {
        'everyone': group(17),
        'friends': {...group(3), 'risk': null},
      },
    );
    answer(
      'GET /v1/styles',
      (b) => b.containsKey('id')
          ? {
              'styles': [style('analyst')],
            }
          : {
              'everyone': {'maverick': 3, 'sweeper': 5},
              'friends': {'maverick': 1, 'sweeper': 1},
            },
    );
    answer(
      'GET /v1/medals',
      (_) => {
        'players': 10,
        'have': {
          'wins_1': [1, 9],
          'wins_2': [0, 4],
        },
      },
    );
    answer('GET /v1/trends', (b) {
      final n = (b['from'] as String).split(',').length;
      Map<String, Object?> one(int players, num skill) => {
        'players': players,
        'games': 2.6,
        'skill': skill,
        'luck': 3,
        'risk': 12,
      };
      return {
        'everyone': [
          for (var i = 0; i < n; i++) i < 9 ? null : one(8, 60 + i / 3),
        ],
        'friends': [
          for (var i = 0; i < n; i++) i < 20 ? null : one(2, 70 + i / 4),
        ],
      };
    });
    answer('GET /v1/board', (_) {
      final board = {
        'of': 17,
        'rows': [
          {
            'place': 1,
            'player': {...ada, 'friend': true},
            'score': 3,
            'skill': 94,
            'luck': 12,
            'risk': 4,
            'style': style('analyst'),
          },
          {'place': 2, 'player': cleo, 'score': 3, 'style': style(null)},
          {
            'place': 3,
            'player': const <String, Object?>{},
            'score': 4,
            'style': style('maverick'),
          },
          {'place': 4, 'player': me, 'score': 4},
        ],
      };
      return boards(board, board);
    });
    await players.start();
    await socialStats.start();
    await appSync.start();
  });

  tearDown(() async {
    GoogleAccount.webClientId = webClientId;
    applyUiLang('en');
    await appSync.signOut();
  });

  Finder key(String k) => find.byKey(ValueKey(k));
  Finder inside(String k, String text) =>
      find.descendant(of: key(k), matching: find.text(text));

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
        final r = await appSync.signIn(idToken('stats$who'));
        if (r == SignInResult.askGames) appSync.addGames();
        await Future<void>.delayed(const Duration(milliseconds: 80));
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

  /// Ends the timers of toasts, analyses and pages.
  Future<void> rest(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  }

  /// A few weeks of classic games, up to today.
  void play({int games = 40}) {
    for (var i = games - 1; i >= 0; i--) {
      appState.history.add(
        at: DateTime.now()
            .subtract(Duration(days: i * 5))
            .millisecondsSinceEpoch,
        lang: 'en',
        mode: GameMode.classic,
        length: 5,
        tries: 6,
        pool: 3000,
        answers: const ['slate'],
        won: true,
        guesses: [
          for (final (n, w) in const ['crane', 'moist', 'slate'].indexed)
            GuessRow(
              game: 0,
              n: n,
              word: w,
              skill: 70.0 + i % 9,
              luck: i % 7 - 3,
              risk: 12,
              before: const [3000, 90, 12][n],
              after: const [90, 12, 1][n],
              rank: 5,
              fits: n > 1,
              greens: n > 1 ? 3 : 0,
            ),
        ],
      );
    }
    appState.updateStyle(lang: 'en', mode: GameMode.classic);
  }

  for (final tiles in [false, true]) {
    testWidgets(
      'the today tab says who finished each daily (${tiles ? 'tiles' : 'list'})',
      (tester) async {
        appState.setTodayTiles(tiles);
        appState.chooseDaily('en', GameMode.quartet, on: true);
        await show(tester, const TodayPage());
        // look: today-$tiles
        expect(inside('done-by-classic', '1'), findsOneWidget);
        expect(inside('done-by-classic', '75%'), findsOneWidget);
        // (one that nobody finished)
        expect(inside('done-by-quartet', '0'), findsOneWidget);
        expect(inside('done-by-quartet', '0%'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp('1 friend, 75% of players: finished')),
          findsOneWidget,
        );
        await rest(tester);
      },
    );
  }

  testWidgets('with no friends the today tab shows everyone alone', (
    tester,
  ) async {
    friends(some: false);
    await show(tester, const TodayPage());
    expect(inside('done-by-classic', '75%'), findsOneWidget);
    expect(inside('done-by-classic', '1'), findsNothing);
    await rest(tester);
  });

  testWidgets('signed out the today tab is as it was', (tester) async {
    await show(tester, const TodayPage(), signedIn: false);
    expect(key('done-by-classic'), findsNothing);
    expect(said['GET /v1/today'], isNull);
    await rest(tester);
  });

  testWidgets('a leaderboard adds up, and a tap shows a playstyle', (
    tester,
  ) async {
    answer('POST /v1/friends', (_) => const {});
    finishDaily(appState);
    await show(tester, Routes.leaderboard);
    // look: board
    expect(said['GET /v1/stats']!.single, {
      'lang': 'en',
      'mode': 'classic',
      'day': dailyDate(),
      'days': '1',
    });
    expect(key('tries-bars'), findsOneWidget);
    expect(inside('board-stats', '3 friends'), findsOneWidget);
    expect(inside('board-stats', 'all 17'), findsOneWidget);
    expect(inside('board-stats', '94%'), findsOneWidget); // 16 of 17 solved
    expect(inside('board-stats', '88%'), findsOneWidget); // 15 took three

    // one who shows the name: the playstyle, and what can be done
    await tester.tap(key('board-1'));
    await _settle(tester);
    // look: player-named
    expect(find.text('not rated yet'), findsOneWidget);
    expect(find.textContaining('not enough early'), findsOneWidget);
    expect(find.text('56%'), findsOneWidget);
    expect(key('player-versus'), findsOneWidget);
    await tester.tap(key('player-add'));
    await _settle(tester);
    expect(said['POST /v1/friends'], [
      {'id': 'cleo0000'},
    ]);
    expect(key('player-versus'), findsNothing);

    // a friend is one already
    await tester.tap(key('board-0'));
    await _settle(tester);
    // look: player-friend
    expect(inside('their-style', ''), findsNothing);
    expect(find.text('analyst'), findsOneWidget);
    expect(key('player-add'), findsNothing);
    expect(key('player-versus'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);

    // across a block: nothing that says who it is
    await tester.tap(key('board-2'));
    await _settle(tester);
    // look: player-hidden
    expect(find.text('maverick'), findsOneWidget);
    expect(find.text('a player'), findsNWidgets(2));
    expect(key('player-add'), findsNothing);
    expect(key('player-versus'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);

    // yourself, before anything was sent
    await tester.tap(key('board-3'));
    await _settle(tester);
    expect(find.text('it takes 10 games in a mode.'), findsOneWidget);
    expect(key('player-versus'), findsNothing);
    await tester.tapAt(const Offset(10, 10));
    await _settle(tester);

    // over more days the tries of one daily say nothing
    await tester.tap(key('span-week'));
    await _settle(tester);
    // look: board-week
    expect(said['GET /v1/stats']!.last['days'], '7');
    expect(key('board-stats'), findsOneWidget);
    expect(key('tries-bars'), findsNothing);
    await rest(tester);
  });

  testWidgets('with too few players a leaderboard has only its places', (
    tester,
  ) async {
    answer('GET /v1/stats', (_) => {'everyone': null, 'friends': null});
    finishDaily(appState);
    await show(tester, Routes.leaderboard);
    expect(find.text('17 played today'), findsOneWidget);
    expect(key('board-stats'), findsNothing);
    await rest(tester);
  });

  testWidgets("a friend's page has their playstyle", (tester) async {
    answer('GET /v1/friends/day', (_) => {'dailies': const []});
    await show(tester, Routes.friends);
    await tester.tap(key('friend-ada00000'));
    await _settle(tester);
    // look: friend
    expect(inside('friend-style', 'analyst'), findsOneWidget);
    expect(inside('friend-style', 'playstyle · classic'), findsOneWidget);
    await tester.tap(key('friend-style'));
    await _settle(tester);
    expect(find.text('early game'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('who has an achievement is counted for each level', (
    tester,
  ) async {
    appState.achOf('en')['wins'] = AchState(times: 1, dates: ['2026-12-01']);
    await show(tester, Routes.achievements);
    // look: achievements
    expect(said['GET /v1/medals'], isNotEmpty);
    final wins = achievementById('wins')!;
    expect(inside('shares-wins', '90%'), findsOneWidget);
    expect(inside('shares-wins', '40%'), findsOneWidget);
    expect(inside('shares-wins', '0%'), findsNWidgets(wins.count - 2));
    expect(inside('shares-wins', '1'), findsOneWidget);
    expect(inside('shares-wins', '0'), findsNWidgets(wins.count - 1));
    // the popup says it in words
    await tester.tap(key('wins-row'));
    await _settle(tester);
    // look: achievement
    expect(inside('have-wins-0', '90%'), findsOneWidget);
    expect(inside('have-wins-0', 'have it'), findsOneWidget);
    expect(inside('have-wins-1', '40%'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('signed out an achievement has the dots of its levels', (
    tester,
  ) async {
    await show(tester, Routes.achievements, signedIn: false);
    expect(key('levels-wins'), findsOneWidget);
    expect(key('shares-wins'), findsNothing);
    await rest(tester);
  });

  testWidgets('the playstyle page says who else plays this way', (
    tester,
  ) async {
    play();
    expect(appState.styleOf('en')?.id, 'maverick');
    await show(tester, Routes.playstyle);
    // look: playstyle
    expect(inside('style-others', '1'), findsOneWidget);
    expect(inside('style-others', '38%'), findsOneWidget);
    expect(inside('style-others', 'play this way'), findsOneWidget);
    await rest(tester);
  });

  testWidgets('the history draws the others beside the player', (tester) async {
    play();
    await show(tester, Routes.history);
    expect(key('group-chart'), findsNothing);
    await tester.tap(key('trend-with'));
    await _settle(tester);
    // look: history
    expect(key('group-chart'), findsOneWidget);
    expect(find.text('everyone'), findsOneWidget);
    final asked = said['GET /v1/trends']!.last;
    expect((asked['from'] as String).split(','), hasLength(50));
    expect(asked['day'], dailyDate());
    expect(find.textContaining('all 8, 3 games each'), findsOneWidget);
    // another measure, and another period
    await tester.tap(key('with-luck'));
    await tester.tapAt(
      tester.getTopLeft(key('group-chart')) + const Offset(60, 40),
    );
    await _settle(tester);
    // look: history-luck
    expect(find.textContaining('all 8'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.tap(key('trend-yours'));
    await _settle(tester);
    expect(key('group-chart'), findsNothing);
    await rest(tester);
  });

  testWidgets('the end of a daily adds the others up', (tester) async {
    answer(
      'POST /v1/results',
      (_) => {
        'place': 1,
        'of': 17,
        'everyone': [
          [3, 80, 1, 20],
          [null, 40, -3, 60],
        ],
        'friends': const [],
      },
    );
    answer('GET /v1/results', (_) => server.others['POST /v1/results']!({}));
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final daily = Daily.of(bank)!;
    await show(tester, GamePage(bank: bank, daily: daily));
    for (final ch in daily.answer.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    for (var i = 0; i < 100 && said['GET /v1/stats'] == null; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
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
    await _settle(tester);
    // look: end
    final section = find.byKey(
      const ValueKey('compare-section'),
      skipOffstage: false,
    );
    Finder there(Finder f) =>
        find.descendant(of: section, matching: f, skipOffstage: false);
    expect(there(find.byKey(const ValueKey('tries-bars'))), findsOneWidget);
    expect(there(find.text('all 17')), findsOneWidget);
    expect(there(find.text('3 friends')), findsOneWidget);
    expect(said['GET /v1/stats']!.single['day'], daily.date);
    await rest(tester);
  });

  // the pages on a small phone, with large text, in the longest languages
  for (final code in ['de', 'ru', 'hu', 'tr', 'ro']) {
    testWidgets('nothing is cut off on a small phone in $code', (tester) async {
      applyUiLang(code);
      const small = Size(320, 640);
      answer('GET /v1/friends/day', (_) => {'dailies': const []});
      appState.achOf('en')['wins'] = AchState(times: 1, dates: ['2026-12-01']);
      play();
      for (final tiles in [false, true]) {
        appState.setTodayTiles(tiles);
        await show(tester, const TodayPage(), size: small, text: 1.3);
        expect(tester.takeException(), isNull);
      }
      finishDaily(appState);
      appState.profile = Profile();
      await show(tester, Routes.leaderboard, size: small, text: 1.3);
      // look: small-board-$code
      expect(key('board-name'), findsOneWidget);
      await tester.scrollUntilVisible(
        key('board-stats'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.scrollUntilVisible(
        key('board-1'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(key('board-1'));
      await tester.pump();
      await tester.tap(key('board-1'));
      await _settle(tester);
      expect(key('player-versus'), findsOneWidget);
      // look: small-player-$code
      expect(tester.takeException(), isNull);
      for (final route in [Routes.achievements, Routes.history]) {
        await show(tester, route, size: small, text: 1.3);
        expect(tester.takeException(), isNull, reason: route);
      }
      await tester.scrollUntilVisible(
        key('trend-with'),
        100,
        scrollable: find
            .descendant(
              of: find.byType(ListView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(key('trend-with'));
      await tester.pump();
      await tester.tap(key('trend-with'));
      await _settle(tester);
      // look: small-history-$code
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
