import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/face.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/textures.dart';
import 'package:lexodle/tiles/view.dart';
import 'package:lexodle/ui.dart';

/// Every tile varies a little with its seed, and only with it.
void main() {
  testWidgets('a seed always paints the same tile; another, another', (
    tester,
  ) async {
    late TilePalette palette;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.light),
        home: Builder(
          builder: (context) {
            palette = TilePalette.of(context);
            return const SizedBox();
          },
        ),
      ),
    );
    // the materials load on first use
    await tester.runAsync(() async {
      for (final s in tileStyles.values) {
        for (var side = 0; side < 2; side++) {
          if (s.material case final m?) {
            TileImages.instance.shader(m, side, 0);
          }
        }
      }
      for (final m in [
        'cotton',
        'linen',
        'canvas',
        'paper-photo',
        'denim',
        'wool',
        'wood',
        'leather-021',
        'granite',
        'marble',
        'brushed',
      ]) {
        TileImages.instance.shader(m, 0, 0);
        TileImages.instance.shader(m, 1, 0);
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    });

    Future<Uint8List> pixels(TileLook look, int seed) async {
      final recorder = ui.PictureRecorder();
      TileBodyPainter(
        look,
        TileFace(
          palette: palette,
          mark: Mark.correct,
          size: 64,
          seed: seed,
          busy: look.style?.busy ?? false,
        ),
      ).paint(Canvas(recorder), const Size(64, 64));
      final image = await recorder.endRecording().toImage(64, 64);
      final data = await image.toByteData();
      image.dispose();
      return data!.buffer.asUint8List();
    }

    final looks = <String, TileLook>{
      for (final s in tileStyles.values)
        s.name: TileLook(s, noTexture, tileLook.font),
      for (final t in [
        'cotton',
        'linen',
        'canvas',
        'cardboard',
        'denim',
        'wool',
        'walnut',
        'leather',
        'granite',
        'marble',
        'brushed metal',
      ])
        t: TileLook(null, t, tileLook.font),
    };
    final alike = <String>[];
    await tester.runAsync(() async {
      for (final MapEntry(key: name, value: look) in looks.entries) {
        final first = tileSeed('word', 0, 0);
        final a = await pixels(look, first);
        expect(await pixels(look, first), a, reason: '$name is not stable');
        // the tile beside it, under it, and on the next board
        for (final other in [
          tileSeed('word', 0, 1),
          tileSeed('word', 1, 0),
          tileSeed('next', 0, 0),
        ]) {
          if (listsEqual(a, await pixels(look, other))) alike.add(name);
        }
      }
    });
    // (a split flap is the same hardware on every tile)
    expect(alike.toSet().difference({'split flap'}), isEmpty);
    expect(tileSeed('word', 0, 0), tileSeed('word', 0, 0));
  });
}

bool listsEqual(Uint8List a, Uint8List b) {
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
