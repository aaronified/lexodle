import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:lexodle/tiles_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appState
      ..tileStyle = 0
      ..tileTexture = noTexture
      ..tileFont = defaultTileFont
      ..supporter = false
      ..ach = {};
  });

  Future<void> open(WidgetTester tester, {bool play = false}) async {
    tester.view
      ..physicalSize = const Size(360, 740)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: TilesPage(play: play),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    await tester.scrollUntilVisible(
      f,
      300,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(f);
    await tester.pumpAndSettle();
    await tester.tap(f);
    await tester.pumpAndSettle();
  }

  testWidgets('a locked one says how it opens, an open one is chosen', (
    tester,
  ) async {
    appState.achOf('en')['played'] = AchState(times: 1);
    await open(tester);
    await tap(tester, 'tiles-style-7');
    expect(appState.tileStyle, 0);
    final a = unlockAchievement(styleUnlocks[7]!)!;
    expect(find.text('${a.title}: ${a.description}'), findsOneWidget);
    ScaffoldMessenger.of(
      tester.element(find.byKey(const ValueKey('tiles-list'))),
    ).clearSnackBars();
    await tester.pumpAndSettle();
    await tap(tester, 'tiles-style-21');
    expect(appState.tileStyle, 21);
    // a texture goes on the plain style only
    await tap(tester, 'tiles-texture-none');
    expect(appState.tileStyle, 21);
    expect(find.text(tr.settingsTilesOnlyPlain), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a font is chosen at large text on a phone', (tester) async {
    await open(tester);
    await tap(tester, 'tiles-font-atkinson');
    expect(appState.tileFont, 'atkinson');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Play version asks for the purchase', (tester) async {
    await open(tester, play: true);
    await tap(tester, 'tiles-style-21');
    expect(appState.tileStyle, 0);
    expect(find.text(tr.settingsTilesBuyAtOnce), findsWidgets);
    expect(find.byKey(const ValueKey('tiles-buy')), findsNothing);
  });
}
