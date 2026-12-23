// The review area in each interface language (#282): the reviews of a game,
// the solvers, and learn's master, drill and opening pages, on a narrow phone
// with large text.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/behaviour_popup.dart';
import 'package:lexodle/blind_logic.dart';
import 'package:lexodle/drill_page.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart' show GameMode, MultiGame;
import 'package:lexodle/main.dart';
import 'package:lexodle/master_game.dart';
import 'package:lexodle/master_page.dart';
import 'package:lexodle/multi_analysis.dart';
import 'package:lexodle/multi_review.dart';
import 'package:lexodle/opening_page.dart';
import 'package:lexodle/playstyle.dart';
import 'package:lexodle/review.dart';
import 'package:lexodle/solver_hub.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() => checkReviews(0);

/// The layout checks take long, so the languages are shared between four files
/// (this one and l10n_review_2 to 4), which run apart.
void checkReviews(int part) {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank en, fr;
  late GameRecord single;

  setUpAll(() async {
    await loadAppFonts();
    final languages = await WordBank.languages();
    en = await WordBank.load(languages.firstWhere((l) => l.code == 'en'));
    fr = await WordBank.load(languages.firstWhere((l) => l.code == 'fr'));
    single = _record(fr);
  });

  setUp(() async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    appState.uiLang = null;
    appState.learnLog = LearnLog();
    await appState.load();
    appState.lex.veteran = true;
  });

  tearDown(() {
    enabledUiLangs = uiLangNames.keys.toList();
    appState.uiLang = null;
    appState.textSize = 1;
    applyUiLang(null);
  });

  Future<void> start(WidgetTester tester, String code) async {
    tester.view.physicalSize = const Size(360, 8000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    appState
      ..textSize = 3
      ..setUiLang(code);
    expect(appState.textScale, greaterThanOrEqualTo(1.35));
    await tester.pumpWidget(const LexodleApp(initialRoute: '/'));
    await tester.pumpAndSettle();
  }

  // the pages work in slices of the fake clock and read files with real IO
  Future<void> settle(WidgetTester tester, [Finder? until]) async {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    for (var i = 0; i < 600; i++) {
      if (until != null && i % 20 == 19) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 200)),
        );
      }
      await tester.pump(const Duration(milliseconds: 100));
      if (until == null ? i > 30 : until.evaluate().isNotEmpty) break;
    }
    if (until != null) expect(until, findsWidgets, reason: '$until');
  }

  Future<void> push(WidgetTester tester, Widget page, [Finder? until]) async {
    appNavigatorKey.currentState!.push(
      MaterialPageRoute<void>(builder: (_) => page),
    );
    await settle(tester, until);
    expect(tester.takeException(), isNull);
  }

  Future<void> back(WidgetTester tester) async {
    appNavigatorKey.currentState!.pop();
    await settle(tester);
  }

  Finder key(String k) => find.byKey(ValueKey(k));

  Future<void> tap(WidgetTester tester, Finder f) async {
    await tester.tap(f.first);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  final codes = uiLangNames.keys.toList();
  for (var c = part; c < codes.length; c += 4) {
    final code = codes[c];
    testWidgets('the review and its dialogs fit in $code', (tester) async {
      await start(tester, code);
      for (var step = 0; step < 3; step++) {
        await push(
          tester,
          ReviewPage(record: single, initialStep: step),
          key('pill-skill'),
        );
        // the bits block: its legend wraps at 360 wide with large text
        expect(key('bits-legend'), findsOneWidget, reason: '$code $step');
        if (step == 0) {
          for (final which in ['skill', 'luck', 'risk', 'bits']) {
            await tap(tester, key('pill-$which'));
            await back(tester);
          }
        }
        await back(tester);
      }
      for (final b in [null, ...Behaviour.values]) {
        showBehaviourPopup(
          appNavigatorKey.currentContext!,
          GuessRow(
            game: 1,
            n: 1,
            word: 'table',
            before: b == null ? 1 : 900,
            greens: 0,
            fresh: 5,
            risk: b == Behaviour.gambler ? 90 : 10,
            rank: 5,
          ),
        );
        await settle(tester);
        expect(tester.takeException(), isNull, reason: '$code $b');
        await back(tester);
      }
    });

    testWidgets('the quartet and relay reviews fit in $code', (tester) async {
      await start(tester, code);
      for (final mode in [GameMode.quartet, GameMode.relay]) {
        final record = (await tester.runAsync(() => _multi(en, mode)))!;
        await push(tester, MultiReviewPage(record: record));
        await tap(tester, find.text(tr.reviewExplainTable));
        await tap(tester, key('guess-row-${record.steps.length - 1}'));
        await back(tester);
      }
    });

    testWidgets('the solvers fit in $code', (tester) async {
      await start(tester, code);
      appState.setup(lang: 'en', mode: GameMode.classic);
      for (final mode in [
        GameMode.classic,
        GameMode.quartet,
        GameMode.blind,
        GameMode.equations,
      ]) {
        await push(tester, SolverHubPage(mode: mode), find.text(tr.reviewUndo));
        await tap(tester, find.text(tr.reviewAddGuess));
        await tap(tester, key('solver-options'));
        await back(tester);
        await back(tester);
      }
    });

    testWidgets('master fits in $code', (tester) async {
      await start(tester, code);
      for (final kind in MasterKind.values) {
        final game = MasterGame(
          bank: en,
          kind: kind,
          length: 5,
          answer: kind == MasterKind.mastermind ? null : 'prism',
          analyse: true,
        );
        await push(tester, MasterPage(bank: en, kind: kind, game: game));
        for (final ch in 'crane'.split('')) {
          game.type(ch);
        }
        await tester.runAsync(() => game.submit());
        await settle(tester);
        expect(tester.takeException(), isNull);
        for (final k in [
          'master-likeliest',
          'master-skill',
          'master-luck',
          'master-logic',
          'master-pool',
        ]) {
          await tap(tester, key(k));
          await back(tester);
        }
        if (kind == MasterKind.blind) {
          game.tapTile(0, 0);
          await settle(tester);
          if (key('info-0-0').evaluate().isNotEmpty) {
            await tap(tester, key('info-0-0'));
            await back(tester);
          }
        }
        await back(tester);
      }
    });

    testWidgets('the drills fit in $code', (tester) async {
      await start(tester, code);
      for (final (kind, mode) in [
        (LearnKind.choose, GameMode.classic),
        (LearnKind.closing, GameMode.classic),
        (LearnKind.choose, GameMode.mastermind),
      ]) {
        appState.setup(lang: 'fr', length: 4, mode: mode);
        await push(
          tester,
          DrillPage(bank: fr, kind: kind, seed: 7),
          key('drill-option-0'),
        );
        await tap(tester, key('drill-option-0'));
        if (key('drill-calc').evaluate().isNotEmpty) {
          await tap(tester, key('drill-calc'));
        }
        await back(tester);
      }
    });

    testWidgets('the opening fits in $code', (tester) async {
      await start(tester, code);
      appState.setup(lang: 'fr', length: 4, mode: GameMode.classic);
      await push(
        tester,
        OpeningPage(bank: fr, random: Random(3)),
        key('opening-first'),
      );
      await tap(tester, key('opening-dot-0'));
      await back(tester);
      await tap(tester, key('opening-replies-dot-0'));
      await back(tester);
      await tap(tester, key('opening-reply-0-0'));
      await tap(tester, key('opening-set-0'));
    });
  }

  if (part != 0) return;

  test('a blind reason is worded in the language of the moment', () {
    final rows = [const BlindRow('crane', 0, 0)];
    final facts = BlindLogic.obvious(rows);
    applyUiLang('en');
    expect(facts.why(0, 0), 'grey: guess 1 has no right letter, so c is out.');
    applyUiLang('de');
    expect(facts.why(0, 0), startsWith('grau: '));
  });
}

/// A game of three guesses of four letters, the last on the last try.
GameRecord _record(WordBank bank) {
  final pool = bank.guessable(4);
  final answer = chooseWord(bank.answers(4), bank.answerWeights(4), Random(7));
  var eligible = pool;
  final guesses = [pool[10], pool[20]];
  final marks = <List<Mark>>[], metrics = <GuessMetrics>[];
  final befores = <List<String>>[];
  void play(String g, {bool last = false}) {
    final m = evaluate(answer, g);
    final after = filterEligible(eligible, g, m);
    metrics.add(
      scoreGuess(
        eligible,
        g,
        after.length,
        finalTry: last,
        solved: g == answer,
        provisional: true,
      ),
    );
    befores.add(eligible);
    marks.add(m);
    eligible = after;
  }

  guesses.forEach(play);
  final third = eligible.firstWhere((w) => w != answer);
  guesses.add(third);
  play(third, last: true);
  return GameRecord(
    bank: bank,
    length: 4,
    poolSize: 500,
    answer: answer,
    guesses: guesses,
    marks: marks,
    metrics: metrics,
    befores: befores,
    finalEligible: eligible,
    won: false,
    tries: 3,
    kind: null,
    ms: 61000,
  );
}

Future<MultiRecord> _multi(WordBank bank, GameMode mode) async {
  const answers = ['house', 'light', 'brand', 'dying'];
  final words = bank.guessable(5);
  final game = MultiGame(mode, answers, 9, words: words);
  for (final w in ['crane', 'house', 'light']) {
    game.guess(w);
  }
  return MultiRecord(
    bank: bank,
    mode: mode,
    length: 5,
    tries: 9,
    answers: answers,
    guesses: game.guesses,
    steps: game.steps,
    won: game.won,
    analysis: [
      for (final s in game.steps)
        Future.value(await analyseMulti(s.liveBefore, words.take(150))),
    ],
  );
}
