
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lexodle/routes.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/opening_page.dart';
import 'package:lexodle/precomputed.dart';
import 'package:lexodle/main.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // the learn page scores its position on the test's own thread: the small
  // equation pool keeps that quick, whatever day the tests run
  final clock = dailyClock;
  setUp(() => dailyClock = () => DateTime.utc(2026, 12, 1));
  tearDown(() => dailyClock = clock);

  testWidgets('every learn page is titled mode/learn/page for the tab', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    await appState.load();
    appState.lex.veteran = true; // the full learn page is open
    final titles = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setApplicationSwitcherDescription') {
          titles.add((call.arguments as Map)['label'] as String);
        }
        return null;
      },
    );
    for (final (mode, route, title) in [
      (GameMode.classic, Routes.learn, 'classic/learn'),
      (GameMode.equations, Routes.learn, 'equations/learn'),
      (GameMode.blind, Routes.learn, 'blind/learn'),
    ]) {
      appState.setup(
        lang: 'en',
        length: mode == GameMode.equations ? 6 : 5,
        mode: mode,
      );
      await tester.runAsync(() async {
        final langs = await WordBank.languages();
        final en = langs.firstWhere((l) => l.code == 'en');
        await WordBank.load(en);
        await Equations.load(en);
      });
      titles.clear();
      await tester.pumpWidget(
        MaterialApp(initialRoute: route, onGenerateRoute: onGenerateRoute),
      );
      for (var i = 0; i < 40 && !titles.contains(title); i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(titles, contains(title), reason: route);
    }
    // a page of learn has its own: the guide, with its own address
    appState.setup(lang: 'en', length: 6, mode: GameMode.equations);
    await tester.pumpAndSettle();
    titles.clear();
    await tester.tap(find.byKey(const ValueKey('learn-pill-liar')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('learn-card-master')));
    await tester.pumpAndSettle();
    expect(titles, contains('liar/learn/guide'));
    expect(
      ModalRoute.of(tester.element(find.byKey(const ValueKey('mode-guide'))))!
          .settings
          .name,
      '/liar${Routes.learnGuide}',
    );
  });

  test('a learn address with a mode opens that mode', () async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.lex.veteran = true; // the full learn page is open
    appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
    final routes = onGenerateInitialRoutes('/blind/learn/master');
    // learn browses the mode: the free play mode stays as it was (#265)
    expect(appState.learnMode, GameMode.blind);
    expect(appState.mode, GameMode.classic);
    expect(routes.last.settings.name, '/blind/learn/master');
    // the plain address is the mode in view
    final plain = onGenerateRoute(const RouteSettings(name: '/learn/master'));
    expect(plain.settings.name, '/blind/learn/master');
  });

  testWidgets('a direct link to the guide names the tab for the guide', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    await appState.load();
    appState.lex.veteran = true; // the full learn page is open
    appState.setup(lang: 'en', length: 5, mode: GameMode.blind);
    await tester.runAsync(() async {
      await WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      );
    });
    final titles = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'SystemChrome.setApplicationSwitcherDescription') {
          titles.add((call.arguments as Map)['label'] as String);
        }
        return null;
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        initialRoute: '/blind/learn/guide',
        onGenerateInitialRoutes: onGenerateInitialRoutes,
        onGenerateRoute: onGenerateRoute,
      ),
    );
    // the learn page under it takes a moment to have its words: the last
    // name given is still the guide's
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(titles.last, 'blind/learn/guide');
  });

  test('the learn pages weigh by the chances the game does', () {
    for (final m in GameMode.values) {
      appState.setup(lang: 'en', length: 5, mode: m, draw: Draw.sigmoid);
      expect(
        appState.learnDraw,
        m == GameMode.equations || m == GameMode.mastermind
            ? Draw.equal
            : Draw.sigmoid,
        reason: '$m',
      );
    }
  });

  testWidgets('the opening of the equations asks for the file that exists', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 2000));
    await appState.load();
    appState.lex.veteran = true; // the full learn page is open
    appState.setup(
      lang: 'en',
      length: 5,
      mode: GameMode.equations,
      eqLength: 7,
      draw: Draw.sigmoid,
    );
    final bank = (await tester.runAsync(
      () async => Equations.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    final asked = <String>[];
    precomputedClient = () => MockClient((r) async {
      asked.add(r.url.path);
      return http.Response('', 404);
    });
    addTearDown(
      () =>
          precomputedClient = () =>
              MockClient((_) async => http.Response('', 404)),
    );
    await tester.pumpWidget(MaterialApp(home: OpeningPage(bank: bank)));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // learn is at 8 tiles whatever free play is set to (here 7, #261)
    final words = bank.guessable(8);
    final file = openingFileName(openingKeyOf(words, words, null, false));
    expect(
      asked.any((p) => p.endsWith('/trees/$file.json')),
      isTrue,
      reason: '$asked',
    );
  });
}
