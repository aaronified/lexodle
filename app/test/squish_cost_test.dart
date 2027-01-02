// What a quartet's reveal draws at each frame while its rows are strips: the
// faces do not change as they turn, open and close, so they are images by then
// and the graphics chip only moves them.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/face.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:lexodle/tiles/view.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

const _dpr = 2.625;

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

  /// Frames, and the real time an image takes to come.
  Future<void> frames(WidgetTester t, int n) async {
    for (var i = 0; i < n; i++) {
      await t.pump(const Duration(milliseconds: 16));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
    }
  }

  /// The paths drawn one by one on the boards in this frame, and the pictures
  /// of strokes (a tile that is not an image yet).
  int strokes() {
    var n = 0;
    expect(
      find.byKey(const ValueKey('boards-scroll')),
      paints..everything((method, _) {
        if (method == #drawPath || method == #drawPicture) n++;
        return true;
      }),
    );
    return n;
  }

  // (before the faces were kept: origami 2040 in all and 128 in a frame, the
  // mosaic 25592 and 1600, wool 52920 and 3308)
  for (final (name, style, texture) in [
    ('origami', 11, noTexture),
    ('mosaic', 20, noTexture),
    ('wool', 0, 'wool'),
  ]) {
    testWidgets('a reveal of quartet in $name draws no face at each frame', (
      t,
    ) async {
      t.view.physicalSize = const Size(1080, 2340);
      t.view.devicePixelRatio = _dpr;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await appState.load();
      for (final u in [...styleUnlocks.values, ...textureUnlocks.values]) {
        appState.achOf('en')[u.$1] = AchState(times: 99);
      }
      appState.setup(lang: 'en', length: 5, tries: 9, mode: GameMode.quartet);
      expect(appState.squishIn(GameMode.quartet), isTrue);
      appState.tileStyle = style;
      appState.tileTexture = texture;
      addTearDown(() {
        appState.tileStyle = 0;
        appState.tileTexture = noTexture;
      });
      expect(tileLook.bare, isFalse);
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
          await frames(t, 2);
        }
      }

      await type('stare');
      await t.runAsync(() => TileImages.instance.settled);
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await frames(t, 60);
      await type('moist');
      await frames(t, 30);
      expect(strokes(), 0);

      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      var all = 0, most = 0;
      for (var i = 0; i < 34; i++) {
        await t.pump(const Duration(milliseconds: 16));
        // (before the images asked for in this frame come)
        final n = strokes();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 2)),
        );
        all += n;
        if (n > most) most = n;
      }
      debugPrint('$name: $all in all, $most in a frame');
      // (the line and the glow of each board's cursor as its row opens)
      expect(most, lessThanOrEqualTo(4 * 4));
      expect(all, lessThan(250));
      expect(strokes(), 0);

      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('a tile that is an image is not drawn again to be ready', (
    t,
  ) async {
    await t.pumpWidget(const SizedBox());
    var drawn = 0;
    final still = StillTiles.instance.of('ready', const Size(20, 20), 1, (c) {
      drawn++;
      c.drawRect(const Rect.fromLTWH(0, 0, 20, 20), Paint());
    });
    StillTiles.instance.soon(still);
    await frames(t, 4);
    expect(still.isImage, isTrue);
    StillTiles.instance.soon(still);
    await frames(t, 4);
    expect(drawn, 1);
  });

  testWidgets('the image of a tile in a row that opens is what its strokes '
      'were', (t) async {
    t.view.physicalSize = const Size(200, 200);
    t.view.devicePixelRatio = _dpr;
    addTearDown(t.view.reset);
    late TilePalette palette;
    await t.pumpWidget(
      Theme(
        data: buildTheme(Brightness.dark),
        child: Builder(
          builder: (c) {
            palette = TilePalette.of(c);
            return const SizedBox();
          },
        ),
      ),
    );
    const side = 34.2;
    final key = GlobalKey();
    final off = <String>[];
    for (final s in tileStyles.values) {
      final look = TileLook(s, noTexture, tileFonts[defaultTileFont]!);
      for (final mark in [null, Mark.present]) {
        final painter = TileBodyPainter(
          look,
          TileFace(
            palette: palette,
            mark: mark,
            size: side,
            seed: 1234,
            busy: s.busy,
          ),
        );
        const box = Size.square(side);
        final still = StillTiles.instance.of(
          (s.name, mark),
          box,
          _dpr,
          (canvas) => painter.paint(canvas, box),
        );
        Future<Uint8List> pixels(Still? still) async {
          await t.pumpWidget(
            RepaintBoundary(
              key: key,
              child: ColoredBox(
                color: palette.bg,
                child: Stack(
                  textDirection: TextDirection.ltr,
                  children: [
                    Positioned(
                      left: 15.1,
                      top: 15.3,
                      width: side,
                      height: 24,
                      child: StillBox(
                        painter: painter,
                        still: still,
                        stretches: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
          await t.runAsync(() => TileImages.instance.settled);
          await t.pump();
          for (var i = 0; i < 40 && still?.isImage == false; i++) {
            await frames(t, 1);
          }
          key.currentContext!.findRenderObject()!.markNeedsPaint();
          t.renderObject(find.byType(StillBox)).markNeedsPaint();
          await t.pump();
          return (await t.runAsync(() async {
            final image =
                await (key.currentContext!.findRenderObject()!
                        as RenderRepaintBoundary)
                    .toImage(pixelRatio: _dpr);
            final data = (await image.toByteData())!;
            image.dispose();
            return data.buffer.asUint8List();
          }))!;
        }

        final drawn = await pixels(null), kept = await pixels(still);
        expect(still.isImage, isTrue, reason: s.name);
        var sum = 0;
        for (var i = 0; i < drawn.length; i++) {
          sum += (drawn[i] - kept[i]).abs();
        }
        final mean = sum / (side * 24 * _dpr * _dpr * 3);
        // (of 255: a line between two pixels falls a little the other way)
        if (mean > 3) off.add('${s.name} $mark: $mean');
      }
    }
    expect(off, isEmpty);
  });
}
