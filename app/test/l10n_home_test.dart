// The home screens in each interface language (#282) on a narrow phone with
// large text: the tabs, today, you, history, playstyle, the mode settings and
// the sheets reached from them.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/choose_dailies_sheet.dart';
import 'package:lexodle/collected_word_page.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/daily_intro.dart';
import 'package:lexodle/game_modes_dialog.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/history_page.dart';
import 'package:lexodle/home.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/language_sheet.dart';
import 'package:lexodle/licences_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/mode_settings_page.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/playstyle_card.dart';
import 'package:lexodle/profile_sheet.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/words_page.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  tearDown(() {
    enabledUiLangs = const ['en', 'es', 'fr', 'de'];
    appState.uiLang = null;
    applyUiLang(null);
  });

  Future<void> ready(String code, {bool veteran = true}) async {
    enabledUiLangs = uiLangNames.keys.toList();
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    await appState.load();
    appState.lex.veteran = veteran;
    appState.setUiLang(code);
  }

  void addGames() {
    final h = History();
    final now = DateTime.now();
    for (var i = 0; i < 14; i++) {
      final mode = i.isEven ? GameMode.classic : GameMode.lockdown;
      h.add(
        at: now.subtract(Duration(days: i)).toUtc().millisecondsSinceEpoch,
        lang: 'en',
        mode: mode,
        length: 5,
        tries: 6,
        pool: 500,
        answers: const ['crane'],
        won: i % 3 != 0,
        guesses: const [
          GuessRow(
            game: 0,
            n: 0,
            word: 'crane',
            skill: 70,
            luck: 0,
            risk: 30,
            before: 50,
            after: 1,
          ),
        ],
        daily: i < 3 ? '2026-11-0${i + 1}' : '',
      );
    }
    appState.history = h;
  }

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(tester.takeException(), isNull);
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
        home: Scaffold(body: page),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await settle(tester);
  }

  /// Scrolls the page to its end, so every row is laid out.
  Future<void> scroll(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      final s = find.byType(Scrollable);
      if (s.evaluate().isEmpty) return;
      await tester.drag(s.first, const Offset(0, -500), warnIfMissed: false);
      await settle(tester);
    }
  }

  Future<void> sheet(
    WidgetTester tester,
    void Function(BuildContext) show,
  ) async {
    await open(tester, const SizedBox());
    show(tester.element(find.byType(Scaffold).last));
    await settle(tester);
    await scroll(tester);
  }

  for (final code in uiLangNames.keys) {
    group(code, () {
      testWidgets('the tabs and today, list and tiles', (tester) async {
        await ready(code);
        await open(tester, const AppShell());
        for (final tab in ['words', 'you', 'today']) {
          await tester.tap(find.byKey(ValueKey('tab-$tab-button')));
          await settle(tester);
          await scroll(tester);
        }
        for (final tiles in [false, true]) {
          appState.setTodayTiles(tiles);
          await open(tester, const TodayPage());
          await scroll(tester);
        }
      });

      testWidgets('a new player: today and you', (tester) async {
        await ready(code, veteran: false);
        await open(tester, const TodayPage());
        await scroll(tester);
        await open(tester, const YouPage());
        await scroll(tester);
      });

      testWidgets('you, history, playstyle and words', (tester) async {
        await ready(code);
        addGames();
        for (final page in const [
          YouPage(),
          HistoryPage(),
          PlaystylePage(),
          WordsPage(),
          HomePage(),
        ]) {
          await open(tester, page);
          await scroll(tester);
        }
        appState.history = History();
        await open(tester, const HistoryPage());
      });

      testWidgets('the mode settings of every mode', (tester) async {
        await ready(code);
        for (final mode in GameMode.values) {
          await open(tester, const ModeSettingsPage());
          final row = find.byKey(ValueKey('settings-${mode.name}'));
          if (row.evaluate().isEmpty) continue;
          await tester.ensureVisible(row);
          await tester.tap(row);
          await settle(tester);
          await scroll(tester);
        }
        for (final mode in GameMode.values) {
          appState.setup(mode: mode);
          await open(tester, const GameModesDialog());
          await scroll(tester);
        }
      });

      testWidgets('the sheets', (tester) async {
        await ready(code);
        await sheet(tester, showChooseDailies);
        await sheet(tester, showLanguagesChooser);
        await sheet(tester, showProfileSheet);
        appState.dailyIntroSeen = false;
        await sheet(tester, (c) => maybeShowDailyIntro(c, GameMode.lockdown));
        await open(tester, LicencesPage(about: aboutText));
        await scroll(tester);
      });

      testWidgets('dates and collected words', (tester) async {
        await ready(code);
        expect(dailyDateLabel('2026-11-13'), isNotEmpty);
        expect(dailyLetter('2026-11-13'), hasLength(1));
        for (final mode in GameMode.values) {
          expect(mode.label, isNotEmpty);
          expect(mode.sub, isNotEmpty);
        }
        for (final saved in [true, false]) {
          expect(collectedCaption(saved, true), isNotEmpty);
        }
      });
    });
  }
}
