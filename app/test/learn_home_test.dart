import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/ladder.dart';
import 'package:lexodle/learn_home.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choice_helpers.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appState.learnLog = LearnLog();
    appState.achOf('').clear();
    appState.lex.veteran = true;
    appState.stats.played = 0;
    appState.setup(mode: GameMode.classic);
  });

  Future<List<String>> open(WidgetTester tester, {List<Object?>? args}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    appState.setup(lang: 'en', length: 4);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: LearnHomePage(bank: bank),
        onGenerateRoute: (s) {
          opened.add(s.name!);
          args?.add(s.arguments);
          return MaterialPageRoute<void>(
            builder: (_) => Scaffold(appBar: AppBar(), body: const Text('x')),
          );
        },
      ),
    );
    await tester.pump();
    return opened;
  }

  Finder card(String k) => find.byKey(ValueKey('learn-card-$k'));

  Future<void> tapAndBack(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.pageBack();
    await tester.pumpAndSettle();
  }

  testWidgets('at one game learn shows only the classic how to play', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 1;
    await open(tester);
    expect(card('how-to-play-classic'), findsOneWidget);
    expect(find.text('opens at game 24 · 23 games to go'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-bar')), findsNothing);
    expect(find.byKey(const ValueKey('learn-pills')), findsNothing);
    for (final k in ['maths', 'master', 'opening', 'guessBest', 'solver']) {
      expect(card(k), findsNothing, reason: k);
    }
  });

  testWidgets('a second open mode adds its row; no slider, no caption', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 4;
    await open(tester);
    expect(find.byKey(const ValueKey('learn-bar')), findsNothing);
    expect(find.text('how to play classic'), findsOneWidget);
    expect(find.text('how to play quartet'), findsOneWidget);
    expect(find.text('opens at game 24 · 20 games to go'), findsOneWidget);
    // the drills row is dim and does nothing
    expect(find.text('drills for every mode'), findsOneWidget);
    // a tap on quartet's row opens its lesson
    await tester.tap(
      find.byKey(const ValueKey('learn-card-how-to-play-quartet')),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byType(ModeLessonPage), findsOneWidget);
  });

  testWidgets('from 24 games: the bar, the maths, the pills, then the solver', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 24;
    await open(tester);
    double y(Finder f) => tester.getTopLeft(f).dy;
    final bar = find.byKey(const ValueKey('learn-bar'));
    final pills = find.byKey(const ValueKey('learn-pills'));
    expect(y(bar), lessThan(y(card('maths'))));
    expect(y(card('maths')), lessThan(y(pills)));
    expect(y(pills), lessThan(y(card('master'))));
    expect(y(card('master')), lessThan(y(card('solver'))));
  });

  testWidgets('each pill switches the material, classic first', (tester) async {
    await open(tester);
    const all = [
      'master',
      'opening',
      'guessBest',
      'counts',
      'comparing',
      'pencil',
      'spot',
    ];
    void shows(Set<String> keys) {
      for (final k in all) {
        expect(
          card(k),
          keys.contains(k) ? findsOneWidget : findsNothing,
          reason: k,
        );
      }
    }

    shows({'master', 'opening', 'guessBest'});
    await tester.tap(find.byKey(const ValueKey('learn-pill-blind')));
    await tester.pump();
    shows({'master', 'counts', 'comparing', 'pencil'});
    await tester.tap(find.byKey(const ValueKey('learn-pill-liar')));
    await tester.pump();
    shows({'master', 'spot'});
    expect(find.byKey(const ValueKey('learn-spot-new')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('learn-pill-classic')));
    await tester.pump();
    shows({'master', 'opening', 'guessBest'});
  });

  testWidgets('the rows open their lessons on the pill\'s mode', (
    tester,
  ) async {
    final args = <Object?>[];
    final opened = await open(tester, args: args);
    await tapAndBack(tester, 'learn-card-maths');
    expect(opened.last, Routes.learnMaths);
    for (final (k, route) in [
      ('master', Routes.learnMaster),
      ('opening', Routes.learnOpening),
      ('guessBest', Routes.learnGuess),
    ]) {
      await tapAndBack(tester, 'learn-card-$k');
      expect(opened.last, route);
      expect(appState.learnMode, GameMode.classic);
    }
    await tester.tap(find.byKey(const ValueKey('learn-pill-blind')));
    await tester.pump();
    for (final (i, k) in ['counts', 'comparing', 'pencil'].indexed) {
      await tapAndBack(tester, 'learn-card-$k');
      expect(opened.last, Routes.learnGuide);
      expect(args.last, i);
      expect(appState.learnMode, GameMode.blind);
    }
    await tester.tap(find.byKey(const ValueKey('learn-pill-liar')));
    await tester.pump();
    await tapAndBack(tester, 'learn-card-master');
    expect(opened.last, Routes.learnGuide);
    expect(args.last, isNull);
    expect(appState.learnMode, GameMode.liar);
    await tapAndBack(tester, 'learn-card-spot');
    expect(opened.last, Routes.learnSpot);
    // the free play mode was left alone
    expect(appState.mode, GameMode.classic);
  });

  testWidgets('the solver opens on classic', (tester) async {
    appState.setup(mode: GameMode.quartet);
    final args = <Object?>[];
    final opened = await open(tester, args: args);
    await tapAndBack(tester, 'learn-card-solver');
    expect(opened.last, Routes.solver);
    expect(args.last, GameMode.classic);
  });

  testWidgets('before learn, the solver row names no mode', (tester) async {
    appState.lex.veteran = false;
    appState.stats.played = 6;
    final args = <Object?>[];
    final opened = await open(tester, args: args);
    await tapAndBack(tester, 'learn-card-solver');
    expect(opened.last, Routes.solver);
    expect(args.last, isNull);
  });

  testWidgets('the bar turns through every open mode, and its button opens '
      'that lesson', (tester) async {
    await open(tester);
    final open_ = [
      for (final m in openModes(
        appState.stats.played,
        veteran: appState.lex.veteran,
      ))
        if (GameMode.loopFor('en').contains(m)) m,
    ];
    expect(choiceCount('learn-bar'), open_.length);
    await pickChoice(tester, 'learn-bar', GameMode.quartet.label);
    await tester.pump();
    expect(appState.learnBarMode, GameMode.quartet);
    expect(appState.mode, GameMode.classic);
    await tester.tap(find.byKey(const ValueKey('learn-play')));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ModeLessonPage), findsOneWidget);
    // choosing a free play mode moves the bar with it again
    appState.setup(mode: GameMode.liar);
    expect(appState.learnBarMode, GameMode.liar);
    appState.setup(mode: GameMode.classic);
  });

  test('browsing geography in learn keeps the free play mode (#265)', () {
    appState.setup(lang: 'en', mode: GameMode.classic);
    appState.setLearnMode(GameMode.themed);
    expect(appState.learnMode, GameMode.themed);
    expect(appState.mode, GameMode.classic);
    // a learn address names its mode: it browses, it does not choose
    onGenerateRoute(const RouteSettings(name: '/blind/learn'));
    expect(appState.learnMode, GameMode.blind);
    expect(appState.mode, GameMode.classic);
    // geography is English only: in another language learn falls back
    appState.setLearnMode(GameMode.themed);
    appState.setup(lang: 'fr');
    expect(appState.learnMode, GameMode.classic);
    appState.setup(lang: 'en', mode: GameMode.classic);
  });

  test('learn is at 5 letters, the equations at 8, whatever free play is', () {
    appState.setup(lang: 'en', length: 7, eqLength: 6);
    for (final m in GameMode.values) {
      appState.setLearnMode(m);
      expect(
        appState.learnLength,
        m == GameMode.equations ? 8 : 5,
        reason: '$m',
      );
    }
    expect(appState.length, 7);
    expect(appState.eqLength, 6);
    appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
  });
}
