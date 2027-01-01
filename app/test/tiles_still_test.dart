// A finished tile costs nothing: it is one image, a scroll or the clock paints
// none again, a letter typed builds no row but the typed ones, and what the
// images take has its limit.
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/contour.dart';
import 'package:lexodle/tiles/face.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/strips.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:lexodle/tiles/view.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

const _dpr = 2.625;

final _looks = {
  for (final s in tileStyles.values)
    s.name: TileLook(s, noTexture, tileFonts[defaultTileFont]!),
  for (final x in tileTextureNames.skip(1))
    x: TileLook(null, x, tileFonts[defaultTileFont]!),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);
  final most = StillTiles.most, spare = StillTiles.spare;
  setUp(() {
    StillTiles.instance.reset();
    StillTiles.images = true;
  });
  tearDown(() {
    StillTiles.images = false;
    StillTiles.most = most;
    StillTiles.spare = spare;
    Flips.instant = true;
  });

  /// Lets the tiles on screen become images, which comes in real time.
  Future<void> keep(WidgetTester tester) async {
    await tester.runAsync(() => TileImages.instance.settled);
    await tester.pump();
    var last = -1;
    for (var i = 0; i < 200 && last != StillTiles.instance.bytes; i++) {
      last = StillTiles.instance.bytes;
      for (var k = 0; k < 4; k++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
  }

  testWidgets('the image of a tile is what its strokes were', (tester) async {
    tester.view.physicalSize = const Size(200, 200);
    tester.view.devicePixelRatio = _dpr;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    final off = <String>[];
    for (final (b, vision) in [
      (Brightness.dark, ColourVision.off),
      (Brightness.light, ColourVision.deuteranopia),
    ]) {
      late TilePalette palette;
      await tester.pumpWidget(
        Theme(
          data: buildTheme(b, vision: vision),
          child: Builder(
            builder: (c) {
              palette = TilePalette.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      for (final MapEntry(key: name, value: look) in _looks.entries) {
        for (final mark in [...Mark.values, null]) {
          for (final strip in [false, true]) {
            const side = 34.2;
            final face = TileFace(
              palette: palette,
              mark: mark,
              size: side,
              seed: 1234 + (mark?.index ?? 9),
              busy: look.style?.busy ?? false,
            );
            final painter = strip
                ? StripPainter(look, face)
                : TileBodyPainter(look, face);
            final box = Size(side, strip ? MarkTile.squishedHeight : side);
            final still = StillTiles.instance.of(
              (name, mark, strip, b),
              box,
              _dpr,
              (canvas) => painter.paint(canvas, box),
            );
            Future<ByteData> pixels(Still? still) async {
              await tester.pumpWidget(
                RepaintBoundary(
                  key: key,
                  child: ColoredBox(
                    color: palette.bg,
                    child: Stack(
                      textDirection: TextDirection.ltr,
                      children: [
                        Positioned(
                          // between two pixels, as most tiles are
                          left: 15.1,
                          top: 15.3,
                          width: box.width,
                          height: box.height,
                          child: StillBox(painter: painter, still: still),
                        ),
                      ],
                    ),
                  ),
                ),
              );
              await tester.runAsync(() => TileImages.instance.settled);
              await tester.pump();
              for (var i = 0; i < 40 && still?.isImage == false; i++) {
                await tester.runAsync(
                  () => Future<void>.delayed(const Duration(milliseconds: 1)),
                );
                await tester.pump();
              }
              await tester.pump();
              return (await tester.runAsync(() async {
                final image =
                    await (key.currentContext!.findRenderObject()!
                            as RenderRepaintBoundary)
                        .toImage(pixelRatio: _dpr);
                final data = await image.toByteData();
                image.dispose();
                return data!;
              }))!;
            }

            final strokes = await pixels(null), kept = await pixels(still);
            expect(still.isImage, isTrue, reason: name);
            var sum = 0, far = 0;
            for (var i = 0; i < strokes.lengthInBytes; i++) {
              final d = (strokes.getUint8(i) - kept.getUint8(i)).abs();
              sum += d;
              if (d > 40) far++;
            }
            final n = box.width * box.height * _dpr * _dpr * 3;
            // (a few pixels of an edge may fall the other way)
            if (sum / n > .4 || far / n > .004) {
              off.add('$name $mark strip $strip ${b.name}: ${sum / n}, $far');
            }
          }
        }
      }
    }
    expect(off, isEmpty);
  });

  Future<void> open(WidgetTester tester, GameMode mode, int style) async {
    tester.view.physicalSize = const Size(412, 860) * _dpr;
    tester.view.devicePixelRatio = _dpr;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    for (final u in styleUnlocks.values) {
      appState.achOf('en')[u.$1] = AchState(times: 99);
    }
    appState.setup(lang: 'en', length: 5, tries: 9, mode: mode);
    // (every row a full tile: the most there can be)
    appState.squishModes.remove(mode);
    appState.tileStyle = style;
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: MultiGamePage(
          bank: bank,
          // (draws none of the words played here, before 2027-01-05 or after)
          random: Random(3),
          clock: () => Duration(
            milliseconds: tester.binding.clock.now().millisecondsSinceEpoch,
          ),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();
  }

  int triesOf(WidgetTester tester) =>
      (tester.state(find.byType(MultiGamePage)) as dynamic).tries as int;

  Future<void> type(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump(const Duration(milliseconds: 300));
    }
  }

  Future<void> play(WidgetTester tester, String word) async {
    await type(tester, word);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// What is painted while [body] runs: every render object, by its type.
  Future<Map<Type, int>> painted(Future<void> Function() body) async {
    final by = <Type, int>{};
    debugOnProfilePaint = (o) =>
        by[o.runtimeType] = (by[o.runtimeType] ?? 0) + 1;
    try {
      await body();
    } finally {
      debugOnProfilePaint = null;
    }
    return by;
  }

  for (final mode in [GameMode.quartet, GameMode.relay]) {
    testWidgets('a scroll of the ${mode.name} boards paints no tile, nor does '
        'the clock', (tester) async {
      Flips.instant = false;
      await open(tester, mode, 20);
      await play(tester, 'crane');
      await play(tester, 'moist');
      await keep(tester);
      final all = tester.renderObjectList<RenderStill>(find.byType(StillBox));
      // (and the line and the glow of each board's cursor)
      final edges = find.byType(EdgeBox).evaluate().length;
      expect(edges, lessThanOrEqualTo(4 * 2));
      expect(all.length, 4 * triesOf(tester) * 5 + edges);
      expect(StillTiles.instance.bytes, greaterThan(0));
      // a flip that is over leaves nothing running
      expect(tester.binding.transientCallbackCount, 0);

      final boards = find.byKey(const ValueKey('boards-scroll'));
      final finger = await tester.startGesture(
        tester.getTopLeft(boards) + const Offset(200, 300),
      );
      await finger.moveBy(const Offset(0, -30));
      await tester.pump(const Duration(milliseconds: 16));
      final at = tester.state<ScrollableState>(
        find.descendant(of: boards, matching: find.byType(Scrollable)).first,
      );
      final from = at.position.pixels;
      final scroll = await painted(() async {
        for (var i = 0; i < 20; i++) {
          await finger.moveBy(const Offset(0, -7.3));
          await tester.pump(const Duration(milliseconds: 16));
        }
      });
      expect(at.position.pixels, greaterThan(from + 100));
      expect(scroll[RenderStill], isNull);
      expect(scroll[RenderOnPixel], 20, reason: 'the boards as one');
      await finger.up();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 100));

      final tick = await painted(() => tester.pump(const Duration(seconds: 1)));
      expect(tick, isNotEmpty, reason: 'the clock shows its second');
      expect(tick[RenderStill], isNull);
      expect(tick[RenderOnPixel], isNull);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 40));
    });
  }

  testWidgets('a letter typed builds the rows typed in and no other', (
    tester,
  ) async {
    Flips.instant = false;
    await open(tester, GameMode.quartet, 20);
    await play(tester, 'crane');
    var tiles = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      if (e.widget is MarkTile) tiles++;
    };
    addTearDown(() => debugOnRebuildDirtyWidget = null);
    await type(tester, 's');
    expect(tiles, inInclusiveRange(1, 4 * 5));
    // the row that turns over, and the one that is typed in next: at each of
    // its frames at the most, the rows at rest never
    await type(tester, 'tomp');
    final rest = <Element>{
      for (final e in find.byType(MarkTile).evaluate())
        if ((e.widget as MarkTile).mark != null) e,
    };
    expect(rest.length, 4 * 5);
    tiles = 0;
    debugOnRebuildDirtyWidget = (e, _) {
      if (rest.contains(e)) tiles++;
    };
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tiles, 0);
    debugOnRebuildDirtyWidget = null;
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('the rows kept follow the look, the theme and a new game', (
    tester,
  ) async {
    await open(tester, GameMode.quartet, 20);
    await play(tester, 'crane');
    Set<Object?> styles() => {
      for (final w in tester.widgetList<StyledTile>(find.byType(StyledTile)))
        w.look.style?.number,
    };
    expect(styles(), {20});
    appState.setTileStyle(22);
    await tester.pump();
    expect(styles(), {22});
    appState.setTileStyle(0);
    await tester.pump();
    expect(find.byType(StyledTile), findsNothing);
    appState.setTileStyle(20);
    await tester.pump();
    expect(styles(), {20});
    appState.squishModes.add(GameMode.quartet);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyS, character: 's');
    await tester.pumpAndSettle();
    expect(
      find.byType(StyledStrip),
      findsNWidgets(4 * (triesOf(tester) - 1) * 5),
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('the images keep to their limit and are let go', (tester) async {
    final tiles = StillTiles.instance;
    // room for a few only: the others stay strokes, and nothing goes in rounds
    StillTiles.most = 400 << 10;
    await open(tester, GameMode.quartet, 20);
    await play(tester, 'crane');
    await keep(tester);
    expect(tiles.bytes, inInclusiveRange(200 << 10, StillTiles.most));
    expect(tester.binding.hasScheduledFrame, isFalse);
    tiles.reset();
    StillTiles.most = most;
    await tester.pumpWidget(const SizedBox());
    await open(tester, GameMode.quartet, 20);
    await keep(tester);
    // every tile of a full quartet
    expect(tiles.bytes, inInclusiveRange(4 << 20, StillTiles.most));
    StillTiles.spare = 1 << 20;
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
    expect(tiles.bytes, lessThanOrEqualTo(1 << 20));
    tester.binding.handleMemoryPressure();
    expect(tiles.bytes, 0);
    expect(tiles.length, 0);
    await tester.pump(const Duration(seconds: 40));
  });

  testWidgets('a material that comes late is drawn when it comes', (
    tester,
  ) async {
    // the tile is not kept as an image before it has all it needs
    final box = GlobalKey();
    ui.Shader? got;
    final still = StillTiles.instance.of('late', const Size(20, 20), 1, (c) {
      got = TileImages.instance.shader('no such material', 0, 1);
    });
    Widget page() => Center(
      child: SizedBox.square(
        dimension: 20,
        child: StillBox(
          key: box,
          painter: StripPainter(
            _looks['wool']!,
            TileFace(palette: _palette, mark: Mark.correct, size: 20, seed: 1),
          ),
          still: still,
        ),
      ),
    );
    await tester.pumpWidget(page());
    await keep(tester);
    expect(got, isNull);
    expect(still.isImage, isFalse);
  });
}

final _palette = TilePalette(
  dark: true,
  cb: false,
  hc: false,
  bg: Colors.black,
  tx: Colors.white,
  faint: Colors.grey,
  pk: Colors.pink,
  scheme: buildTheme(Brightness.dark).colorScheme,
);
