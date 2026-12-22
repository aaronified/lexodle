import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/page_sheet.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/licences_page.dart';
import 'package:lexodle/logo.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _rule = 'guess the word in as many tries as your difficulty allows.';

/// Remembers the name of the screen on top, as the browser's address bar
/// follows it.
class _Names extends NavigatorObserver {
  final stack = <String?>[];
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previous) =>
      stack.add(route.settings.name);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previous) =>
      stack.removeLast();
  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    stack
      ..removeLast()
      ..add(newRoute?.settings.name);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'fr', length: 4, tries: 3);
  });

  Future<_Names> open(WidgetTester tester, String? route) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    final names = _Names();
    await tester.pumpWidget(
      LexodleApp(initialRoute: route, observers: [names]),
    );
    await tester.pumpAndSettle();
    return names;
  }

  Finder home() => find.byType(LexodleLogo);

  NavigatorState nav(WidgetTester tester) =>
      tester.state<NavigatorState>(find.byType(Navigator));

  testWidgets('every address opens its screen with home underneath', (
    tester,
  ) async {
    for (final (route, marker) in [
      (Routes.achievements, find.text('achievements')),
      (Routes.howTo, find.text(_rule)),
      (Routes.settings, find.text('settings')),
      (Routes.gameModes, find.text('game modes')),
      (Routes.about, find.byType(LicencesPage)),
    ]) {
      await open(tester, route);
      expect(marker, findsOneWidget, reason: route);
      expect(nav(tester).canPop(), isTrue, reason: '$route has home under it');

      // back, as the browser's back button does
      nav(tester).pop();
      await tester.pumpAndSettle();
      expect(marker, findsNothing, reason: '$route closes');
      expect(home(), findsOneWidget, reason: '$route goes back to home');
      expect(nav(tester).canPop(), isFalse);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the game and the solver open by address and load their words', (
    tester,
  ) async {
    await open(tester, Routes.play);
    // the word file is read with real file IO, which fake-async cannot await
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(find.text('3 tries left'), findsOneWidget);
    expect(nav(tester).canPop(), isTrue);
    await tester.pumpWidget(const SizedBox());

    await open(tester, Routes.solver);
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(find.textContaining('words fit'), findsOneWidget);
    nav(tester).pop();
    await tester.pumpAndSettle();
    expect(home(), findsOneWidget);
  });

  testWidgets('a refresh waits for the saved settings before building', (
    tester,
  ) async {
    // settings not read yet, as on a page opened by address
    appState.loaded = false;
    await open(tester, Routes.play);
    expect(find.text('loading…'), findsOneWidget);
    expect(find.text('3 tries left'), findsNothing);
  });

  testWidgets('unknown addresses and a review without a game show home', (
    tester,
  ) async {
    for (final route in ['/nope', Routes.review, '/play/review?x=1']) {
      await open(tester, route);
      expect(home(), findsOneWidget, reason: route);
      expect(nav(tester).canPop(), isFalse, reason: '$route is just home');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the review fallback is the home switch', (tester) async {
    await open(tester, Routes.review);
    expect(find.byType(HomeSwitch), findsOneWidget);
  });

  testWidgets('the daily route takes its mode from its argument', (
    tester,
  ) async {
    await tester.pumpWidget(const SizedBox());
    final context = tester.element(find.byType(SizedBox));
    BankGate gate(Object? arguments) {
      final route = onGenerateRoute(
        RouteSettings(name: Routes.daily, arguments: arguments),
      );
      return (route as MaterialPageRoute<void>).builder(context) as BankGate;
    }

    appState.setup(mode: GameMode.quartet);
    // the argument decides, and the mode in view is left as it is
    expect(gate(GameMode.equations).equations, isTrue);
    expect(gate(GameMode.themed).places, isTrue);
    expect(gate(GameMode.relay).equations, isFalse);
    expect(appState.mode, GameMode.quartet);
    // an old caller gives none: the mode in view is the default
    appState.setup(mode: GameMode.equations);
    expect(gate(null).equations, isTrue);
    expect(gate(GameMode.classic).equations, isFalse);
    expect(appState.mode, GameMode.equations);
    // the next tests start from the classic mode in view
    appState.setup(mode: GameMode.classic);
  });

  testWidgets('moving about names each screen, as the address bar needs', (
    tester,
  ) async {
    final names = await open(tester, null);
    expect(names.stack, ['/']);

    await tester.tap(find.byTooltip('settings'));
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.settings]);
    // about is inside it
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('licences-button')),
      300,
      scrollable: find
          .descendant(
            of: find.byType(PageSheet),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(find.byKey(const ValueKey('licences-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('licences-button')));
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.settings, Routes.about]);
    nav(tester).pop(); // back from about is settings
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.settings]);
    nav(tester).pop(); // and back from settings is home
    await tester.pumpAndSettle();
    expect(names.stack, ['/']);

    await tester.tap(find.byTooltip('game modes'));
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.gameModes]);

    // play replaces the popup: back from the game is home, not the popup
    await tester.tap(find.byKey(const ValueKey('settings-play')));
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.play]);
    nav(tester).pop();
    await tester.pumpAndSettle();
    expect(names.stack, ['/']);

    await tester.tap(find.textContaining('achievements'));
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.achievements]);
    nav(tester).pop();
    await tester.pumpAndSettle();

    await tester.tap(find.text('play'));
    await tester.pumpAndSettle();
    expect(names.stack, ['/', Routes.play]);
  });

  /// Opens [route] and lets the first frame and its toast draw. It does not
  /// settle: a toast leaves by itself after a while.
  Future<void> openFresh(WidgetTester tester, String route) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await tester.pumpWidget(LexodleApp(initialRoute: route));
    // the word lists are read with real file IO, which fake-async cannot await
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('a link that cannot be opened says why, once, and lands on home '
      'or the maker', (tester) async {
    await openFresh(tester, '/puzzle?l=en&m=classic&d=2099-01-01');
    expect(home(), findsOneWidget);
    expect(find.text('that puzzle is not out yet'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await openFresh(tester, '/puzzle?l=en&m=classic&d=nope');
    expect(home(), findsOneWidget);
    expect(find.text('that link could not be opened'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());

    await openFresh(tester, '/diy?l=en&t=99');
    expect(find.byType(DiyPage), findsOneWidget);
    expect(find.text('that link could not be opened'), findsOneWidget);
  });

  testWidgets('a page opened without a query says nothing', (tester) async {
    await openFresh(tester, Routes.diy);
    expect(find.byType(DiyPage), findsOneWidget);
    expect(find.text('that link could not be opened'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await openFresh(tester, '/puzzle');
    expect(home(), findsOneWidget);
    expect(find.text('that link could not be opened'), findsNothing);
  });

  test('a link opened by the Android app is its fragment', () {
    const link = 'https://aaronified.github.io/lexodle/#/puzzle?l=en&n=5';
    expect(routeOf(link), '/puzzle?l=en&n=5');
    expect(routeOf('/puzzle?l=en'), '/puzzle?l=en');
    expect(routeOf('https://aaronified.github.io/lexodle/'), '/');
    expect(routeOf(null), '/');
  });
}
