import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blind_solver.dart';
import 'package:lexodle/equation_solver.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_filter.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_solver.dart';
import 'package:lexodle/solver.dart';
import 'package:lexodle/settings_button.dart';
import 'package:lexodle/solver_hub.dart';
import 'package:lexodle/stepper_choice.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', mode: GameMode.classic);
    appState.lex.veteran = true;
  });

  Future<void> show(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    await tester.pumpWidget(const MaterialApp(home: SolverHubPage()));
    // word files are read with real file IO, which fake-async cannot await
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pump(const Duration(seconds: 2));
  }

  Future<void> done(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 3));
  }

  Future<void> openSheet(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('solver-options')));
    await tester.pumpAndSettle();
  }

  ChoiceSlider<GameMode?> modeSwiper(WidgetTester tester) => tester
      .widget<ChoiceSlider<GameMode?>>(find.byType(ChoiceSlider<GameMode?>));

  List<GameMode?> modesOf(WidgetTester tester) => [
    for (final it in modeSwiper(tester).items) it.value,
  ];

  /// Chooses the solver of [m] in the settings sheet, then closes the sheet.
  Future<void> pick(WidgetTester tester, GameMode m) async {
    await openSheet(tester);
    final modes = modesOf(tester);
    var guard = 0;
    while (modeSwiper(tester).selected != m && guard++ < 12) {
      final from = modes.indexOf(modeSwiper(tester).selected);
      final next = modes.indexOf(m) > from;
      await tester.tap(
        find.byKey(ValueKey('mode-slider-${next ? 'next' : 'prev'}')),
      );
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byKey(const ValueKey('solver-options-close')));
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pump(const Duration(seconds: 2));
  }

  const caption =
      'a guess from a game in progress stops the solver until that game is '
      'finished.';

  testWidgets('a veteran sees one header and every mode in the sheet', (
    tester,
  ) async {
    await show(tester);
    expect(find.text('solver'), findsOneWidget);
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.byType(SettingsButton), findsOneWidget);
    expect(find.byKey(const ValueKey('solver-options')), findsOneWidget);
    expect(find.text(caption), findsNothing);
    // no row of pills on the page: the mode is chosen in the sheet
    expect(find.byType(ModeFilter), findsNothing);
    expect(find.byType(SolverPage), findsOneWidget);
    await openSheet(tester);
    expect(find.byType(ModeFilter), findsOneWidget);
    // (duo, liar and blitz have no solver)
    expect(modesOf(tester), [
      for (final m in GameMode.loopFor('en'))
        if (!m.added) m,
    ]);
    await done(tester);
  });

  testWidgets('a player with few games sees fewer modes', (tester) async {
    appState.lex.veteran = false;
    appState.stats.played = 1;
    await show(tester);
    await openSheet(tester);
    final modes = modesOf(tester);
    expect(modes, contains(GameMode.classic));
    expect(modes, isNot(contains(GameMode.equations)));
    expect(modes, isNot(contains(GameMode.themed)));
    await done(tester);
  });

  testWidgets('it opens on the mode in view', (tester) async {
    appState.setup(mode: GameMode.quartet);
    await show(tester);
    expect(find.byType(MultiSolverPage), findsOneWidget);
    expect(find.byType(SolverPage), findsNothing);
    await done(tester);
  });

  testWidgets('geography browsed in learn does not open the solver on it', (
    tester,
  ) async {
    // #331: the solver opens on the free play mode, not the one learn shows
    appState.setLearnMode(GameMode.themed);
    await show(tester);
    expect(find.byType(SolverPage), findsOneWidget);
    expect(find.byKey(const ValueKey('places-5')), findsNothing);
    await openSheet(tester);
    expect(modeSwiper(tester).selected, GameMode.classic);
    await done(tester);
  });

  testWidgets('given a mode (from learn), it opens on that mode', (
    tester,
  ) async {
    // the learn tab names the mode it shows; free play's stays classic
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    await tester.pumpWidget(
      const MaterialApp(home: SolverHubPage(mode: GameMode.quartet)),
    );
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pump(const Duration(seconds: 2));
    expect(find.byType(MultiSolverPage), findsOneWidget);
    await openSheet(tester);
    expect(modeSwiper(tester).selected, GameMode.quartet);
    expect(appState.mode, GameMode.classic);
    await done(tester);
  });

  testWidgets(
    'a mode chosen in the sheet shows its solver, and keeps the mode',
    (tester) async {
      await show(tester);
      await pick(tester, GameMode.relay);
      expect(find.byType(MultiSolverPage), findsOneWidget);
      await pick(tester, GameMode.blind);
      expect(find.byType(BlindSolverPage), findsOneWidget);
      await pick(tester, GameMode.equations);
      expect(find.byType(EquationSolverPage), findsOneWidget);
      await pick(tester, GameMode.themed);
      expect(find.byType(SolverPage), findsOneWidget);
      expect(find.byKey(const ValueKey('places-5')), findsWidgets);
      await pick(tester, GameMode.mastermind);
      expect(find.byType(SolverPage), findsOneWidget);
      await pick(tester, GameMode.lockdown);
      expect(find.textContaining('$lockdownTries tries left'), findsWidgets);
      expect(find.byKey(const ValueKey('solver-title')), findsOneWidget);
      expect(appState.mode, GameMode.classic);
      await done(tester);
    },
  );

  DotSlider<int> lengthSlider(WidgetTester tester) => tester
      .widget<DotSlider<int>>(find.byKey(const ValueKey('solver-length')));

  Future<void> settle(WidgetTester tester) async {
    await tester.pumpAndSettle();
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('the sheet has the mode, the language, the length and the note', (
    tester,
  ) async {
    await show(tester);
    await openSheet(tester);
    // a sheet like every other: the 22 px title and the material close cross
    expect(find.byType(SheetFrame), findsOneWidget);
    expect(find.text('solver settings'), findsOneWidget);
    final close = find.byKey(const ValueKey('solver-options-close'));
    expect(
      find.descendant(of: close, matching: find.byIcon(Icons.close)),
      findsOneWidget,
    );
    // the mode slider, the language as a compact stepper, and the length, a
    // number, as the dot slider, shortest to longest
    expect(find.byType(ModeFilter), findsOneWidget);
    final lang = tester.widget<StepperChoice<String>>(
      find.byKey(const ValueKey('solver-language')),
    );
    expect(lang.compact, isTrue);
    expect(lang.caption, 'language');
    expect(lang.selected, 'en');
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('solver-language')),
        matching: find.text('english'),
      ),
      findsOneWidget,
    );
    expect(lengthSlider(tester).title, 'length');
    expect(lengthSlider(tester).selected, 5);
    expect([for (final i in lengthSlider(tester).items) i.$1], [4, 5, 6, 7, 8]);
    expect(find.byKey(const ValueKey('slider-length')), findsOneWidget);
    expect(find.byKey(const ValueKey('dropdown-language')), findsNothing);
    expect(find.text(caption), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(find.text('solver settings'), findsNothing);
    await done(tester);
  });

  testWidgets('a length chosen in the sheet is for the solver only', (
    tester,
  ) async {
    appState.setup(length: 5);
    await show(tester);
    await openSheet(tester);
    // 4 to 8, low to high: the first dot is 4
    await tester.tap(find.byKey(const ValueKey('slider-length-dot-0')));
    await tester.pumpAndSettle();
    expect(lengthSlider(tester).selected, 4);
    await tester.tap(find.byKey(const ValueKey('solver-options-close')));
    await settle(tester);
    final page = tester.widget<SolverPage>(find.byType(SolverPage));
    expect(page.length, 4);
    expect(appState.length, 5);
    await done(tester);
  });

  testWidgets('a tap on a dot of the length picks that length', (tester) async {
    await show(tester);
    await openSheet(tester);
    // the stops run 4, 5, 6, 7, 8: the fourth dot is 7
    await tester.tap(find.byKey(const ValueKey('slider-length-dot-3')));
    await tester.pumpAndSettle();
    expect(lengthSlider(tester).selected, 7);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('solver-length')),
        matching: find.text('7'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('solver-options-close')));
    await settle(tester);
    expect(tester.widget<SolverPage>(find.byType(SolverPage)).length, 7);
    await done(tester);
  });

  testWidgets('a tap on the mode opens its choices', (tester) async {
    await show(tester);
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey('mode-slider-name')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pick-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pick-GameMode.relay')));
    await tester.pumpAndSettle();
    expect(modeSwiper(tester).selected, GameMode.relay);
    await tester.tap(find.byKey(const ValueKey('solver-options-close')));
    await settle(tester);
    expect(find.byType(MultiSolverPage), findsOneWidget);
    await done(tester);
  });

  testWidgets('a tap on the language opens the language popup', (tester) async {
    await show(tester);
    await openSheet(tester);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('solver-language')),
        matching: find.byKey(const ValueKey('step-viewport')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('language-sheet')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('language-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('language-sheet')), findsNothing);
    expect(find.text('solver settings'), findsOneWidget);
    await done(tester);
  });

  testWidgets('geography greys the language', (tester) async {
    await show(tester);
    await pick(tester, GameMode.themed);
    await openSheet(tester);
    final stepper = tester.widget<StepperChoice<String>>(
      find.byKey(const ValueKey('solver-language')),
    );
    expect(stepper.off, isTrue);
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('solver-language')),
        matching: find.byKey(const ValueKey('step-viewport')),
      ),
      warnIfMissed: false,
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('language-sheet')), findsNothing);
    expect(find.text('solver settings'), findsOneWidget);
    await done(tester);
  });
}
