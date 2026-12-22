// The game screens in each interface language (#282) on a narrow phone with
// large text: a game in play and finished, the hints, quartet and relay, the
// other players' marks, the diy page and guess the best.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/compare_section.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/guess_page.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/place_info.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late WordBank bank;

  setUpAll(() async {
    await loadAppFonts();
    bank = await WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    );
  });

  tearDown(() {
    enabledUiLangs = const ['en', 'es', 'fr', 'de'];
    appState.uiLang = null;
    applyUiLang(null);
  });

  Future<void> ready(String code) async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    await appState.load();
    appState.lex.veteran = true;
    appState.lex.balance = 100;
    appState.setUiLang(code);
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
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
    expect(tester.takeException(), isNull);
  }

  Future<void> play(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  Future<void> hints(WidgetTester tester) async {
    await tester.tap(find.byType(HintBar));
    await settle(tester);
    expect(tester.takeException(), isNull);
    // a short tap says so, then a hint is bought
    await tester.tap(find.byType(HintHoldRow).first);
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.takeException(), isNull);
    tester.widget<HintHoldRow>(find.byType(HintHoldRow).first).onBuy();
    await settle(tester);
    expect(tester.takeException(), isNull);
  }

  for (final code in uiLangNames.keys) {
    for (final mode in [GameMode.classic, GameMode.lockdown, GameMode.blind]) {
      testWidgets('${mode.name} fits in $code', (tester) async {
        await ready(code);
        appState.setup(lang: 'en', length: 5, tries: 6, mode: mode);
        await open(tester, GamePage(bank: bank, mode: mode, random: Random(7)));
        // too short: the line under the tries says so
        await play(tester, 'ab');
        final answer =
            (tester.state(find.byType(GamePage)) as dynamic).answer as String;
        await play(tester, answer == 'slate' ? 'crane' : 'slate');
        await hints(tester);
        await play(tester, answer);
      });
    }

    for (final mode in [GameMode.quartet, GameMode.relay]) {
      testWidgets('${mode.name} fits in $code', (tester) async {
        await ready(code);
        appState.setup(lang: 'en', length: 5, tries: 8, mode: mode);
        await open(tester, MultiGamePage(bank: bank, random: Random(7)));
        final boards =
            (tester.state(find.byType(MultiGamePage)) as dynamic).game.boards;
        await play(tester, 'ab');
        await hints(tester);
        for (final b in boards) {
          await play(tester, b.answer as String);
        }
      });
    }

    testWidgets('diy fits in $code', (tester) async {
      await ready(code);
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      );
      await open(tester, const DiyPage());
      for (var i = 0; i < 5; i++) {
        await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
        await settle(tester);
        expect(tester.takeException(), isNull);
      }
      // the link of a word, in its dialog
      final keys = tester.widget<LetterKeyboard>(find.byType(LetterKeyboard));
      for (final ch in 'crane'.split('')) {
        keys.onLetter(ch);
        await tester.pump();
      }
      tester.widget<LetterKeyboard>(find.byType(LetterKeyboard)).onEnter();
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('diy-link')), findsOneWidget);
    });

    testWidgets('guess the best fits in $code', (tester) async {
      await ready(code);
      await open(tester, GuessPage(bank: bank, seed: 3));
      final option = find.byKey(const ValueKey('guess-option-0'));
      await tester.ensureVisible(option);
      await tester.tap(option);
      await settle(tester);
      expect(tester.takeException(), isNull);
    });

    testWidgets('how you compare and a place fit in $code', (tester) async {
      await ready(code);
      await open(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: CompareSection(
              bank: bank,
              game: GameRow(
                id: 0,
                at: 0,
                lang: 'en',
                mode: GameMode.classic,
                length: 5,
                tries: 6,
                pool: 2000,
                answers: const ['crane'],
                won: true,
              ),
              senders: [
                LinkSender(
                  name: 'maya',
                  id: 'aaaa',
                  guesses: const ['slate', 'crane'],
                  hinted: const [1],
                ),
                LinkSender(
                  name: 'alexandra-maria',
                  id: 'bbbb',
                  guesses: const [
                    'slate',
                    'pound',
                    'moist',
                    'brick',
                    'fight',
                    'jumpy',
                  ],
                ),
              ],
              mine: const CompareNumbers(
                guesses: 3,
                solved: true,
                skill: 70,
                luck: 10,
                risk: 20,
              ),
              measures: true,
            ),
          ),
        ),
      );
      expect(find.text(tr.gameHowYouCompare), findsOneWidget);
      final places = (await tester.runAsync(
        () => Geography.load(bank.language),
      ))!;
      showPlaceInfo(
        tester.element(find.byType(CompareSection)),
        places.valid.map(Geography.placeOf).nonNulls.first,
      );
      await settle(tester);
      expect(tester.takeException(), isNull);
    });
  }
}
