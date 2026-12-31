// The story at the top of the about page: the learn card (its mode slider and
// its link to the learn tab) and the links out. The licences under it are in
// licences_page_test.dart.
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/learn_home.dart';
import 'package:lexodle/licences_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/settings_page.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;
  setUpAll(() async {
    bank = await WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    );
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', mode: GameMode.classic);
    appState.lex.veteran = true;
    appState.stats.played = 0;
  });

  final scroller = find.byKey(const ValueKey('about-scroll'));
  final link = find.byKey(const ValueKey('about-learn-link'));
  final when = find.byKey(const ValueKey('about-learn-when'));
  Finder lesson(LearnItem item) =>
      find.byKey(ValueKey('about-lesson-${item.name}'));

  Future<void> reach(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(
      f,
      150,
      scrollable: find
          .descendant(of: scroller, matching: find.byType(Scrollable))
          .first,
    );
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, {List<Uri>? opened}) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: LicencesPage(
          load: () async => const [],
          open: (u) async {
            opened?.add(u);
            return true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  void expectLessons(GameMode mode) {
    for (final item in LearnItem.values) {
      expect(
        lesson(item),
        learnItemsOf(mode).contains(item) ? findsOneWidget : findsNothing,
        reason: '${mode.name} ${item.name}',
      );
    }
  }

  testWidgets('the slider shows what the learn tab has for each mode', (
    tester,
  ) async {
    await open(tester);
    final next = find.byKey(const ValueKey('about-modes-next'));
    await reach(tester, next);
    final modes = GameMode.loopFor('en');
    var at = modes.indexOf(GameMode.classic);
    for (var i = 0; i < modes.length; i++) {
      expectLessons(modes[at % modes.length]);
      await tester.tap(next);
      await tester.pumpAndSettle();
      at++;
    }
    // the slider only browses: learn and free play stay where they were
    expect(appState.learnMode, GameMode.classic);
    expect(appState.mode, GameMode.classic);
  });

  test('no mode is offered a lesson it does not have', () {
    for (final m in GameMode.standard) {
      final items = learnItemsOf(m);
      final four = const {
        GameMode.classic,
        GameMode.blind,
        GameMode.mastermind,
      }.contains(m);
      expect(items.contains(LearnItem.guessBest), four, reason: m.name);
      // (duo, liar and blitz have their guide and their lesson alone)
      expect(items.contains(LearnItem.clue), !four && !m.added, reason: m.name);
      expect(items.contains(LearnItem.solver), solverIn(m), reason: m.name);
    }
  });

  testWidgets('every lesson of the list is on the learn tab of its mode', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    for (final m in GameMode.loopFor('en')) {
      appState.setLearnMode(m);
      await tester.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          home: LearnHomePage(bank: bank),
        ),
      );
      await tester.pumpAndSettle();
      for (final item in learnItemsOf(m)) {
        expect(
          find.text(item.title(m)),
          findsOneWidget,
          reason: '${m.name} ${item.name}',
        );
      }
    }
    appState.setLearnMode(GameMode.classic);
  });

  testWidgets('before the learn tab opens it says when, with no link', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 1;
    await open(tester);
    await reach(tester, when);
    expect(
      tester.widget<Text>(when).data,
      'the learn tab opens at game 4. the lessons and drills open at game 24.',
    );
    expect(link, findsNothing);
  });

  testWidgets('before the drills open it links and says when they do', (
    tester,
  ) async {
    appState.lex.veteran = false;
    appState.stats.played = 10;
    await open(tester);
    await reach(tester, link);
    expect(
      tester.widget<Text>(when).data,
      'the lessons and drills open at game 24.',
    );
  });

  Future<void> openApp(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const LexodleApp(initialRoute: Routes.about));
    await tester.pumpAndSettle();
    expect(find.byType(LicencesPage), findsOneWidget);
  }

  testWidgets('the link shows the learn tab, on the mode picked', (
    tester,
  ) async {
    appState.newUi = true;
    addTearDown(() => appState.newUi = false);
    await openApp(tester);
    await reach(tester, find.byKey(const ValueKey('about-modes-next')));
    await tester.tap(find.byKey(const ValueKey('about-modes-next')));
    await tester.pumpAndSettle();
    final picked = GameMode.loopFor(
      'en',
    )[GameMode.loopFor('en').indexOf(GameMode.classic) + 1];
    await reach(tester, link);
    expect(when, findsNothing);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(LicencesPage), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byKey(const ValueKey('tab-learn')), findsOneWidget);
    expect(appState.learnMode, picked);
    appState.setLearnMode(GameMode.classic);
  });

  testWidgets('with no tabs the link opens the learn page', (tester) async {
    appState.newUi = false;
    await openApp(tester);
    await reach(tester, link);
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.byType(LearnHomePage), findsOneWidget);
  });

  Future<void> tapLink(WidgetTester tester) async {
    await reach(tester, link);
    await tester.tap(link);
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsThenAbout(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('settings-button')).last);
    await tester.pumpAndSettle();
    final row = find.byKey(const ValueKey('licences-button'));
    await tester.scrollUntilVisible(
      row,
      150,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(row);
    await tester.pumpAndSettle();
    await tester.tap(row);
    await tester.pumpAndSettle();
    expect(find.byType(LicencesPage), findsOneWidget);
  }

  testWidgets('from the settings sheet the link lands on learn, sheets gone', (
    tester,
  ) async {
    appState.newUi = true;
    addTearDown(() => appState.newUi = false);
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    await openSettingsThenAbout(tester);
    // back from about is the settings sheet again
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(LicencesPage), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('licences-button')));
    await tester.pumpAndSettle();
    await tapLink(tester);
    expect(find.byType(LicencesPage), findsNothing);
    expect(find.byType(SettingsPage), findsNothing);
    expect(find.byKey(const ValueKey('tab-learn')), findsOneWidget);
    // nothing left under the tab to go back to
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    expect(navigator.canPop(), isFalse);
  });

  testWidgets('a second shell over the first does not catch the link', (
    tester,
  ) async {
    appState.newUi = true;
    addTearDown(() => appState.newUi = false);
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const LexodleApp());
    await tester.pumpAndSettle();
    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );
    // what a link the app cannot open lays over the home screen
    navigator.pushNamed('/nowhere');
    await tester.pumpAndSettle();
    navigator.pushNamed(Routes.about);
    await tester.pumpAndSettle();
    await tapLink(tester);
    expect(navigator.canPop(), isFalse);
    expect(find.byKey(const ValueKey('tab-learn')), findsOneWidget);
  });

  testWidgets('a mode still to come says the game it opens at', (tester) async {
    appState.lex.veteran = false;
    appState.stats.played = 10;
    await open(tester);
    final next = find.byKey(const ValueKey('about-modes-next'));
    await reach(tester, next);
    final modes = GameMode.loopFor('en');
    var at = modes.indexOf(GameMode.classic);
    while (modes[at % modes.length] != GameMode.equations) {
      await tester.tap(next);
      await tester.pumpAndSettle();
      at++;
    }
    expect(
      tester.widget<Text>(when).data,
      'equations opens at game 16. the lessons and drills open at game 24.',
    );
  });

  testWidgets('of 200 licences only those in view are built', (tester) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        home: LicencesPage(
          load: () async => [
            for (var i = 100; i < 300; i++) PackageLicence('p$i', const ['t']),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final tiles = find.byWidgetPredicate(
      (w) => switch (w.key) {
        ValueKey<String>(:final value) => value.startsWith('licence-tile-'),
        _ => false,
      },
      skipOffstage: false,
    );
    expect(tiles.evaluate().length, lessThan(30));
    // the end is known before the rows are built, so one jump reaches it
    final c = tester.widget<CustomScrollView>(scroller).controller!;
    c.jumpTo(c.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(c.offset, c.position.maxScrollExtent);
    expect(find.text('p299'), findsOneWidget);
    expect(tiles.evaluate().length, lessThan(30));
  });

  testWidgets('with no licence read, no search is blamed', (tester) async {
    await open(tester);
    expect(
      find.byKey(const ValueKey('licences-empty'), skipOffstage: false),
      findsNothing,
    );
  });

  testWidgets('the address of a licence text opens the about page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const LexodleApp(
        initialRoute: '${Routes.about}/Flags%20(Twemoji%20graphics)',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LicencesPage), findsOneWidget);
  });

  testWidgets('fits a narrow phone at twice the text size, strip and all', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 560));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: LicencesPage(
          load: () async => [
            for (var i = 0; i < 26; i++)
              PackageLicence(String.fromCharCode(97 + i), ['text']),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final c = tester.widget<CustomScrollView>(scroller).controller!;
    for (var i = 0; i < 40 && c.offset < c.position.maxScrollExtent; i++) {
      c.jumpTo(min(c.offset + 300, c.position.maxScrollExtent));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('the links open the wiki and the paper', (tester) async {
    final opened = <Uri>[];
    await open(tester, opened: opened);
    for (final key in ['about-scores', 'about-paper', 'about-wiki']) {
      await reach(tester, find.byKey(ValueKey(key)));
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
    }
    expect(
      [for (final u in opened) u.toString()],
      [
        'https://github.com/aaronified/lexodle/wiki/Skill-luck-and-risk',
        'https://github.com/aaronified/lexodle/tree/main/docs/paper',
        'https://github.com/aaronified/lexodle/wiki/',
      ],
    );
  });
}
