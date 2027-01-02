// What a quartet's reveal draws at each frame with its tiles full size: each
// style's own gesture moves images of the tile's pieces, all of a tile in one
// call, instead of drawing each piece stroke by stroke.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/reveal.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';
import 'support/scene_cost.dart';

/// The most paths one frame of the reveal may draw in a style, and what it drew
/// stroke by stroke. Those of the last lines draw what is new in every frame:
/// light on the facets, the strokes that scratch the foil off.
const limits = <String, int>{
  'bandhani': 10, // 800
  'kantha stitch': 20, // 270
  'athangudi': 10, // 272
  'kolam': 20, // 666
  'riso halftone': 10, // 674
  'origami': 10, // 422
  'chatai weave': 30, // 450
  'contour map': 30, // 128
  'punched ticket': 10, // 360
  'mosaic': 10, // 559
  'flower': 10, // 673
  'honey hexagon': 25, // 306
  'cut gems': 100, // 108
  'scratch card': 105, // 107
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);
  setUp(() {
    StillTiles.instance.reset();
    StillTiles.images = true;
    Flips.instant = false;
  });
  tearDown(() {
    StillTiles.images = false;
    Flips.instant = true;
  });

  final boards = find.byKey(const ValueKey('boards-scroll'));

  for (final (name, limit, density) in [
    for (final MapEntry(:key, :value) in limits.entries) (key, value, 2.625),
    // the sharpest screens: the sheets of twenty tiles take the most there, and
    // none may be let go before its tile has turned
    ('flower', 10, 3.5),
    ('origami', 10, 3.5),
  ]) {
    final style = tileStyleNames.indexOf(name);
    testWidgets('a full-size reveal of quartet in $name at $density', (
      t,
    ) async {
      t.view.physicalSize = const Size(412, 892) * density;
      t.view.devicePixelRatio = density;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await appState.load();
      for (final u in [...styleUnlocks.values, ...textureUnlocks.values]) {
        appState.achOf('en')[u.$1] = AchState(times: 99);
      }
      appState.setup(lang: 'en', length: 5, tries: 9, mode: GameMode.quartet);
      appState.squishModes.clear();
      appState.tileStyle = style;
      addTearDown(() => appState.tileStyle = 0);
      final bank = (await t.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark),
          home: MultiGamePage(
            bank: bank,
            practice: true,
            daily: DailyMulti('2026-01-02', GameMode.quartet, const [
              'crane',
              'bulky',
              'fight',
              'pouch',
            ]),
            clock: () => Duration.zero,
          ),
        ),
      );
      Future<void> type(String word) async {
        for (final ch in word.split('')) {
          await t.sendKeyEvent(
            LogicalKeyboardKey(ch.codeUnitAt(0)),
            character: ch,
          );
          await mostOf(t, 2);
        }
      }

      await type('stare');
      await t.runAsync(() => TileImages.instance.settled);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await mostOf(t, 60);
      await type('moist');
      await mostOf(t, 30);

      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      final most = await mostOf(t, 34, boards);
      expect(most.paths, lessThanOrEqualTo(limit), reason: '$most');
      expect(StillTiles.instance.bytes, lessThanOrEqualTo(StillTiles.most));
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }

  // its first tile turns the moment it is there: nothing was ready before
  for (final name in ['origami', 'riso halftone', 'bandhani', 'flower']) {
    testWidgets('the row that shows a new style plays cheaply: $name', (
      t,
    ) async {
      final style = tileStyles[tileStyleNames.indexOf(name)];
      final theme = buildTheme(Brightness.dark);
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: PlayRow(
              look: TileLook(style, noTexture, tileFonts[defaultTileFont]!),
              auto: true,
            ),
          ),
        ),
      );
      final row = find.byType(PlayRow);
      // (the images of the first tile come as it starts)
      await mostOf(t, 10, row);
      final first = await mostOf(t, 40, row);
      expect(first.paths, lessThanOrEqualTo(6), reason: '$first');
      await t.tap(row);
      await t.pump();
      final again = await mostOf(t, 40, row);
      expect(again.paths, lessThanOrEqualTo(3), reason: '$again');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }
}
