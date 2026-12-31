// The first run in every interface language (#282): each page on a small phone
// with large text, played far enough to show its lines, with no overflow.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/first_run/lesson_boards.dart';
import 'package:lexodle/rescue.dart';
import 'package:lexodle/first_run/first_game_page.dart';
import 'package:lexodle/first_run/gateway_page.dart';
import 'package:lexodle/first_run/language_theme_page.dart';
import 'package:lexodle/first_run/first_game_engine.dart';
import 'package:lexodle/first_run/lesson_game.dart';
import 'package:lexodle/first_run/lex_step_page.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/first_run/modes_offer_page.dart';
import 'package:lexodle/first_run/modes_tour_page.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  setUp(() async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', length: 5, tries: 6);
    appState.modesTaught.clear();
  });

  tearDown(() {
    enabledUiLangs = uiLangNames.keys.toList();
    appState.uiLang = null;
    applyUiLang(null);
  });

  Future<void> show(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(360, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.platformDispatcher.textScaleFactorTestValue = 1.35;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
    for (var i = 0; i < 4; i++) {
      await t.pump();
    }
  }

  void fits(WidgetTester t, String where) =>
      expect(t.takeException(), isNull, reason: where);

  Future<void> type(
    WidgetTester t,
    String w, {
    Set<int> skip = const {},
  }) async {
    for (var i = 0; i < w.length; i++) {
      if (skip.contains(i)) continue;
      await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: w[i]);
    }
    await t.pump();
  }

  Future<void> enter(WidgetTester t) async {
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pumpAndSettle();
  }

  Future<void> tapKey(WidgetTester t, String key) async {
    final f = find.byKey(ValueKey(key));
    await t.ensureVisible(f);
    await t.pumpAndSettle();
    await t.tap(f);
    await t.pumpAndSettle();
  }

  void nothing() {}

  for (final code in uiLangNames.keys) {
    group(code, () {
      setUp(() => appState.setUiLang(code));

      testWidgets('the pages around the first game', (t) async {
        final langs = (await t.runAsync(WordBank.languages))!;
        await show(
          t,
          LanguageThemePage(
            onStart: nothing,
            onSkip: nothing,
            languages: Future.value(langs),
          ),
        );
        expect(find.text(tr.firstrunStartPlaying), findsOneWidget);
        fits(t, '$code language');
        await tapKey(t, 'more-languages');
        await t.drag(find.byType(ListView), const Offset(0, -3000));
        await t.pumpAndSettle();
        fits(t, '$code language, all shown');

        await show(t, LexStepPage(onOkay: nothing));
        await tapKey(t, 'lex-step-maths-toggle');
        await t.ensureVisible(find.byKey(const ValueKey('lex-step-okay')));
        await t.pumpAndSettle();
        fits(t, '$code lex');

        await show(t, GatewayPage(onOkay: nothing, onReplay: nothing));
        expect(find.text(tr.firstrunGatewayTitle), findsOneWidget);
        fits(t, '$code gateway');

        await show(t, ModesOfferPage(onLearn: nothing, onSkip: nothing));
        fits(t, '$code offer');
        await tapKey(t, 'offer-skip');
        expect(find.text(tr.firstrunSkipTitle), findsOneWidget);
        fits(t, '$code skip dialog');

        await show(t, ModesTourPage(onLearn: (_) {}, onDone: nothing));
        for (var i = 0; i < 6; i++) {
          fits(t, '$code tour $i');
          await tapKey(t, 'tour-next');
        }
        fits(t, '$code tour end');
      });

      testWidgets('the first game', (t) async {
        final bank = (await t.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;
        await show(t, FirstGamePage(onDone: nothing, onClose: nothing));
        expect(find.text(tr.firstrunCoachType), findsOneWidget);
        fits(t, '$code first');
        await type(t, 'qqqqq');
        await enter(t);
        fits(t, '$code not a word');
        for (var i = 0; i < 5; i++) {
          await t.sendKeyEvent(LogicalKeyboardKey.backspace);
        }
        final words = bank.guessable(5);
        // the colours, with the legend and the suggestion
        await type(t, words.first);
        await enter(t);
        expect(find.byKey(const ValueKey('legend')), findsOneWidget);
        fits(t, '$code legend');
        await tapKey(t, 'suggestion');
        await enter(t);
        // the lines of the blanks and the lock, then stuck and free
        for (var i = 0; i < 6; i++) {
          fits(t, '$code line $i');
          if (find.byKey(const ValueKey('first-next')).evaluate().isEmpty) {
            break;
          }
          await tapKey(t, 'first-next');
        }
        expect(find.byKey(const ValueKey('first-pass')), findsOneWidget);
        fits(t, '$code free');
      });

      testWidgets('the lessons', (t) async {
        for (final mode in GameMode.loopFor('en')) {
          if (mode == GameMode.classic) continue;
          final bank = (await t.runAsync(() => loadLessonBank(mode)))!;
          await show(t, ModeLessonPage(mode: mode, onDone: nothing));
          fits(t, '$code ${mode.name}');
          await type(t, mode.isEquations ? '1+1+1=33' : 'qqqqq');
          await enter(t);
          fits(t, '$code ${mode.name} refused');
          for (var i = 0; i < 8; i++) {
            await t.sendKeyEvent(LogicalKeyboardKey.backspace);
          }
          // liar and blitz have pages of their own, played to the end
          if (!mode.scored) {
            final pool = bank.engine.pool;
            for (final w in [
              pool.first,
              if (mode == GameMode.liar)
                bank.engine.pick(pool.first, Shape.classic)
              else
                // (one may be the word that opens a blitz row, and refused)
                ...pool.skip(1).take(14),
            ]) {
              if (find.text(tr.firstrunGotIt).evaluate().isNotEmpty) break;
              await type(t, w);
              await enter(t);
              await t.pump(const Duration(seconds: 1));
              fits(t, '$code ${mode.name} $w');
              // a refused word stays typed
              for (var i = 0; i < 5; i++) {
                await t.sendKeyEvent(LogicalKeyboardKey.backspace);
              }
            }
            expect(find.text(tr.firstrunGotIt), findsOneWidget);
            continue;
          }
          // a rescue's word is drawn by chance, so no mirror can know it: two
          // guesses that are not on its board are enough to leave
          if (mode == GameMode.rescue) {
            final given = [
              for (var r = 0; r < rescueWords; r++)
                [
                  for (var i = 0; i < 5; i++)
                    t
                        .widget<LessonTile>(find.byKey(ValueKey('given-$r-$i')))
                        .ch,
                ].join(),
            ];
            final words = bank.engine.pool.where((w) => !given.contains(w));
            for (final w in words.take(2)) {
              await type(t, w);
              await enter(t);
              fits(t, '$code ${mode.name} $w');
            }
            expect(find.text(tr.firstrunGotIt), findsOneWidget);
            continue;
          }
          // a scripted play, as the lesson's own tests play it
          final mirror = LessonGame(mode, bank.engine);
          var guard = 0;
          while (!mirror.done && guard++ < 60) {
            final w = mirror.made == 0
                ? bank.engine.pool.first
                : switch (mode) {
                    GameMode.duo || GameMode.quartet =>
                      mirror.targets[mirror.solved.indexOf(false)],
                    GameMode.relay =>
                      mirror.targets.length > mirror.active
                          ? mirror.targets[mirror.active]
                          : bank.engine.pool[1],
                    GameMode.mastermind => mirror.candidates.first,
                    _ => mirror.targets.first,
                  };
            await type(t, w, skip: mirror.greens.keys.toSet());
            await enter(t);
            mirror.guess(w);
            fits(t, '$code ${mode.name} guess ${mirror.made}');
          }
          expect(mirror.done, isTrue);
          expect(find.text(tr.firstrunGotIt), findsOneWidget);
        }
      });
    });
  }
}
