// Learn and the shared widgets in each interface language (#282) on a narrow
// phone with large text.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/clue_page.dart';
import 'package:lexodle/drill_page.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/learn.dart';
import 'package:lexodle/learn_guide.dart';
import 'package:lexodle/learn_home.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/master_game.dart';
import 'package:lexodle/master_page.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/opening_page.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sequence.dart';
import 'package:lexodle/sequence_page.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/share_sheet.dart';
import 'package:lexodle/styles_page.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/words_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WordBank bank;

  setUpAll(() async {
    await loadAppFonts();
    bank = await WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'fr'),
    );
  });

  tearDown(() {
    enabledUiLangs = const ['en', 'es', 'fr', 'de'];
    appState.uiLang = null;
    applyUiLang(null);
  });

  Future<void> ready(String code, {GameMode mode = GameMode.classic}) async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    await appState.load();
    appState.lex.veteran = true;
    appState.learnLog = LearnLog();
    appState.setup(lang: 'fr', length: 5, mode: mode);
    appState.setLearnMode(mode);
    appState.setUiLang(code);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.takeException(), isNull);
  }

  // positions are worked out in slices that give the event loop back
  Future<void> waitFor(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    for (var i = 0; i < 600 && f.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.takeException(), isNull);
    expect(f, findsWidgets);
  }

  Future<void> open(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(360, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: buildTheme(Brightness.dark),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(1.35)),
          child: child!,
        ),
        home: page,
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await settle(tester);
  }

  // lays out what is below the fold too
  Future<void> scroll(WidgetTester tester, {int times = 8}) async {
    for (var i = 0; i < times; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -400));
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
    }
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    for (var i = 0; i < 40 && f.evaluate().isEmpty; i++) {
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.ensureVisible(f);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(f);
    await settle(tester);
  }

  Future<void> type(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
  }

  for (final code in uiLangNames.keys) {
    testWidgets('the learn tab fits in $code', (tester) async {
      for (final mode in [GameMode.classic, GameMode.quartet]) {
        await ready(code, mode: mode);
        await open(tester, LearnHomePage(bank: bank));
        await scroll(tester, times: 3);
      }
    });

    testWidgets('the guides fit in $code', (tester) async {
      await ready(code);
      for (final mode in GameMode.values) {
        await open(tester, ModeGuidePage(mode: mode));
        await scroll(tester, times: 3);
      }
    });

    testWidgets('practice fits in $code', (tester) async {
      await ready(code);
      await open(tester, LearnPage(bank: bank, seed: 3));
      await type(tester, 'ab');
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
      await type(tester, bank.guessable(5).first);
      await waitFor(tester, 'learn-feedback-tap-0');
      await tap(tester, 'learn-hint');
      await scroll(tester, times: 3);
    });

    testWidgets('choose the best and closing fit in $code', (tester) async {
      for (final kind in [LearnKind.choose, LearnKind.closing]) {
        await ready(code);
        await open(tester, DrillPage(bank: bank, kind: kind, seed: 7));
        await waitFor(tester, 'drill-option-0');
        await tap(tester, 'drill-option-0');
        if (kind == LearnKind.choose) await tap(tester, 'drill-calc');
        await scroll(tester);
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      }
    });

    testWidgets('read the clue fits in $code', (tester) async {
      await ready(code);
      await open(tester, CluePage(bank: bank, seed: 5));
      await tap(tester, 'clue-option-0');
      await scroll(tester, times: 3);
    });

    testWidgets('three words fit in $code', (tester) async {
      await ready(code);
      final all = bank.guessable(5);
      final set = all.take(3).toList();
      await open(
        tester,
        SequencePage(
          bank: bank,
          findBenchmark: (b) async => scoreSequence(all, set, null),
        ),
      );
      for (final w in set) {
        await type(tester, w);
      }
      // the result is under the fold, and built once it is scrolled to
      await scroll(tester, times: 3);
      await waitFor(tester, 'sequence-result');
      await scroll(tester, times: 3);
      await tap(tester, 'sequence-show');
      await scroll(tester, times: 3);
    });

    testWidgets('the opening fits in $code', (tester) async {
      await ready(code, mode: GameMode.quartet);
      await open(tester, OpeningPage(bank: bank, random: Random(3)));
      await waitFor(tester, 'opening-first');
      await tap(tester, 'opening-dot-0');
      await scroll(tester, times: 2);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      await tap(tester, 'opening-reply-0-0');
      await scroll(tester);
    });

    testWidgets('the styles fit in $code', (tester) async {
      await ready(code, mode: GameMode.quartet);
      await open(tester, StylesPage(bank: bank));
      for (var i = 0; i < 100; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      await scroll(tester, times: 16);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 30));
    });

    testWidgets('how to master fits in $code', (tester) async {
      for (final kind in MasterKind.values) {
        await ready(code);
        final game = MasterGame(
          bank: bank,
          kind: kind,
          length: 5,
          draw: appState.learnDraw,
          seed: 3,
          analyse: false,
        );
        addTearDown(game.dispose);
        await open(tester, MasterPage(bank: bank, kind: kind, game: game));
        await type(tester, bank.guessable(5).first);
        for (final key in [
          'master-likeliest',
          'master-skill',
          'master-logic',
        ]) {
          await tap(tester, key);
          await tester.tapAt(const Offset(5, 5));
          await settle(tester);
        }
        await scroll(tester, times: 3);
      }
    });

    testWidgets('the words tab and sharing fit in $code', (tester) async {
      await ready(code);
      appState.saveWord('fr', bank.guessable(5).first, null);
      await open(tester, const WordsPage());
      await scroll(tester, times: 2);
      await open(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('share-open'),
              onPressed: () => showShareSheet(
                context,
                result: const ShareResult(
                  mode: GameMode.classic,
                  date: '2026-12-17',
                  result: '4/6',
                  skill: 64,
                  luck: 39,
                  risk: 62,
                  hints: 1,
                  tries: [ShareTry(89, luck: 58, risk: 32, hinted: true)],
                ),
                link: 'https://x/#/puzzle?l=fr',
                guesses: const ['salut'],
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tap(tester, 'share-open');
      await scroll(tester, times: 2);
    });
  }
}
