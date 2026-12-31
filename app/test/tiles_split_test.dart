// A moving tile is drawn in two: what stays put, made ready ahead, and what
// moves (see SplitCanvas). The two together are the whole, and a face in
// mid-move is never kept as the face at rest.

import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/face.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/view.dart';

import 'support/fonts.dart';

final _looks = [
  for (final s in tileStyles.values) TileLook(s, noTexture, tileLook.font),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);
  setUp(StillTiles.instance.reset);
  tearDown(StillTiles.instance.reset);

  Future<TilePalette> paletteOf(
    WidgetTester tester,
    Brightness b,
    ColourVision vision,
  ) async {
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
    return palette;
  }

  Future<Uint8List> shot(void Function(Canvas canvas) draw) async {
    final recorder = ui.PictureRecorder();
    draw(
      Canvas(recorder)
        ..translate(16, 16)
        ..scale(2),
    );
    final picture = recorder.endRecording();
    final image = await picture.toImage(160, 160);
    final data = await image.toByteData();
    image.dispose();
    picture.dispose();
    return data!.buffer.asUint8List();
  }

  testWidgets('the two parts of a moving face are the whole, for every style', (
    tester,
  ) async {
    const box = Size.square(64);
    final off = <String>[];
    for (final (b, vision) in [
      (Brightness.dark, ColourVision.off),
      (Brightness.light, ColourVision.deuteranopia),
    ]) {
      final palette = await paletteOf(tester, b, vision);
      await tester.runAsync(() async {
        // the materials, asked for once and waited for
        for (final look in _looks) {
          await shot(
            (c) => TileBodyPainter(
              look,
              TileFace(palette: palette, mark: Mark.correct, size: 64, seed: 1),
            ).paint(c, box),
          );
        }
        await TileImages.instance.settled;
        for (final look in _looks) {
          for (final mark in Mark.values) {
            for (final quick in [false, true]) {
              TileFace at(double after) => TileFace(
                palette: palette,
                mark: mark,
                size: 64,
                seed: 1234 + mark.index,
                after: after,
                quick: quick,
                busy: look.style!.busy,
              );
              for (final after in [0.0, .2, .45, .7, .9]) {
                final whole = await shot(
                  (c) => TileBodyPainter(look, at(after)).paint(c, box),
                );
                var moves = false;
                final two = await shot((c) {
                  // what stays put is drawn once, at another moment
                  moves = TileBodyPainter(
                    look,
                    at(1),
                    part: TilePart.still,
                  ).draw(c, box);
                  if (!moves) {
                    return;
                  }
                  TileBodyPainter(
                    look,
                    at(after),
                    part: TilePart.moving,
                  ).draw(c, box);
                });
                var far = 0;
                for (var i = 0; i < whole.length; i++) {
                  if ((whole[i] - two[i]).abs() > 2) far++;
                }
                if (far > 0) {
                  off.add('${look.style!.name} ${mark.name} $after $far');
                }
              }
            }
          }
        }
      });
    }
    expect(off, isEmpty);
  });

  testWidgets('a face in mid-move is not kept as the face at rest', (
    tester,
  ) async {
    final off = <String>[];
    for (final look in _looks) {
      final key = GlobalKey();
      Future<Uint8List> show(double t) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark),
            home: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox.square(
                  dimension: 64,
                  child: TileScope(
                    from: null,
                    to: Mark.correct,
                    t: t,
                    quick: false,
                    child: StyledTile(
                      look: look,
                      mark: Mark.correct,
                      letter: 'a',
                      size: 64,
                      seed: 7,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        final boundary =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        return (await tester.runAsync(() async {
          await TileImages.instance.settled;
          final image = await boundary.toImage(pixelRatio: 2);
          final data = await image.toByteData();
          image.dispose();
          return data!.buffer.asUint8List();
        }))!;
      }

      StillTiles.instance.reset();
      await show(1);
      final rest = await show(1);
      StillTiles.instance.reset();
      // taken up in mid-move, with nothing made ready
      await show(.75);
      await show(1);
      if (!listEquals(await show(1), rest)) off.add(look.style!.name);
    }
    expect(off, isEmpty);
  });
}
