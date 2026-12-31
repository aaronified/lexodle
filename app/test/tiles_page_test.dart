import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/l10n/tr.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/resizable_panel.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/reveal.dart';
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
      ..tilesSeen = {}
      ..tilesAnnounced = {}
      ..tilesOwned = {}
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
    appState.achOf('en')['quartet_wins'] = AchState(times: 1);
    await open(tester);
    await tap(tester, 'tiles-style-7');
    expect(appState.tileStyle, 0);
    final a = unlockAchievement(styleUnlocks[7]!)!;
    expect(find.text(a.description), findsOneWidget);
    await tap(tester, 'tiles-how-close');
    await tester.drag(
      find.byKey(const ValueKey('tiles-list')),
      const Offset(0, 5000),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'tiles-style-21');
    expect(appState.tileStyle, 21);
    expect(appState.tilesSeen, contains('s21'));
    // textures go on the plain style only
    await tester.drag(
      find.byKey(const ValueKey('tiles-list')),
      const Offset(0, 5000),
    );
    await tester.pumpAndSettle();
    await tap(tester, 'tiles-tab-textures');
    expect(find.byKey(const ValueKey('tiles-texture-none')), findsNothing);
    expect(find.text(tr.settingsTilesOnlyPlain), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the card raises the panel, and later collapses it for good', (
    tester,
  ) async {
    appState.achOf('en')['quartet_wins'] = AchState(times: 1);
    final earned = [achievementById('quartet_wins')!.atLevel(0)];
    Widget panel() => MaterialApp(
      home: Scaffold(
        body: ResizablePanel(
          header: const SizedBox(),
          child: tileUnlockSection(earned, play: false) ?? const SizedBox(),
        ),
      ),
    );
    double height() =>
        tester.getSize(find.byKey(const ValueKey('over-panel'))).height;
    await tester.pumpWidget(panel());
    await tester.pumpAndSettle();
    final tall = height();
    await tester.tap(find.byKey(const ValueKey('tiles-later')));
    await tester.pumpAndSettle();
    expect(height(), lessThan(tall));
    expect(find.text(tr.settingsTilesWaiting), findsOneWidget);
    // the game reopened: no card, and the tile still waits as new
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(panel());
    await tester.pumpAndSettle();
    expect(find.text(tr.settingsTilesNewStyle), findsNothing);
    expect(newTiles(play: false), contains('s21'));
  });

  test('what was earned before the cards waits, unannounced', () async {
    SharedPreferences.setMockInitialValues({'globalAchievements': '{}'});
    final state = AppState();
    await state.load();
    expect(state.tilesAnnounced, isEmpty);
    state.achOf('en')['quartet_wins'] = AchState(times: 1);
    state.restore(settings: {}, stats: Stats(), ach: {}, languages: null);
    expect(state.tilesAnnounced, contains('s21'));
    expect(state.tilesSeen, isEmpty);
  });

  testWidgets('the Play version asks for the purchase', (tester) async {
    await open(tester, play: true);
    await tap(tester, 'tiles-style-21');
    expect(appState.tileStyle, 0);
    expect(find.text(tr.settingsTilesBuyAtOnce), findsOneWidget);
    expect(find.byKey(const ValueKey('tiles-buy')), findsNothing);
  });

  testWidgets('after the purchase, all that opened is offered to take', (
    tester,
  ) async {
    appState
      ..supporter = true
      ..achOf('en')['quartet_wins'] = AchState(times: 1);
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    showTileReveal(tester.element(find.byType(Scaffold)));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tiles-take-tcotton')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tiles-take-s21')));
    await tester.pumpAndSettle();
    expect(appState.tileStyle, 21);
    expect(newTiles(play: true), isEmpty);
    await tester.pumpAndSettle(const Duration(seconds: 5));
  });

  testWidgets('a game that opens a tile offers it on the end panel', (
    tester,
  ) async {
    appState.achOf('en')['quartet_wins'] = AchState(times: 1);
    final earned = [achievementById('quartet_wins')!.atLevel(0)];
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: tileUnlockSection(earned, play: false))),
    );
    await tester.pumpAndSettle();
    expect(find.text(tr.settingsTilesNewStyle), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('tiles-use')));
    await tester.pumpAndSettle();
    expect(appState.tileStyle, 21);
    expect(find.text(tr.settingsTilesInUse), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a game recorded after its panel is up still shows the card', (
    tester,
  ) async {
    // a tile is under way, so the panel has a line before the record
    appState.achOf('en')['quartet_wins'] = AchState(times: 1);
    var earned = <Achievement>[];
    late StateSetter rebuild;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, set) {
              rebuild = set;
              return TileUnlockSection(earned, play: false);
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(tr.settingsTilesNewStyle), findsNothing);
    rebuild(() => earned = [achievementById('quartet_wins')!.atLevel(0)]);
    await tester.pumpAndSettle();
    expect(find.text(tr.settingsTilesNewStyle), findsOneWidget);
  });
}
