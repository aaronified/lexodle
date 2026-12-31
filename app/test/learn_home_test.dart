import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/ladder.dart';
import 'package:lexodle/learn_home.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart' show captionSize;
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'choice_helpers.dart';
import 'support/text_of.dart';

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

  String today() => DateTime.now().toIso8601String().substring(0, 10);

  LearnEvent event(
    LearnKind kind, {
    String language = 'fr',
    int length = 5,
    int questions = 10,
    int right = 7,
    double skill = 80,
    String? date,
    GameMode mode = GameMode.lockdown,
  }) => LearnEvent(
    kind: kind,
    language: language,
    length: length,
    date: date ?? today(),
    questions: questions,
    right: right,
    avgSkill: skill,
    mode: mode,
  );

  Future<List<String>> open(WidgetTester tester, {List<Object?>? args}) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    appState.setup(lang: 'fr', length: 4);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
      ),
    ))!;
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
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

  String text(WidgetTester tester, String key) =>
      textOf(tester.widget<Text>(find.byKey(ValueKey(key))))!;

  testWidgets('at one game learn shows only the classic how to play', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 1;
    await open(tester);
    expect(
      find.byKey(const ValueKey('learn-card-how-to-play-classic')),
      findsOneWidget,
    );
    expect(find.text('how to play classic'), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-modes')), findsNothing);
    expect(find.text('4 letters'), findsNothing);
    expect(find.text('opens at game 24 · 23 games to go'), findsOneWidget);
    for (final k in ['free', 'choose', 'closing', 'sequence']) {
      expect(find.byKey(ValueKey('learn-card-$k')), findsNothing);
    }
    for (final k in ['guide', 'opening', 'styles']) {
      expect(find.byKey(ValueKey('learn-card-$k')), findsNothing);
    }
  });

  testWidgets('a second open mode adds its row; no slider, no caption', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 4;
    await open(tester);
    expect(find.byKey(const ValueKey('learn-modes')), findsNothing);
    expect(find.byKey(const ValueKey('learn-card-free')), findsNothing);
    expect(find.text('how to play classic'), findsOneWidget);
    expect(find.text('how to play quartet'), findsOneWidget);
    expect(find.text('4 letters'), findsNothing);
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

  testWidgets('at 24 games the full page shows', (tester) async {
    appState.lex.veteran = false;
    appState.stats.played = 24;
    appState.setup(mode: GameMode.lockdown);
    await open(tester);
    expect(find.byKey(const ValueKey('learn-card-guide')), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-card-free')), findsOneWidget);
  });

  testWidgets('a new player sees three activities, none tried', (tester) async {
    appState.setup(mode: GameMode.lockdown);
    await open(tester);
    for (final k in ['free', 'choose', 'closing', 'sequence']) {
      expect(find.byKey(ValueKey('learn-card-$k')), findsOneWidget);
      expect(text(tester, 'learn-progress-$k'), 'new');
      expect(find.byKey(ValueKey('learn-trend-$k')), findsNothing);
    }
    expect(find.byKey(const ValueKey('learn-streak')), findsNothing);
  });

  testWidgets('each card says how its last round went, with a trend', (
    tester,
  ) async {
    appState.learnLog = LearnLog([
      event(LearnKind.choose, right: 4, skill: 50),
      event(LearnKind.choose, right: 9, skill: 90),
      // another language and another length are not counted (learn is at 5
      // letters whatever free play is set to: here 4)
      event(LearnKind.choose, language: 'de', right: 1, skill: 10),
      event(LearnKind.choose, length: 4, right: 2, skill: 20),
      event(LearnKind.free, questions: 3, right: 2, skill: 95),
    ]);
    appState.setup(mode: GameMode.lockdown);
    await open(tester);
    expect(
      text(tester, 'learn-progress-choose'),
      'last round: 9 of 10 right · skill 90',
    );
    expect(text(tester, 'learn-trend-choose'), sparkline([50, 90]));
    expect(
      text(tester, 'learn-progress-free'),
      'last word: 2 of 3 guesses the best · skill 95',
    );
    expect(text(tester, 'learn-progress-closing'), 'new');
  });

  testWidgets('the streak is shown once there is one', (tester) async {
    appState.learnLog = LearnLog([event(LearnKind.free)]);
    await open(tester);
    expect(text(tester, 'learn-streak'), '1 day in a row');
  });

  testWidgets('a card opens its activity', (tester) async {
    appState.setup(mode: GameMode.lockdown);
    final opened = await open(tester);
    await tester.tap(find.byKey(const ValueKey('learn-card-free')));
    await tester.pumpAndSettle();
    expect(opened.last, Routes.learnFree);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('learn-card-choose')));
    await tester.pumpAndSettle();
    expect(opened.last, Routes.learnChoose);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('learn-card-closing')));
    await tester.pumpAndSettle();
    expect(opened.last, Routes.learnClosing);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('learn-card-sequence')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('learn-card-sequence')));
    await tester.pumpAndSettle();
    expect(opened.last, Routes.learnSequence);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('learn-card-opening')));
    await tester.pumpAndSettle();
    expect(opened.last, Routes.learnOpening);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('learn-card-styles')));
    await tester.pumpAndSettle();
    expect(opened.last, Routes.learnStyles);
  });

  testWidgets('the solver is the last row of train, and opens the solver; '
      'dimmed with no tap in blind, equations and geography (#379)', (
    tester,
  ) async {
    // geography is learnt in english only, and has no solver either
    expect(solverIn(GameMode.themed), isFalse);
    for (final m in GameMode.loopFor('fr')) {
      appState.setup(mode: m);
      appState.setLearnMode(m);
      final opened = await open(tester);
      expect(appState.learnMode, m);
      final row = find.byKey(const ValueKey('learn-card-solver'));
      expect(row, findsOneWidget, reason: '$m');
      final off =
          m.added ||
          {GameMode.blind, GameMode.equations, GameMode.themed}.contains(m);
      expect(solverIn(m), !off, reason: '$m');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tap(row);
      await tester.pumpAndSettle();
      if (off) {
        expect(opened, isNot(contains(Routes.solver)), reason: '$m');
        expect(find.text('not for ${m.label}'), findsOneWidget, reason: '$m');
      } else {
        expect(opened.last, Routes.solver, reason: '$m');
        await tester.pageBack();
        await tester.pumpAndSettle();
      }
    }
  });

  testWidgets('the solver opens on the mode learn shows, not free play\'s', (
    tester,
  ) async {
    appState.setup(mode: GameMode.classic);
    appState.setLearnMode(GameMode.quartet);
    final args = <Object?>[];
    final opened = await open(tester, args: args);
    final row = find.byKey(const ValueKey('learn-card-solver'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(opened.last, Routes.solver);
    expect(args.last, GameMode.quartet);
    // browsing learn left the free play mode as it was
    expect(appState.mode, GameMode.classic);
  });

  testWidgets('before learn, the solver row names no mode', (tester) async {
    appState.lex.veteran = false;
    appState.stats.played = 6;
    appState.setLearnMode(GameMode.quartet);
    final args = <Object?>[];
    final opened = await open(tester, args: args);
    final row = find.byKey(const ValueKey('learn-card-solver'));
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(opened.last, Routes.solver);
    expect(args.last, isNull);
  });

  testWidgets('the solver waits for its step, and is there before learn', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 0;
    await open(tester);
    expect(find.byKey(const ValueKey('learn-card-solver')), findsNothing);
    appState.stats.played = 6;
    await open(tester);
    expect(find.byKey(const ValueKey('learn-card-solver')), findsOneWidget);
    expect(find.byKey(const ValueKey('learn-card-free')), findsNothing);
  });

  testWidgets('the how to play row opens the lesson of the mode', (
    tester,
  ) async {
    await open(tester);
    appState.setup(mode: GameMode.quartet);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('learn-card-how-to-play')));
    await tester.pump();
    await tester.pump();
    expect(find.byType(ModeLessonPage), findsOneWidget);
    appState.setup(mode: GameMode.classic);
  });

  testWidgets('it follows the log: a round recorded updates the card', (
    tester,
  ) async {
    appState.setup(mode: GameMode.lockdown);
    await open(tester);
    expect(find.byKey(const ValueKey('learn-trend-closing')), findsNothing);
    appState.recordLearn(event(LearnKind.closing, questions: 10, right: 10));
    await tester.pump();
    expect(
      text(tester, 'learn-progress-closing'),
      'last round: 10 of 10 right · skill 80',
    );
    expect(find.byKey(const ValueKey('learn-streak')), findsOneWidget);
  });

  testWidgets('mode pills: the open modes, a tap changes the mode', (
    tester,
  ) async {
    await open(tester);
    appState.setup(mode: GameMode.classic);
    await tester.pump();
    expect(find.byKey(const ValueKey('learn-modes')), findsOneWidget);
    expect(choiceShows('mode-slider', 'all modes'), isFalse);
    final open_ = openModes(
      appState.stats.played,
      veteran: appState.lex.veteran,
    ).where((m) => GameMode.loopFor(appState.lang).contains(m));
    // the slider offers exactly the open modes (its dots), and each one shows
    expect(choiceCount('mode-slider'), open_.length);
    for (final m in open_) {
      await pickChoice(tester, 'mode-slider', m.label);
    }
    final other = open_.firstWhere(
      (m) => m != GameMode.classic,
      orElse: () => GameMode.classic,
    );
    if (other != GameMode.classic) {
      await pickChoice(tester, 'mode-slider', other.label);
      await tester.pump();
      // browsing a mode in learn leaves the free play mode as it was
      expect(appState.learnMode, other);
      expect(appState.mode, GameMode.classic);
      appState.setup(mode: GameMode.classic);
      expect(appState.learnMode, GameMode.classic);
    }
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

  testWidgets('classic, blind and mastermind show four things', (tester) async {
    for (final m in [GameMode.classic, GameMode.blind, GameMode.mastermind]) {
      appState.setup(mode: m);
      await open(tester);
      for (final k in ['opening', 'master', 'guess', 'how-to-play']) {
        expect(
          find.byKey(ValueKey('learn-card-$k')),
          findsOneWidget,
          reason: '$m',
        );
      }
      for (final k in [
        'guide',
        'free',
        'choose',
        'closing',
        'sequence',
        'styles',
      ]) {
        expect(
          find.byKey(ValueKey('learn-card-$k')),
          findsNothing,
          reason: '$m',
        );
      }
    }
  });

  group('the length learnt at (#261)', () {
    tearDown(
      () => appState.setup(lang: 'en', length: 5, mode: GameMode.classic),
    );

    test(
      'learn is at 5 letters, the equations at 8, whatever free play is',
      () {
        appState.setup(lang: 'en', length: 7, eqLength: 6);
        for (final m in GameMode.standard) {
          appState.setLearnMode(m);
          expect(
            appState.learnLength,
            m == GameMode.equations ? 8 : 5,
            reason: '$m',
          );
        }
        // free play keeps its own lengths
        expect(appState.length, 7);
        expect(appState.eqLength, 6);
      },
    );

    test('the line names the length for every mode', () {
      for (final m in GameMode.standard) {
        expect(
          LearnCaptionSlot.textOf(m),
          endsWith(m == GameMode.equations ? ' · 8 tiles' : ' · 5 letters'),
          reason: '$m',
        );
      }
    });

    testWidgets('every mode has the line under the slider, which stays put', (
      tester,
    ) async {
      appState.stats.played = 24;
      appState.lex.veteran = true;
      appState.setup(lang: 'en', length: 4, mode: GameMode.classic);
      final bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await tester.binding.setSurfaceSize(const Size(360, 1700));
      await tester.pumpWidget(MaterialApp(home: LearnHomePage(bank: bank)));
      await tester.pump();
      final modes = [
        for (final m in openModes(
          appState.stats.played,
          veteran: appState.lex.veteran,
        ))
          if (GameMode.loopFor('en').contains(m)) m,
      ];
      expect(modes, contains(GameMode.equations));
      final slider = find.byKey(const ValueKey('learn-modes'));
      final slot = find.byKey(const ValueKey('learn-caption'));
      final how = find.byKey(const ValueKey('learn-card-how-to-play'));
      Rect? sliderAt, slotAt;
      double? howY;
      for (final m in modes) {
        appState.setLearnMode(m);
        await tester.pump();
        // the line shown is this mode's, with its length
        expect(
          find.text(LearnCaptionSlot.textOf(m)).hitTestable(),
          findsOneWidget,
          reason: '$m',
        );
        final s = tester.getRect(slider), c = tester.getRect(slot);
        final h = tester.getTopLeft(how).dy;
        // the line is under the slider
        expect(c.top, greaterThan(s.bottom - 0.5), reason: '$m');
        sliderAt ??= s;
        slotAt ??= c;
        howY ??= h;
        expect(s, sliderAt, reason: 'the slider moved at $m');
        expect(c, slotAt, reason: 'the line changed height at $m');
        expect(h, howY, reason: 'the rows moved at $m');
      }
      expect(find.text('4 letters'), findsNothing);
    });

    testWidgets('the line keeps the room of its tallest mode at any width', (
      tester,
    ) async {
      final modes = GameMode.standard.toList();
      var differs = false;
      for (var w = 240.0; w <= 480; w += 8) {
        double? first;
        for (final m in modes) {
          await tester.pumpWidget(
            MaterialApp(
              home: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: w,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      LearnCaptionSlot(
                        key: const ValueKey('slot'),
                        modes: modes,
                        selected: m,
                      ),
                      // the line alone, for how tall each one is
                      Text(
                        LearnCaptionSlot.textOf(m),
                        key: const ValueKey('alone'),
                        style: const TextStyle(
                          fontSize: captionSize,
                          letterSpacing: 2,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
          final h = tester.getSize(find.byKey(const ValueKey('slot'))).height;
          final alone = tester
              .getSize(find.byKey(const ValueKey('alone')))
              .height;
          first ??= h;
          if (alone < h - 0.5) differs = true;
          expect(h, first, reason: '$m at $w');
        }
      }
      // some width wraps the lines differently, so the room is really held
      expect(differs, isTrue);
    });
  });
}
