import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/style.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/styles_a.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/tiles/view.dart';

const _out = String.fromEnvironment('OUT');

void main() {
  TileLook look(int n) =>
      TileLook(tileStyles[n], noTexture, tileFonts[defaultTileFont]!);

  Widget row(int n, double size, {Mark? from, double? at, bool off = false}) =>
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (j, m) in [
            Mark.correct,
            Mark.present,
            Mark.absent,
            null,
          ].indexed)
            Padding(
              padding: const EdgeInsets.all(8),
              child: at == null
                  ? StyledTile(
                      look: look(n),
                      mark: m,
                      letter: 'tile'[j],
                      size: size,
                    )
                  : TileScope(
                      from: from,
                      to: off ? null : m,
                      t: at,
                      quick: false,
                      child: StyledTile(
                        seed: j,
                        look: look(n),
                        mark: off ? null : m,
                        letter: 'tile'[j],
                        size: size,
                      ),
                    ),
            ),
        ],
      );

  testWidgets('styles 01-10 paint every face without failing', (tester) async {
    // (the tile's painter logs a failure and draws flat, so call the styles)
    late BuildContext context;
    for (final b in Brightness.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(b),
          home: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      final palette = TilePalette.of(context);
      for (final style in stylesA) {
        for (final mark in [...Mark.values, null]) {
          for (final after in [0.0, .3, .7, 1.0]) {
            final recorder = ui.PictureRecorder();
            final t = TileCanvas(
              Canvas(recorder),
              TileFace(
                palette: palette,
                mark: mark,
                size: 44,
                seed: 7,
                after: after,
                busy: style.busy,
              ),
              material: style.material,
            );
            mark == null ? style.paintBlank(t) : style.paint(t);
            recorder.endRecording().dispose();
          }
        }
      }
    }
  });

  testWidgets('styles 01-10 draw at rest and in change', (tester) async {
    tester.view.physicalSize = const Size(900, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    expect(stylesA.map((s) => s.number), [for (var i = 1; i <= 10; i++) i]);
    await tester.runAsync(() async {
      final font = FontLoader('JetBrainsMono');
      for (final f in ['Regular', 'Bold']) {
        font.addFont(rootBundle.load('assets/fonts/JetBrainsMono-$f.ttf'));
      }
      if (_out.isNotEmpty) await font.load();
      for (final s in stylesA) {
        for (final m in [s.material!, 'glass']) {
          TileImages.instance.shader(m, 0, 7);
          TileImages.instance.shader(m, 1, 7);
        }
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    });

    Future<void> shot(String name, ThemeData theme, List<Widget> rows) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: theme,
          home: Center(
            child: RepaintBoundary(
              key: key,
              child: Material(
                color: theme.colorScheme.surface,
                child: Column(mainAxisSize: MainAxisSize.min, children: rows),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      if (_out.isEmpty) return;
      await tester.runAsync(() async {
        final box =
            key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        final image = await box.toImage();
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('$_out/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }

    for (final (name, b) in [
      ('dark', Brightness.dark),
      ('light', Brightness.light),
    ]) {
      final theme = buildTheme(b);
      await shot(name, theme, [for (var n = 1; n <= 10; n++) row(n, 96)]);
      await shot('${name}_small', theme, [
        for (var n = 1; n <= 10; n++) row(n, 44),
      ]);
      await shot(
        '${name}_cb',
        buildTheme(b, vision: ColourVision.monochromacy, contrast: true),
        [for (var n = 1; n <= 10; n++) row(n, 56)],
      );
      // taking green off
      for (final at in [.2, .8]) {
        await shot('${name}_off_${(at * 100).round()}', theme, [
          for (var n = 1; n <= 10; n++)
            row(n, 96, from: Mark.correct, at: at, off: true),
        ]);
      }
      // on the way in, and taking a colour off
      for (final at in [.5, .65, .8]) {
        await shot('${name}_in_${(at * 100).round()}', theme, [
          for (var n = 1; n <= 10; n++) row(n, 96, at: at),
        ]);
      }
    }
  });
}
