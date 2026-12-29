// Styles 11-19: every face and every step of a change paints. With
// TILES_OUT=<folder> in the environment it also writes pictures of them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/face.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/styles_b.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/view.dart';

const _marks = [Mark.absent, Mark.present, Mark.correct, null];

void main() {
  testWidgets('styles 11-19 paint every face and change', (tester) async {
    expect(
      [for (final s in stylesB) s.number],
      [for (var n = 11; n <= 19; n++) n],
    );
    await tester.runAsync(() async {
      await (FontLoader('JetBrainsMono')
            ..addFont(rootBundle.load('assets/fonts/JetBrainsMono-Bold.ttf')))
          .load();
      for (final s in stylesB) {
        for (var side = 0; side < 2; side++) {
          TileImages.instance.shader(s.material!, side);
          TileImages.instance.shader('brushed', side);
        }
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    tester.view
      ..physicalSize = const Size(1200, 1400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final out = Platform.environment['TILES_OUT'];
    final key = GlobalKey();

    Future<void> show(Brightness b, List<Widget> rows, String name) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(b),
          debugShowCheckedModeBanner: false,
          home: Builder(
            builder: (context) => Align(
              alignment: Alignment.topLeft,
              child: RepaintBoundary(
                key: key,
                child: Material(
                  color: Theme.of(context).colorScheme.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: rows,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));
      expect(tester.takeException(), isNull);
      if (out == null) return;
      await tester.runAsync(() async {
        final box = key.currentContext!.findRenderObject()!;
        final image = await (box as RenderRepaintBoundary).toImage(
          pixelRatio: 2,
        );
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    Widget tile(int k, Mark? mark) => Padding(
      padding: const EdgeInsets.all(5),
      child: StyledTile(
        look: TileLook(stylesB[k], noTexture, tileFonts[defaultTileFont]!),
        mark: mark,
        letter: 'tile'[_marks.indexOf(mark)],
        size: 64,
      ),
    );

    for (final b in Brightness.values) {
      await show(b, [
        for (var k = 0; k < stylesB.length; k++)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [for (final m in _marks) tile(k, m)],
          ),
      ], 'rest_${b.name}');
    }
    for (final (from, to) in const [
      (null, Mark.correct),
      (Mark.correct, null),
      (Mark.present, Mark.absent),
    ]) {
      for (final quick in [false, true]) {
        await show(Brightness.dark, [
          for (var k = 0; k < stylesB.length; k++)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final t in const [0.0, .2, .4, .55, .7, .8, .9, .99])
                  TileScope(
                    from: from,
                    to: to,
                    t: t,
                    quick: quick,
                    seed: 7,
                    child: tile(k, to),
                  ),
              ],
            ),
        ], 'change_${from?.name}_${to?.name}${quick ? '_q' : ''}');
      }
    }
    // a paint that fails is only logged by the painter: ask the styles directly
    final palette = TilePalette.of(key.currentContext!);
    for (final s in stylesB) {
      for (final m in _marks) {
        for (final after in [0.0, .3, .7, 1.0]) {
          final recorder = ui.PictureRecorder();
          final t = TileCanvas(
            Canvas(recorder),
            TileFace(
              palette: palette,
              mark: m,
              size: 48,
              seed: 12345,
              after: after,
              busy: s.busy,
            ),
            material: s.material,
          );
          m == null ? s.paintBlank(t) : s.paint(t);
          recorder.endRecording().dispose();
        }
      }
    }
  });
}
