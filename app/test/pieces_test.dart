// The pieces of a moving tile laid out from their sheet (see pieces.dart) are
// what they were drawn live, for every style, at every moment of its gesture.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/face.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/view.dart';

import 'support/fonts.dart';

const _side = 62.0, _dpr = 2.625;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);
  setUp(() {
    StillTiles.instance.reset();
    StillTiles.images = true;
  });
  tearDown(() {
    StillTiles.instance.reset();
    StillTiles.images = false;
  });

  final theme = buildTheme(Brightness.dark);

  Future<TilePalette> paletteOf(
    WidgetTester t,
    Brightness b,
    ColourVision vision,
  ) async {
    late TilePalette palette;
    await t.pumpWidget(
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
    return palette;
  }

  Future<Uint8List> shot(
    TilePalette palette,
    void Function(Canvas canvas) draw,
  ) async {
    final recorder = ui.PictureRecorder();
    draw(
      Canvas(recorder)
        ..drawColor(palette.bg, BlendMode.src)
        ..scale(_dpr)
        ..translate(16.1, 16.3),
    );
    final picture = recorder.endRecording();
    final side = ((_side + 32) * _dpr).round();
    final image = await picture.toImage(side, side);
    final data = await image.toByteData();
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  /// How far [a] and [b] are apart, of 255: on the whole tile, and in the worst
  /// square of 8 by 8 pixels (something that is missing, or elsewhere).
  (double, double) apart(Uint8List a, Uint8List b) {
    final side = ((_side + 32) * _dpr).round();
    var all = 0.0, worst = 0.0;
    for (var y = 0; y + 8 <= side; y += 8) {
      for (var x = 0; x + 8 <= side; x += 8) {
        var sum = 0;
        for (var j = 0; j < 64; j++) {
          final at = ((y + j ~/ 8) * side + x + j % 8) * 4;
          for (var k = 0; k < 3; k++) {
            sum += (a[at + k] - b[at + k]).abs();
          }
        }
        all += sum;
        if (sum / 192 > worst) worst = sum / 192;
      }
    }
    return (all / (_side * _side * _dpr * _dpr * 3), worst);
  }

  Future<Still> made(WidgetTester t, Still s) async {
    for (var i = 0; i < 60 && !s.isImage; i++) {
      StillTiles.instance.soon(s);
      await t.pump(const Duration(milliseconds: 16));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 1)),
      );
    }
    return s;
  }

  /// A tile in the middle of its change of colour, as it is on the screen.
  Future<Uint8List> changing(WidgetTester t, TileLook look, double at) async {
    final key = GlobalKey();
    await t.pumpWidget(
      MaterialApp(
        theme: theme,
        home: Center(
          child: RepaintBoundary(
            key: key,
            child: SizedBox.square(
              dimension: _side + 32,
              child: Center(
                child: TileScope(
                  from: Mark.absent,
                  to: Mark.correct,
                  t: at,
                  quick: false,
                  child: StyledTile(
                    look: look,
                    mark: Mark.correct,
                    letter: 'a',
                    size: _side,
                    seed: 77,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 16));
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      // (painted again, with what is ready by now)
      void again(RenderObject r) {
        r.markNeedsPaint();
        r.visitChildren(again);
      }

      again(key.currentContext!.findRenderObject()!);
    }
    await t.pump();
    final boundary =
        key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    return (await t.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: _dpr);
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }))!;
  }

  testWidgets('the flaps of origami from a sheet are what was drawn live', (
    t,
  ) async {
    final origami = tileStyles[tileStyleNames.indexOf('origami')]!;
    final look = TileLook(origami, noTexture, tileLook.font);
    for (final at in [0.0, .15, .4, .6, .85, 1.0]) {
      StillTiles.instance.reset();
      StillTiles.images = false;
      final live = await changing(t, look, at);
      StillTiles.instance.reset();
      StillTiles.images = true;
      final kept = await changing(t, look, at);
      expect(StillTiles.instance.bytes, greaterThan(0), reason: '$at');
      final (mean, worst) = apart(live, kept);
      expect(mean, lessThan(6), reason: '$at');
      expect(worst, lessThan(22), reason: '$at');
    }
  });

  testWidgets('a sheet that failed leaves the tile drawn live', (t) async {
    final palette = await paletteOf(t, Brightness.dark, ColourVision.off);
    final bandhani = tileStyles[tileStyleNames.indexOf('bandhani')]!;
    final look = TileLook(bandhani, noTexture, tileLook.font);
    final face = TileFace(
      palette: palette,
      mark: Mark.correct,
      size: _side,
      seed: TileFace.seedFor(77, Mark.correct),
      after: .6,
      busy: bandhani.busy,
    );
    final sheet = StillTiles.instance.sheet(
      'broken',
      _side,
      _dpr,
      (canvas) => throw StateError('no'),
    );
    await made(t, sheet);
    expect(sheet.isImage, isFalse);
    Future<Uint8List> moving(Still? pieces) async => (await t.runAsync(
      () => shot(
        palette,
        (c) => TileBodyPainter(
          look,
          face,
          part: TilePart.moving,
          pieces: pieces,
        ).paint(c, const Size.square(_side)),
      ),
    ))!;
    expect(await moving(sheet), await moving(null));
    expect(t.takeException(), isNull);
  });

  testWidgets('the pieces from a sheet are what was drawn live', (t) async {
    const box = Size.square(_side);
    final off = <String>[];
    for (final (b, vision) in [
      (Brightness.dark, ColourVision.off),
      (Brightness.light, ColourVision.deuteranopia),
    ]) {
      final palette = await paletteOf(t, b, vision);
      for (final style in tileStyles.values) {
        final look = TileLook(style, noTexture, tileLook.font);
        // (each place is another cut of the style)
        for (final place in [3, 77, 9001]) {
          for (final mark in Mark.values) {
            final quick = place == 77;
            TileFace at(double after) => TileFace(
              palette: palette,
              mark: mark,
              size: _side,
              seed: TileFace.seedFor(place, mark),
              after: after,
              quick: quick,
              busy: style.busy,
            );
            await t.runAsync(() async {
              await shot(
                palette,
                (c) => TileBodyPainter(look, at(1)).paint(c, box),
              );
              await TileImages.instance.settled;
            });
            var moves = false;
            await t.runAsync(
              () => shot(
                palette,
                (c) => moves = TileBodyPainter(
                  look,
                  at(1),
                  part: TilePart.still,
                ).draw(c, box),
              ),
            );
            if (!moves) continue;
            final sheet = StillTiles.instance.sheet(
              ('test', b, style.number, place, mark),
              _side,
              _dpr,
              (canvas) => TileBodyPainter.paintPieces(look, at(1), canvas),
            );
            await made(t, sheet);
            for (final after in [.1, .35, .6, .85, .97]) {
              final (live, kept) = (await t.runAsync(
                () async => (
                  await shot(
                    palette,
                    (c) => TileBodyPainter(
                      look,
                      at(after),
                      part: TilePart.moving,
                    ).paint(c, box),
                  ),
                  await shot(
                    palette,
                    (c) => TileBodyPainter(
                      look,
                      at(after),
                      part: TilePart.moving,
                      pieces: sheet,
                    ).paint(c, box),
                  ),
                ),
              ))!;
              final (mean, worst) = apart(live, kept);
              if (!sheet.isImage || mean > 6 || worst > 22) {
                off.add(
                  '${style.name} ${mark.name} $place $after: '
                  '${mean.toStringAsFixed(2)} ${worst.toStringAsFixed(1)}'
                  '${sheet.isImage ? '' : ' (no image)'}',
                );
              }
            }
          }
        }
        StillTiles.instance.reset();
      }
    }
    expect(off, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
