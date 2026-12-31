import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/custom_game.dart';
import 'package:lexodle/custom_game_page.dart';
import 'package:lexodle/custom_mode.dart';
import 'package:lexodle/custom_words.dart';
import 'package:lexodle/hearts.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/live_socket.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/players_ui.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sync.dart';
import 'package:lexodle/ui.dart' show MarkTile;
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/versus_table.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_sync_server.dart';
import 'support/fonts.dart';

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
const me = {
  'id': 'me000000',
  'name': 'zed',
  'icon': 'ghost',
  'colour': 0,
  'you': true,
};

/// Where custom modes are put together, their games alone, and their duels.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final server = FakeServer();
  final said = <String, List<Map<String, dynamic>>>{};
  var who = 0;
  late _Socket socket;
  late Language en;

  void answer(String route, Object Function(Map<String, dynamic> b) a) =>
      server.others[route] = (b) {
        (said[route] ??= []).add(b);
        return a(b);
      };

  setUpAll(() async {
    await loadAppFonts();
    Sync.clientFactory = server.client;
    en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    await CustomWords.load(en, const CustomMode());
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    server
      ..accounts.clear()
      ..sessions.clear()
      ..others.clear();
    said.clear();
    who++;
    await appState.load();
    appState.forgetProgress();
    appState.progress.clear();
    appState.history = History();
    appState.setup(lang: 'en', length: 5);
    appState.lex.veteran = true;
    for (var i = 0; i < customSlots; i++) {
      appState.setCustomMode(i, CustomMode.starters[i]);
    }
    answer('GET /v1/player', (_) => {'id': 'me000000', 'named': true});
    answer('PUT /v1/player', (b) => {'id': 'me000000', ...b});
    answer(
      'GET /v1/friends',
      (_) => {
        'friends': [
          {
            ...ada,
            'done': 0,
            'plays': 5,
            'streak': 1,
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
    await players.start();
    await appSync.start();
    socket = _Socket();
    VersusGame.connector = (_, _) async => socket;
    addTearDown(() => VersusGame.connector = connectLive);
  });

  tearDown(() async {
    applyUiLang('en');
    await appSync.signOut();
  });

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.runAsync(() => Future<void>.delayed(Duration.zero));
      await t.pump(const Duration(milliseconds: 60));
    }
  }

  Future<void> show(
    WidgetTester t,
    Object page, {
    Size size = const Size(412, 1700),
    double text = 1,
    bool signedIn = false,
  }) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    if (signedIn) {
      await t.runAsync(() async {
        final r = await appSync.signIn(idToken('custom$who'));
        if (r == SignInResult.askGames) appSync.addGames();
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
    }
    await t.pumpWidget(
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
        home: page is Widget ? page : const Scaffold(),
      ),
    );
    if (page is String) {
      unawaited(
        t.state<NavigatorState>(find.byType(Navigator)).pushNamed(page),
      );
    }
    await settle(t);
  }

  Future<void> until(WidgetTester t, bool Function() so) async {
    for (var i = 0; i < 60 && !so(); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await t.pump(const Duration(milliseconds: 50));
    }
    await settle(t);
  }

  Future<void> rest(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 40));
  }

  Future<void> type(WidgetTester t, String word) async {
    for (final ch in word.split('')) {
      await t.sendKeyEvent(LogicalKeyboardKey(ch.codeUnitAt(0)), character: ch);
    }
  }

  Future<void> guess(WidgetTester t, String word) async {
    await type(t, word);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(seconds: 2));
  }

  Future<CustomWords> wordsOf(WidgetTester t, CustomMode m) async =>
      (await t.runAsync(() => CustomWords.load(en, m)))!;

  Mark? mark(WidgetTester t, String k) => t.widget<MarkTile>(key(k)).mark;

  bool enabled(WidgetTester t, String k) =>
      t.widget<ButtonStyleButton>(key(k)).onPressed != null;

  Future<void> tap(WidgetTester t, String k) async {
    await t.ensureVisible(key(k));
    await t.pump();
    await t.tap(key(k));
    await settle(t);
  }

  testWidgets('a mode is put together in its slot, and kept', (t) async {
    await show(t, Routes.customModes);
    expect(find.text('custom modes'), findsOneWidget);
    await tap(t, 'custom-slot-1');
    expect(t.widget<Text>(key('custom-name')).data, 'time trial');

    // a run is on one word at a time, and the reason is there to read
    await tap(t, 'custom-quartet');
    expect(appState.customMode(1).boards, 1);
    expect(find.textContaining('one word at a time'), findsOneWidget);
    await tap(t, 'custom-no-limit');
    await tap(t, 'custom-quartet');
    await tap(t, 'custom-limit');
    await tap(t, 'custom-rescue');
    await tap(t, 'custom-blind');
    // blind shuts out lockdown and liar, which a tap does not turn on
    await tap(t, 'custom-lockdown');
    await tap(t, 'custom-liar');
    expect(appState.customMode(1).rules, {
      CustomRule.quartet,
      CustomRule.limit,
      CustomRule.rescue,
      CustomRule.blind,
    });
    expect(find.text('blind shows no colours to lie about'), findsOneWidget);
    expect(
      t.widget<Text>(key('custom-name')).data,
      'quartet · blind · rescue · time limit',
    );
    // the others are as they were, also when the app starts again
    expect(appState.customMode(0).code, CustomMode.starters[0].code);
    final code = appState.customMode(1).code;
    await t.runAsync(appState.load);
    expect(appState.customMode(1).code, code);
    expect(appState.customMode(2).code, CustomMode.starters[2].code);
    await rest(t);
  });

  testWidgets('the packs: an answer is a guess, and few answers no game', (
    t,
  ) async {
    await show(t, Routes.customModes);
    await tap(t, 'custom-slot-0');
    expect(enabled(t, 'custom-play'), isTrue);
    await tap(t, 'custom-targets');
    // (one pack stays on)
    await t.tap(key('pack-normal'));
    await settle(t);
    expect(appState.customMode(0).targets, ['normal']);
    await t.tap(key('pack-minerals'));
    await settle(t);
    await t.tap(key('pack-normal'));
    await settle(t);
    expect(appState.customMode(0).targets, ['minerals']);
    await t.tap(key('sheet-close').last);
    await settle(t);
    await tap(t, 'custom-guesses');
    // the pack of the answers is on, and stays so
    await t.tap(key('pack-minerals'));
    await settle(t);
    expect(appState.customMode(0).guesses, ['normal']);
    await t.tap(key('sheet-close').last);
    await settle(t);
    expect(find.text('normal words, minerals & elements'), findsOneWidget);
    appState.setCustomMode(0, appState.customMode(0).copyWith(length: 4));
    await settle(t);
    expect(key('custom-why'), findsOneWidget);
    expect(find.textContaining('at least 50'), findsOneWidget);
    expect(enabled(t, 'custom-play'), isFalse);
    expect(enabled(t, 'custom-duel'), isFalse);
    // a language with normal words alone has nothing to pick
    appState.setup(lang: 'fr');
    await until(t, () => key('custom-targets').evaluate().isEmpty);
    await until(t, () => enabled(t, 'custom-play'));
    expect(key('custom-targets'), findsNothing);
    expect(enabled(t, 'custom-play'), isTrue);
    appState.setup(lang: 'en');
    await rest(t);
  });

  testWidgets('a game is left and gone on with, then ends uncounted', (
    t,
  ) async {
    const m = CustomMode(
      rules: {CustomRule.quartet, CustomRule.rescue, CustomRule.limit},
    );
    appState.setCustomMode(0, m);
    await show(t, Routes.customModes);
    await tap(t, 'custom-slot-0');
    await tap(t, 'custom-play');
    expect(find.byType(CustomGamePage), findsOneWidget);
    // three words on a panel on each board, and no guess made
    expect(key('given-panel'), findsNWidgets(4));
    expect(find.textContaining('0 guesses'), findsOneWidget);
    final played = appState.stats.played;
    await guess(t, 'crane');
    expect(find.textContaining('1 guess'), findsOneWidget);
    await type(t, 'mo');
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await settle(t);
    expect(find.text('continue'), findsOneWidget);
    await tap(t, 'custom-play');
    expect(find.textContaining('1 guess'), findsOneWidget);
    final kept = appState.progressFor('c|0')!;
    final puzzle = CustomPuzzle.parse(kept['p'] as String)!;
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    for (final w in puzzle.answers) {
      if (w != 'crane') await guess(t, w);
    }
    await settle(t);
    expect(find.textContaining('solved in'), findsWidgets);
    expect(
      find.text('a custom game is not in your statistics'),
      findsOneWidget,
    );
    expect(appState.stats.played, played);
    expect(appState.history.games, isEmpty);
    expect(appState.progressFor('c|0'), isNull);
    await t.tap(find.text('replay'));
    await settle(t);
    expect(find.textContaining('0 guesses'), findsOneWidget);
    await rest(t);
  });

  testWidgets('a changed mode does not open the game of the one before', (
    t,
  ) async {
    appState.saveProgress('c|0', {
      'l': 'en',
      'c': const CustomMode().code,
      'p': const CustomPuzzle(CustomMode(), ['crane'], 1).text,
      'g': ['moist'],
    });
    const m = CustomMode(rules: {CustomRule.duo});
    await show(t, CustomGamePage(words: await wordsOf(t, m), mode: m, slot: 0));
    expect(key('tile-1-0-0'), findsOneWidget);
    expect(find.text('moist'), findsNothing);
    expect(appState.progressFor('c|0'), isNull);
    await rest(t);
  });

  testWidgets('blind shows counts alone until the end', (t) async {
    const m = CustomMode(rules: {CustomRule.blind, CustomRule.rescue});
    await show(
      t,
      CustomGamePage(
        words: await wordsOf(t, m),
        mode: m,
        puzzle: const CustomPuzzle(
          m,
          ['crane'],
          1,
          given: ['cloud', 'fight', 'jumpy'],
        ),
      ),
    );
    expect(mark(t, 'tile-0-0'), isNull);
    // a colour of the player's own
    await t.tap(key('tile-0-0'));
    await t.pump();
    expect(mark(t, 'tile-0-0'), Mark.absent);
    await guess(t, 'moist');
    expect(mark(t, 'tile-3-0'), isNull);
    await guess(t, 'crane');
    await settle(t);
    expect(mark(t, 'tile-0-0'), Mark.correct);
    expect(mark(t, 'tile-3-0'), Mark.absent);
    await rest(t);
  });

  testWidgets('a trial: the clock ends it, and it pauses out of sight', (
    t,
  ) async {
    const m = CustomMode(rules: {CustomRule.trial, CustomRule.lockdown});
    var now = Duration.zero;
    await show(
      t,
      CustomGamePage(
        words: await wordsOf(t, m),
        mode: m,
        puzzle: const CustomPuzzle(m, ['crane', 'moist', 'bulky'], 1),
        clock: () => now,
      ),
    );
    await guess(t, 'crate');
    // (what is green stays in its place)
    expect(mark(t, 'tile-0-0'), Mark.correct);
    await type(t, 'n');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(seconds: 3));
    now += const Duration(seconds: 9);
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('crane'), findsWidgets);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await t.pump();
    expect(key('custom-paused'), findsOneWidget);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.tap(key('custom-paused'));
    await t.pump();
    expect(key('custom-paused'), findsNothing);
    await guess(t, 'moist');
    now += const Duration(minutes: 9);
    await t.pump(const Duration(seconds: 1));
    await settle(t);
    expect(find.textContaining('solved'), findsWidgets);
    expect(find.text('replay'), findsOneWidget);
    await rest(t);
  });

  Map<String, Object?> versus(
    String puzzle, {
    bool live = false,
    bool over = false,
    bool done = false,
    List<Map<String, Object?>>? all,
  }) => {
    'id': 'v1',
    'lang': 'en',
    'mode': 'custom',
    'puzzle': puzzle,
    'live': live,
    'starts': null,
    'ends': DateTime.now().millisecondsSinceEpoch + (over ? -1 : 86400000),
    'over': over,
    'players':
        all ??
        [
          {'player': me, 'done': done},
          {'player': ada, 'done': false},
        ],
  };

  testWidgets('a duel fixes the mode as it is, and is played once', (t) async {
    const m = CustomMode(rules: {CustomRule.duo, CustomRule.rescue});
    appState.setCustomMode(0, m);
    late Map<String, dynamic> made;
    answer('POST /v1/versus', (b) => versus((made = b)['puzzle'] as String));
    answer(
      'GET /v1/versus',
      (b) => b['id'] == null
          ? {'versus': const []}
          : versus(made['puzzle'] as String),
    );
    answer(
      'POST /v1/versus/result',
      (_) => versus(made['puzzle'] as String, done: true),
    );
    await show(t, Routes.customModes, signedIn: true);
    await tap(t, 'custom-slot-0');
    await tap(t, 'custom-duel');
    expect(key('versus-custom'), findsOneWidget);
    await until(t, () => key('found-ada00000').evaluate().isNotEmpty);
    await tap(t, 'found-ada00000');
    await tap(t, 'versus-play');
    await until(t, () => find.byType(CustomGamePage).evaluate().isNotEmpty);
    expect(made['mode'], 'custom');
    expect(made['with'], ['ada00000']);
    final puzzle = CustomPuzzle.parse(made['puzzle'] as String)!;
    expect(puzzle.mode.rules, m.rules);
    // the slot can change now, the duel does not
    appState.setCustomMode(0, const CustomMode());
    expect(key('given-panel'), findsNWidgets(2));
    await guess(t, puzzle.answers.first);
    await guess(t, puzzle.answers.last);
    await until(t, () => said['POST /v1/versus/result'] != null);
    final sent = said['POST /v1/versus/result']!.single;
    expect(sent['score'], 2);
    expect((sent['game'] as Map)['g'], puzzle.answers);
    // opened again it is over: it cannot be played twice
    await rest(t);
    await show(t, '${Routes.versus}?id=v1', signedIn: true);
    await until(t, () => find.byType(VersusList).evaluate().isNotEmpty);
    expect(find.textContaining('solved in 2'), findsWidgets);
    expect(appState.history.games, isEmpty);
    await rest(t);
  });

  testWidgets('the new versus sheet leads to the custom modes', (t) async {
    await show(t, Routes.versus, signedIn: true);
    await tap(t, 'versus-new');
    await tap(t, 'versus-to-custom');
    await until(t, () => key('custom-duel').evaluate().isNotEmpty);
    expect(key('versus-to-custom'), findsNothing);
    await rest(t);
  });

  test('the slots go into a backup and come back', () {
    const m = CustomMode(length: 7, rules: {CustomRule.liar});
    appState.setCustomMode(2, m);
    final text = backupToText(appState);
    appState.setCustomMode(2, const CustomMode());
    final back = parseBackup(text);
    appState.restore(
      settings: back.settings,
      stats: back.stats,
      ach: back.achievements,
    );
    expect(appState.customMode(2).code, m.code);
  });

  testWidgets('ten in a rescue quartet, over: each one\'s boards', (t) async {
    const m = CustomMode(rules: {CustomRule.quartet, CustomRule.rescue});
    const answers = ['ankle', 'first', 'image', 'sauce'];
    final puzzle = const CustomPuzzle(
      m,
      answers,
      1,
      given: ['howdy', 'jumpy', 'vivid'],
    ).text;
    Map<String, Object?> player(Object face, int? score, List<String> g) => {
      'player': face,
      'done': true,
      'score': score,
      'game': {'g': g},
    };
    answer(
      'GET /v1/versus',
      (b) => versus(
        puzzle,
        over: true,
        all: [
          player(me, 5, ['crane', ...answers]),
          for (var i = 0; i < 9; i++)
            player(
              {...ada, 'id': 'p$i', 'name': 'player $i'},
              i == 0 ? 4 : 6,
              [
                if (i > 0) ...['crane', 'moist'],
                ...answers,
              ],
            ),
        ],
      ),
    );
    await show(t, '${Routes.versus}?id=v1', signedIn: true);
    await until(t, () => find.byType(VersusList).evaluate().isNotEmpty);
    expect(t.takeException(), isNull);
    expect(find.text('solved in 5'), findsWidgets);
    expect(key('versus-review-1'), findsNothing);
    await tap(t, 'versus-seat-1');
    // theirs, laid out as yours: the given words are there too
    expect(key('given-panel'), findsNWidgets(4));
    expect(mark(t, 'tile-3-0'), Mark.correct);
    expect(t.takeException(), isNull);
    await rest(t);
  });

  testWidgets('a live blind one tells the other counts, never places', (
    t,
  ) async {
    const m = CustomMode(rules: {CustomRule.blind});
    final puzzle = const CustomPuzzle(m, ['slate'], 1).text;
    answer('GET /v1/versus', (_) => versus(puzzle, live: true));
    answer(
      'POST /v1/versus/result',
      (_) => versus(puzzle, live: true, done: true),
    );
    await show(t, '${Routes.versus}?id=v1', signedIn: true);
    await until(t, () => find.byType(LiveLobby).evaluate().isNotEmpty);
    expect(find.textContaining('blind in english'), findsOneWidget);
    final now = DateTime.now().millisecondsSinceEpoch;
    socket.tell({
      'now': now,
      'starts': now - 1000,
      'ends': now + 299000,
      'you': {'rows': const [], 'done': false},
      'them': {
        'rows': ['gyxxx'],
        'typed': 2,
        'done': false,
        'here': true,
      },
    });
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(LiveStrip), findsOneWidget);
    expect(find.text('on row 2 of 10'), findsOneWidget);
    await guess(t, 'crane');
    // (the a and the e are right: the row tells how many, not which)
    expect(socket.sent.whereType<Map>().where((m) => m.containsKey('row')), [
      {'row': 'ggxxx', 'word': 'crane', 'n': 0},
    ]);
    await rest(t);
  });

  testWidgets('a duel of a pack this app does not have asks to update', (
    t,
  ) async {
    for (final puzzle in [
      const CustomPuzzle(CustomMode(targets: ['newer']), ['crane'], 1).text,
      // (one for adults is shut until the player opened it)
      const CustomPuzzle(CustomMode(targets: ['after_dark']), [
        'crane',
      ], 1).text,
    ]) {
      answer('GET /v1/versus', (_) => versus(puzzle));
      await show(t, '${Routes.versus}?id=v1', signedIn: true);
      await until(t, () => find.byType(SnackBar).evaluate().isNotEmpty);
      expect(find.byType(CustomGamePage), findsNothing);
      expect(find.textContaining('newer version'), findsOneWidget);
      await rest(t);
    }
  });

  testWidgets('a run\'s board ends above the words over it', (t) async {
    for (final m in const [
      CustomMode(rules: {CustomRule.trial, CustomRule.lockdown}),
      CustomMode(rules: {CustomRule.blitz}),
    ]) {
      final words = await wordsOf(t, m);
      for (final size in const [Size(384, 764), Size(360, 580)]) {
        await show(
          t,
          CustomGamePage(words: words, mode: m, random: Random(1)),
          size: size,
        );
        final board = t.getRect(key('boards-scroll'));
        final over = m.has(CustomRule.lockdown)
            ? find.byType(HeartsRow)
            : key('custom-status');
        expect(
          board.bottom,
          lessThanOrEqualTo(t.getRect(over).top + .5),
          reason: '${m.code} $size',
        );
        expect(t.takeException(), isNull);
        await rest(t);
      }
    }
  });

  testWidgets('it all fits a small phone with large text, in long languages', (
    t,
  ) async {
    const all = CustomMode(
      rules: {
        CustomRule.relay,
        CustomRule.lockdown,
        CustomRule.limit,
        CustomRule.rescue,
      },
    );
    for (final ui in ['en', 'de', 'uk', 'hu']) {
      applyUiLang(ui);
      for (final m in [
        all,
        const CustomMode(rules: {CustomRule.blitz, CustomRule.blind}),
      ]) {
        appState.setCustomMode(0, m);
        await show(
          t,
          Routes.customModes,
          size: const Size(320, 640),
          text: 1.3,
        );
        await t.drag(key('custom-list'), const Offset(0, -400));
        await t.pump();
        await t.drag(key('custom-list'), const Offset(0, -900));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$ui ${m.code}');
        await show(
          t,
          CustomGamePage(
            words: await wordsOf(t, m),
            mode: m,
            random: Random(1),
          ),
          size: const Size(320, 640),
          text: 1.3,
        );
        expect(t.takeException(), isNull, reason: '$ui game ${m.code}');
        await t.tap(key('custom-rules'));
        await settle(t);
        expect(t.takeException(), isNull, reason: '$ui rules ${m.code}');
        await rest(t);
      }
    }
  });
}
