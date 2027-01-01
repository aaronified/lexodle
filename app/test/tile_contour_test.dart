// What is drawn round a tile (the cursor, a lock, a wrong word, a missed
// colour, the lie of a row) follows the shape of the tile's own style.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/app_log.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/tiles/contour.dart';
import 'package:lexodle/tiles/ids.dart';
import 'package:lexodle/tiles/look.dart';
import 'package:lexodle/tiles/registry.dart';
import 'package:lexodle/tiles/still.dart';
import 'package:lexodle/tiles/strips.dart';
import 'package:lexodle/tiles/style.dart';
import 'package:lexodle/tiles/view.dart';
import 'package:lexodle/ui.dart';

final _font = tileFonts[defaultTileFont]!;
final _looks = {
  for (final s in tileStyles.values) s.name: TileLook(s, noTexture, _font),
  for (final x in tileTextureNames.skip(1)) x: TileLook(null, x, _font),
};
final _plain = TileLook(null, noTexture, _font);

void main() {
  Future<TilePalette> palette(WidgetTester t, Brightness b) async {
    late TilePalette p;
    await t.pumpWidget(
      Theme(
        data: buildTheme(b),
        child: Builder(
          builder: (c) {
            p = TilePalette.of(c);
            return const SizedBox();
          },
        ),
      ),
    );
    return p;
  }

  TileFace face(TilePalette p, Mark? m, double size, int place) => TileFace(
    palette: p,
    mark: m,
    size: size,
    seed: TileFace.seedFor(place, m),
  );

  /// Of the pixels of [draw], how many lie off [contour], and of the inside of
  /// [contour] how much is bare: parts of the whole.
  Future<(double, double)> miss(
    WidgetTester t,
    Path contour,
    Size size,
    void Function(Canvas) draw,
  ) async {
    const room = 8, k = 2.0;
    final w = ((size.width + 2 * room) * k).round();
    final h = ((size.height + 2 * room) * k).round();
    Future<List<bool>> seen(void Function(Canvas) draw) async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder)
        ..scale(k)
        ..translate(room * 1.0, room * 1.0);
      draw(canvas);
      final image = await recorder.endRecording().toImage(w, h);
      final data = (await image.toByteData())!;
      return [for (var i = 0; i < w * h; i++) data.getUint8(i * 4 + 3) > 127];
    }

    return (await t.runAsync(() async {
      final tile = await seen(draw);
      final shape = await seen((c) => c.drawPath(contour, Paint()));
      // (the faint edge of a face is a line on its outline)
      final edged = await seen(
        (c) => c
          ..drawPath(contour, Paint())
          ..drawPath(
            contour,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2,
          ),
      );
      var off = 0, bare = 0, all = 0;
      for (var i = 0; i < w * h; i++) {
        if (tile[i]) all++;
        if (tile[i] && !edged[i]) off++;
        if (!tile[i] && shape[i]) bare++;
      }
      return (off / all, bare / all);
    }))!;
  }

  testWidgets('the outline of every look is that of its art', (t) async {
    final off = <String>[];
    for (final b in Brightness.values) {
      final p = await palette(t, b);
      for (final MapEntry(key: name, value: look) in _looks.entries) {
        for (final (size, place) in [(62.0, 3), (34.0, 77)]) {
          final f = face(p, null, size, place);
          final box = Size.square(size);
          final strip = StripPainter(look, f);
          final thin = Size(size, MarkTile.squishedHeight);
          for (final (what, path, box, CustomPainter painter) in [
            ('tile', tileContour(look, f, box), box, TileBodyPainter(look, f)),
            ('strip', stripContour(strip, thin), thin, strip),
          ]) {
            expect(path, isNotNull, reason: '$name $what');
            final (out, bare) = await miss(
              t,
              path!,
              box,
              (c) => painter.paint(c, box),
            );
            // (the wick of the diya, the drop beside the dewdrop and the lines
            // of the cards under a split flap stay out)
            if (out > .05 || bare > .02) {
              off.add('$name $what $size ${b.name}: $out off, $bare bare');
            }
          }
        }
      }
    }
    expect(off, isEmpty, reason: off.join('\n'));
  });

  testWidgets('a coloured tile has one outline too', (t) async {
    final p = await palette(t, Brightness.dark);
    for (final MapEntry(key: name, value: look) in _looks.entries) {
      for (final m in Mark.values) {
        // (first asked for in mid-move, when it is that of the tile at rest)
        final f = face(p, m, 62, 5), moving = f.copyWith(after: .1);
        final path = tileContour(look, moving, const Size(62, 62));
        expect(
          path!.getBounds(),
          outlineOf(
            p,
            (c) => TileBodyPainter(
              look,
              look.style?.loose ?? false ? f.uncoloured : f,
            ).paint(c, const Size(62, 62)),
          )!.getBounds(),
          reason: '$name $m',
        );
        expect(path.computeMetrics().length, 1, reason: '$name $m');
        // it goes round the letter, and round most of the box
        expect(path.contains(const Offset(31, 34)), isTrue, reason: name);
        expect(path.getBounds().width, greaterThan(50), reason: '$name $m');
      }
    }
  });

  Future<void> show(WidgetTester t, Widget tile) => t.pumpWidget(
    MaterialApp(
      theme: buildTheme(Brightness.dark),
      home: Center(child: tile),
    ),
  );

  List<EdgePainter> edges(WidgetTester t) => [
    for (final e in t.widgetList<EdgeBox>(find.byType(EdgeBox))) e.painter,
  ];

  /// The box drawn round the tile, if any.
  BoxDecoration? box(WidgetTester t) =>
      t
              .widgetList<Container>(
                find.descendant(
                  of: find.byType(MarkTile),
                  matching: find.byType(Container),
                ),
              )
              .first
              .decoration
          as BoxDecoration?;

  testWidgets('the plain tile keeps its box', (t) async {
    await show(t, MarkTile('a', size: 60, look: _plain, cursor: true));
    expect(edges(t), isEmpty);
    expect((box(t)!.border! as Border).top.width, 2);
    expect(box(t)!.boxShadow, hasLength(1));
  });

  testWidgets('a styled tile has no box: each mark is on its outline', (
    t,
  ) async {
    final look = _looks['button cushion']!;
    final c = buildTheme(Brightness.dark).colorScheme;
    for (final squished in [false, true]) {
      MarkTile tile({
        Mark? mark,
        bool cursor = false,
        bool locked = false,
        bool bad = false,
        bool missed = false,
      }) => MarkTile(
        'a',
        size: 60,
        look: look,
        mark: mark,
        cursor: cursor,
        locked: locked,
        bad: bad,
        missed: missed,
        squished: squished,
      );
      for (final (tile, color, width, glows) in [
        (tile(cursor: true), c.onSurface, 2.0, true),
        (tile(locked: true), c.primary, 1.0, false),
        (tile(bad: true), c.error, 1.5, false),
        (tile(mark: Mark.correct, missed: true), c.error, 2.0, true),
      ]) {
        await show(t, tile);
        expect(box(t), isNull);
        final drawn = edges(t);
        expect(drawn.map((e) => e.glow), glows ? [true, false] : [false]);
        expect(drawn.last.edge.color, color);
        expect(drawn.last.edge.width, width);
        final size = Size(60, squished ? MarkTile.squishedHeight : 60);
        final outline = drawn.last.contour(size)!;
        // a round tile is not at the corners of its box
        expect(outline.contains(const Offset(2, 1)), isFalse);
        expect(outline.contains(size.center(Offset.zero)), isTrue);
      }
      await show(t, tile());
      expect(edges(t), isEmpty);
      await show(t, LieScope(caught: false, child: tile(mark: Mark.correct)));
      expect(edges(t).single.edge.dashed, isTrue);
      await show(t, LieScope(caught: true, child: tile(mark: Mark.correct)));
      expect(edges(t).single.edge.color, c.primary);
    }
  });

  testWidgets('an edge is kept as an image, and made once', (t) async {
    StillTiles.images = true;
    addTearDown(() => StillTiles.images = false);
    await show(
      t,
      MarkTile('a', size: 60, look: _looks['shisha'], cursor: true),
    );
    final stills = [
      for (final b in t.widgetList<StillBox>(
        find.descendant(
          of: find.byType(EdgeBox),
          matching: find.byType(StillBox),
        ),
      ))
        b.still!,
    ];
    expect(stills, hasLength(2));
    for (var i = 0; i < 100 && !stills.every((s) => s.isImage); i++) {
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 2)),
      );
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(stills.every((s) => s.isImage), isTrue);
  });

  testWidgets('with no outline the edge is the old box', (t) async {
    expect(outlineOf(await palette(t, Brightness.dark), (_) {}), isNull);
    final recorder = ui.PictureRecorder();
    EdgePainter(
      tileEdge(const Color(0xffffffff), 2),
      contour: (_) => null,
      id: 0,
      radius: 10,
      glow: false,
    ).paint(Canvas(recorder), const Size(60, 60));
    final image = (await t.runAsync(
      () => recorder.endRecording().toImage(60, 60),
    ))!;
    final data = (await t.runAsync(image.toByteData))!;
    int alpha(int x, int y) => data.getUint8((y * 60 + x) * 4 + 3);
    expect(alpha(30, 0), 255);
    expect(alpha(0, 30), 255);
    expect(alpha(0, 0), 0);
    expect(alpha(30, 30), 0);
  });

  testWidgets('a drawing that fails is logged, by its type alone', (t) async {
    final f = face(await palette(t, Brightness.dark), null, 62, 1);
    final before = appLog.length;
    final painter = EdgePainter(
      tileEdge(const Color(0xffffffff), 2),
      contour: (_) => throw StateError('secret'),
      id: f.key,
      radius: 10,
      glow: false,
    );
    painter.paint(Canvas(ui.PictureRecorder()), const Size(60, 60));
    expect(appLog.length, before + 1);
    expect(appLog.tail(1).last, contains('StateError'));
    expect(appLog.tail(1).last, isNot(contains('secret')));
  });
}
