import 'package:flutter/foundation.dart'
    show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_shell.dart';
import 'package:lexodle/home.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/ui_kit.dart';
import 'package:lexodle/you_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
  });

  Future<void> show(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: HomeSwitch()));
    await tester.pump();
  }

  testWidgets('the old home stays until the preview is on', (tester) async {
    appState.newUi = false;
    await show(tester);
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.byType(AppShell), findsNothing);
  });

  testWidgets('a new player has today and you; the rest come as taught', (
    tester,
  ) async {
    appState.newUi = true;
    addTearDown(() => appState.newUi = false);
    appState.lex.veteran = false;
    appState.stats.played = 1;
    await show(tester);
    expect(find.byType(AppShell), findsOneWidget);
    expect(find.byType(TodayPage), findsOneWidget);
    expect(find.text('words'), findsNothing);
    // classic only: no learn tab, how to play classic is in you
    final learnTab = find.byKey(const ValueKey('tab-learn-button'));
    expect(learnTab, findsNothing);
    await tester.tap(find.text('you').last);
    await tester.pump();
    // (tall enough for all of the you tab)
    await tester.binding.setSurfaceSize(const Size(420, 1400));
    await tester.pump();
    expect(find.byType(YouPage), findsOneWidget);
    expect(find.byKey(const ValueKey('you-row-how-to-play')), findsOneWidget);
    // the second mode (quartet) opens the learn tab, and it leaves you
    appState.stats.played = 4;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    appState.notifyListeners();
    await tester.pump();
    expect(learnTab, findsOneWidget);
    expect(find.byKey(const ValueKey('you-row-how-to-play')), findsNothing);
    // the tab on show stays you
    expect(find.byType(YouPage), findsOneWidget);
    appState.stats.played = 9;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    appState.notifyListeners();
    await tester.pump();
    expect(find.text('words'), findsWidgets);
    expect(learnTab, findsOneWidget);
  });

  testWidgets('a veteran has all four tabs', (tester) async {
    appState.newUi = true;
    addTearDown(() => appState.newUi = false);
    appState.lex.veteran = true;
    await show(tester);
    for (final t in ['today', 'words', 'learn', 'you']) {
      expect(find.text(t), findsWidgets);
    }
  });

  testWidgets(
    'the tab bar is flat: the chosen label is bold, a tap shows its page',
    (tester) async {
      appState.newUi = true;
      addTearDown(() => appState.newUi = false);
      appState.lex.veteran = false;
      appState.stats.played = 1;
      await show(tester);
      expect(find.byKey(const ValueKey('tabs')), findsOneWidget);
      expect(
        tester.widget(find.byKey(const ValueKey('tabs'))),
        isA<FlatTabBar>(),
      );
      FontWeight? weight(String id) => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(ValueKey('tab-$id-button')),
              matching: find.text(id),
            ),
          )
          .style
          ?.fontWeight;
      expect(find.byType(TodayPage), findsOneWidget);
      expect(weight('today'), FontWeight.w700);
      expect(weight('you'), isNot(FontWeight.w700));
      await tester.tap(find.byKey(const ValueKey('tab-you-button')));
      await tester.pump();
      expect(find.byType(YouPage), findsOneWidget);
      expect(weight('you'), FontWeight.w700);
      expect(weight('today'), isNot(FontWeight.w700));
    },
  );

  testWidgets('every scrollable stretches at its ends, on any platform', (
    tester,
  ) async {
    for (final p in [TargetPlatform.iOS, TargetPlatform.linux]) {
      debugDefaultTargetPlatformOverride = p;
      await tester.pumpWidget(
        MaterialApp(
          scrollBehavior: const AppScrollBehavior(),
          home: ListView(children: [for (var i = 0; i < 40; i++) Text('$i')]),
        ),
      );
      expect(find.byType(StretchingOverscrollIndicator), findsOneWidget);
      final ctx = tester.element(find.byType(ListView));
      expect(
        const AppScrollBehavior().getScrollPhysics(ctx),
        isA<ClampingScrollPhysics>(),
      );
      debugDefaultTargetPlatformOverride = null;
    }
  });

  testWidgets('switches have no outline and a visible off knob', (
    tester,
  ) async {
    final t = buildTheme(Brightness.light).switchTheme;
    final c = buildTheme(Brightness.light).colorScheme;
    expect(t.trackOutlineWidth!.resolve({}), 0);
    expect(t.trackColor!.resolve({WidgetState.selected}), c.secondary);
    expect(t.thumbColor!.resolve({WidgetState.selected}), c.onSecondary);
    expect(t.thumbColor!.resolve({}), c.onSurfaceVariant);
  });

  testWidgets('a disabled switch is faded, unlike an enabled off one', (
    tester,
  ) async {
    for (final b in [Brightness.light, Brightness.dark]) {
      final t = buildTheme(b).switchTheme;
      final c = buildTheme(b).colorScheme;
      const disabled = {WidgetState.disabled};
      expect(
        t.trackColor!.resolve(disabled),
        c.onSurface.withValues(alpha: 0.12),
      );
      expect(
        t.thumbColor!.resolve(disabled),
        c.onSurface.withValues(alpha: 0.38),
      );
      expect(t.trackColor!.resolve(disabled), isNot(t.trackColor!.resolve({})));
      expect(t.thumbColor!.resolve(disabled), isNot(t.thumbColor!.resolve({})));
    }
  });
}
