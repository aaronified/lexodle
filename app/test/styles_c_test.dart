import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/styles_c.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/view.dart';

/// Set to a folder to write the sheets of the styles 20-28 there.
const _out = String.fromEnvironment('SHEETS');

Future<ByteData> _bytes(String path) async =>
    ByteData.view((await File(path).readAsBytes()).buffer);

const _faces = [
  (Mark.correct, 't'),
  (Mark.present, 'i'),
  (Mark.absent, 'l'),
  (null, 'e'),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await (FontLoader('JetBrainsMono')
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Regular.ttf'))
          ..addFont(_bytes('assets/fonts/JetBrainsMono-Bold.ttf')))
        .load();
  });

  test('the styles are 20 to 28', () {
    expect(
      [for (final s in stylesC) s.number],
      [for (var n = 20; n <= 28; n++) n],
    );
  });

  for (final dark in [false, true]) {
    for (final vision in [ColourVision.off, ColourVision.monochromacy]) {
      final name = '${dark ? 'dark' : 'light'}_${vision.name}';
      testWidgets('every face paints, at rest and changing: $name', (
        tester,
      ) async {
        tester.view.physicalSize = const Size(800, 1700);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.runAsync(() async {
          for (final s in stylesC) {
            for (var side = 0; side < 2; side++) {
              TileImages.instance.shader(s.material!, side);
            }
          }
          await Future<void>.delayed(const Duration(milliseconds: 500));
        });
        final key = GlobalKey();
        Widget sheet(double t, {bool removing = false}) => MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(
            dark ? Brightness.dark : Brightness.light,
            vision: vision,
          ),
          home: RepaintBoundary(
            key: key,
            child: Material(
              child: Column(
                children: [
                  for (final s in stylesC)
                    Row(
                      children: [
                        for (final (mark, letter) in _faces)
                          Padding(
                            padding: const EdgeInsets.all(8),
                            child: TileScope(
                              from: removing ? mark : null,
                              to: removing ? null : mark,
                              t: t,
                              quick: false,
                              seed: 7,
                              child: StyledTile(
                                look: TileLook(
                                  s,
                                  noTexture,
                                  tileFonts[defaultTileFont]!,
                                ),
                                mark: removing ? null : mark,
                                letter: letter,
                                size: 80,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
        for (final t in [0.0, .2, .4, .55, .7, .85, 1.0]) {
          for (final removing in [false, true]) {
            await tester.pumpWidget(sheet(t, removing: removing));
            expect(tester.takeException(), isNull);
          }
        }
        for (final t in [1.0, .7]) {
          await tester.pumpWidget(sheet(t));
          await tester.pumpAndSettle();
          if (_out.isEmpty) continue;
          await tester.runAsync(() async {
            final box = key.currentContext!.findRenderObject();
            final image = await (box! as RenderRepaintBoundary).toImage();
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            await File('$_out/${name}_${(t * 100).round()}.png')
                .writeAsBytes(png!.buffer.asUint8List());
          });
        }
      });
    }
  }
}
