import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/strips.dart';
import 'package:lexodle/tiles/style.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/view.dart';
import 'package:lexodle/ui.dart';

/// Every look but the bare one, by the name it is stored under.
final looks = {
  for (var n = 1; n < tileStyleNames.length; n++)
    tileStyleNames[n]: TileLook(
      tileStyles[n],
      noTexture,
      tileFonts[defaultTileFont]!,
    ),
  for (final x in tileTextureNames.skip(1))
    x: TileLook(null, x, tileFonts[defaultTileFont]!),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('every design has a strip', () {
    expect(stripDesigns.keys.toSet(), tileStyles.keys.toSet());
  });

  // the letter stands on the middle of the strip: 12 by 10 pixels of it
  testWidgets('a letter reads on every strip, in every theme', (tester) async {
    final worst = <String, double>{};
    final poor = <String>[];
    for (final (b, black, contrast_, vision) in [
      for (final v in ColourVision.values)
        for (final b in Brightness.values) (b, false, false, v),
      (Brightness.dark, true, false, ColourVision.off),
      for (final b in Brightness.values) (b, false, true, ColourVision.off),
    ]) {
      late TilePalette palette;
      await tester.pumpWidget(
        Theme(
          data: buildTheme(
            b,
            black: black,
            contrast: contrast_,
            vision: vision,
          ),
          child: Builder(
            builder: (c) {
              palette = TilePalette.of(c);
              return const SizedBox();
            },
          ),
        ),
      );
      for (final MapEntry(:key, value: look) in looks.entries) {
        for (final mark in Mark.values) {
          for (final w in [56.0, 34.2, 28.0, 20.25, 16.0]) {
            final face = TileFace(
              palette: palette,
              mark: mark,
              size: w,
              seed: 7 * w.toInt() + mark.index,
            );
            final painter = StripPainter(look, face);
            const h = 15.0;
            late ui.Image image;
            // twice: the first asks for the material's image
            for (var pass = 0; pass < 2; pass++) {
              final recorder = ui.PictureRecorder();
              final canvas = Canvas(recorder)
                ..drawColor(palette.bg, BlendMode.src)
                ..scale(2);
              painter.paint(canvas, Size(w, h));
              final picture = recorder.endRecording();
              await tester.runAsync(() async {
                image = await picture.toImage((w * 2).ceil(), 30);
                if (pass == 0) await TileImages.instance.settled;
              });
            }
            final data = (await tester.runAsync(image.toByteData))!;
            final got = <double>[];
            for (var y = 5; y < 25; y++) {
              for (var x = (w - 12).floor(); x < (w + 12).floor(); x++) {
                final o = (y * image.width + x) * 4;
                got.add(
                  contrast(
                    Color.fromARGB(
                      255,
                      data.getUint8(o),
                      data.getUint8(o + 1),
                      data.getUint8(o + 2),
                    ),
                    face.i,
                  ),
                );
              }
            }
            got.sort();
            // one pixel in twenty may be a grain of the material
            final low = got[got.length ~/ 20];
            worst[key] = min(worst[key] ?? 99, low);
            final flat = contrast(face.f, face.i);
            if (low < min(4.5, flat * .97)) {
              poor.add(
                '$key ${mark.name} $w ${b.name} ${vision.name} '
                '${contrast_ ? 'contrast' : ''}: ${low.toStringAsFixed(2)}',
              );
            }
          }
        }
      }
    }
    if (Platform.environment['STRIP_REPORT'] != null) {
      for (final e in worst.entries) {
        // ignore: avoid_print
        print('${e.key}: ${e.value.toStringAsFixed(2)}');
      }
    }
    expect(poor, isEmpty);
  });

  testWidgets('a squished tile is drawn in its style, and kept', (
    tester,
  ) async {
    Future<void> show(TileLook look, {ColourVision vision = ColourVision.off}) {
      return tester.pumpWidget(
        MaterialApp(
          theme: buildTheme(Brightness.dark, vision: vision),
          home: Center(
            child: MarkTile(
              'w',
              mark: Mark.correct,
              size: 34,
              squished: true,
              look: look,
              seed: 3,
            ),
          ),
        ),
      );
    }

    StripPainter painter() =>
        tester
                .widget<StillBox>(
                  find.descendant(
                    of: find.byType(StyledStrip),
                    matching: find.byType(StillBox),
                  ),
                )
                .painter
            as StripPainter;

    for (final look in looks.values) {
      await show(look);
      expect(find.byType(StyledStrip), findsOneWidget);
      expect(find.text('w'), findsOneWidget);
      expect(tester.getSize(find.byType(MarkTile)), const Size(34, 15));
      expect(tester.takeException(), isNull);
    }
    expect(painter().left, isTrue);
    // the same strip again is not drawn anew
    await tester.runAsync(() => TileImages.instance.settled);
    await show(looks['diya']!);
    await show(looks['heart']!);
    final kept = StillTiles.instance.length;
    await show(looks['diya']!);
    await show(looks['heart']!);
    expect(StillTiles.instance.length, kept);
    // the colour vision mark has the left end to itself
    await show(looks['diya']!, vision: ColourVision.deuteranopia);
    await tester.pumpAndSettle();
    expect(painter().left, isFalse);
    // the plain tile stays the flat strip it was
    await show(TileLook(null, noTexture, tileFonts[defaultTileFont]!));
    await tester.pumpAndSettle();
    expect(find.byType(StyledStrip), findsNothing);
  });
}
