import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/first_run/first_run_flow.dart';
import 'package:lexodle/first_run/first_run_state.dart';
import 'package:lexodle/first_run/language_theme_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _fake(String name, Map<String, VoidCallback> buttons) => Scaffold(
  body: Column(
    children: [
      Text(name),
      for (final e in buttons.entries)
        TextButton(onPressed: e.value, child: Text('${name}_${e.key}')),
    ],
  ),
);

FirstRunScreens _screens([List<String>? log]) => FirstRunScreens(
  signIn: (isNew, skip, start) =>
      _fake('signIn', {'new': isNew, 'skip': skip, 'start': start}),
  language: (start, skip) => _fake('language', {'start': start, 'skip': skip}),
  game: (done, close, practice) =>
      _fake(practice ? 'practice' : 'game', {'done': done, 'close': close}),
  gateway: (okay, replay) => _fake('gateway', {'okay': okay, 'replay': replay}),
  lex: (okay) => _fake('lex', {'okay': okay}),
  offer: (learn, skip) => _fake('offer', {'learn': learn, 'skip': skip}),
  tour: (learn, done) =>
      _fake('tour', {'learn': () => learn(GameMode.quartet), 'done': done}),
  lesson: (mode, done) {
    log?.add(mode.name);
    return _fake('lesson', {'done': done});
  },
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Future<void> fresh([Map<String, Object> prefs = const {}]) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true, ...prefs});
    appState.stats.played = 0;
    appState.lex.veteran = false;
    await appState.load();
    appState.stats.played = 0;
    appState.lex.veteran = false;
    appState.signInSkipped = true;
    appState.newUi = true;
    FirstRunSignals.chooseDailiesPending = false;
  }

  Future<void> show(WidgetTester tester, Widget home) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(MaterialApp(home: home));
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  tearDown(() => appState.newUi = false);

  testWidgets('a new player lands on the language page', (tester) async {
    await fresh();
    await show(
      tester,
      HomeSwitch(screens: FirstRunScreens(game: _screens().game)),
    );
    expect(find.byType(LanguageThemePage), findsOneWidget);
    expect(find.text('start playing'), findsOneWidget);
    expect(find.text('i know how lexodle works'), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
  });

  testWidgets('the order: game, gateway, offer, tour, gateway, today', (
    tester,
  ) async {
    await fresh();
    final seen = <String>[];
    await show(tester, HomeSwitch(screens: _screens(seen)));
    expect(find.text('language'), findsOneWidget);
    await tap(tester, 'language_start');
    expect(find.text('game'), findsOneWidget);
    await tap(tester, 'game_done');
    expect(appState.firstRunStage, 1);
    // the win meets lex and hints first
    expect(find.text('lex'), findsOneWidget);
    await tap(tester, 'lex_okay');
    expect(find.text('gateway'), findsOneWidget);
    await tap(tester, 'gateway_okay');
    expect(find.text('offer'), findsOneWidget);
    await tap(tester, 'offer_learn');
    expect(find.text('tour'), findsOneWidget);
    await tap(tester, 'tour_learn');
    expect(find.text('lesson'), findsOneWidget);
    await tap(tester, 'lesson_done');
    expect(find.text('tour'), findsOneWidget);
    expect(seen, ['quartet']);
    await tap(tester, 'tour_done');
    expect(find.text('gateway'), findsOneWidget);
    expect(appState.firstRunDone, isFalse);
    expect(appState.firstRunToured, isTrue);
    await tap(tester, 'gateway_okay');
    expect(appState.firstRunDone, isTrue);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('closing the game ends on the gateway', (tester) async {
    await fresh();
    await show(tester, HomeSwitch(screens: _screens()));
    await tap(tester, 'language_start');
    await tap(tester, 'game_close');
    expect(find.text('lex'), findsNothing);
    expect(find.text('gateway'), findsOneWidget);
    await tap(tester, 'gateway_okay');
    expect(find.text('offer'), findsOneWidget);
  });

  testWidgets('skipping the modes goes to today, marked skipped', (
    tester,
  ) async {
    await fresh();
    await show(tester, HomeSwitch(screens: _screens()));
    await tap(tester, 'language_start');
    await tap(tester, 'game_close');
    await tap(tester, 'gateway_okay');
    expect(appState.skippedFirstRun, isFalse);
    await tap(tester, 'offer_skip');
    expect(find.text('gateway'), findsNothing);
    expect(appState.firstRunDone, isTrue);
    expect(appState.skippedFirstRun, isTrue);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('i know how lexodle works with one mode open: no sheet', (
    tester,
  ) async {
    await fresh();
    await show(tester, HomeSwitch(screens: _screens()));
    await tap(tester, 'language_skip');
    expect(appState.firstRunDone, isTrue);
    expect(appState.skippedFirstRun, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('skippedFirstRun'), isTrue);
    expect(find.text('choose your dailies'), findsNothing);
    expect(FirstRunSignals.chooseDailiesPending, isFalse);
  });

  testWidgets('i know how lexodle works skips to today, dailies sheet once', (
    tester,
  ) async {
    await fresh();
    // a mode taught early opens at once: two modes are open
    appState.modesTaught.add(GameMode.quartet);
    addTearDown(appState.modesTaught.clear);
    await show(tester, HomeSwitch(screens: _screens()));
    await tap(tester, 'language_skip');
    expect(appState.firstRunDone, isTrue);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.text('game'), findsNothing);
    expect(find.text('choose your dailies'), findsWidgets);
    expect(FirstRunSignals.chooseDailiesPending, isFalse);
  });

  testWidgets('a veteran never sees the first run', (tester) async {
    await fresh();
    appState.stats.played = 3;
    await show(tester, HomeSwitch(screens: _screens()));
    expect(find.text('language'), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);

    await fresh();
    appState.lex.veteran = true;
    await show(tester, HomeSwitch(screens: _screens()));
    expect(find.text('language'), findsNothing);
  });

  test('the stage is read from storage, and finishing saves it', () async {
    SharedPreferences.setMockInitialValues({'firstRunStage': 1});
    await appState.load();
    expect(appState.firstRunStage, 1);
    expect(appState.firstRunDone, isFalse);
    appState.setFirstRunStage(2);
    expect(appState.firstRunDone, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('firstRunStage'), 2);
  });

  testWidgets('the stage is kept: a half-done first run resumes', (
    tester,
  ) async {
    await fresh();
    await show(tester, HomeSwitch(screens: _screens()));
    await tap(tester, 'language_start');
    await tap(tester, 'game_done');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('firstRunStage'), 1);
    // a new start: the game is not played again
    await appState.load();
    await show(tester, const SizedBox());
    await show(tester, HomeSwitch(screens: _screens()));
    expect(find.text('gateway'), findsOneWidget);
    expect(find.text('game'), findsNothing);
  });

  testWidgets('the language page lists languages and sets the theme', (
    tester,
  ) async {
    await fresh();
    final langs = [
      for (final (c, n) in [
        ('en', 'English'),
        ('es', 'Español'),
        ('fr', 'Français'),
        ('de', 'Deutsch'),
      ])
        Language(c, n, n, const [5]),
    ];
    var started = false;
    await show(
      tester,
      LanguageThemePage(
        onStart: () => started = true,
        onSkip: () {},
        languages: Future.value(langs),
      ),
    );
    await tester.pumpAndSettle();
    // the words change with it, not the app
    expect(find.text('word language'), findsOneWidget);
    expect(find.text('english'), findsOneWidget);
    expect(find.text('deutsch'), findsNothing);
    await tap(tester, '3 more languages');
    expect(find.text('fewer languages'), findsOneWidget);
    await tap(tester, 'deutsch');
    expect(appState.lang, 'de');
    // the pick closes the list; the chosen language is on top
    expect(find.text('english'), findsNothing);
    expect(find.text('3 more languages'), findsOneWidget);
    expect(find.text('deutsch'), findsOneWidget);
    await tap(tester, '3 more languages');
    expect(
      tester.getTopLeft(find.text('deutsch')).dy,
      lessThan(tester.getTopLeft(find.text('fewer languages')).dy),
    );
    await tap(tester, 'fewer languages');
    await tester.tap(find.byKey(const ValueKey('theme-dark')));
    await tester.pump();
    expect(appState.themeMode, ThemeMode.dark);
    await tap(tester, 'start playing');
    expect(started, isTrue);
    appState.setup(lang: 'en', themeMode: ThemeMode.light);
  });

  testWidgets('start playing stays in sight with every language open', (
    tester,
  ) async {
    await fresh();
    final langs = [
      Language('en', 'English', 'English', const [5]),
      for (var i = 0; i < 16; i++)
        Language('l$i', 'Lang $i', 'Lang $i', const [5]),
    ];
    await show(
      tester,
      LanguageThemePage(
        onStart: () {},
        onSkip: () {},
        languages: Future.value(langs),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('16 more languages'), findsOneWidget);
    expect(find.text('lang 0'), findsNothing);
    await tap(tester, '16 more languages');
    expect(find.text('lang 0'), findsOneWidget);
    for (final k in ['start-playing', 'i-know']) {
      final r = tester.getRect(find.byKey(ValueKey(k)));
      expect(r.bottom, lessThanOrEqualTo(900), reason: k);
    }
    // the list scrolls under the pinned buttons
    expect(find.byType(ListView), findsOneWidget);
  });
}
