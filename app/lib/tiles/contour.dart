/// The outline of a tile, and what is drawn along it: the cursor, a locked
/// letter, a word not in the list, a missed colour and the lie of a row.
///
/// The outline is never drawn by hand: a face is painted onto a canvas that
/// keeps only the shapes it fills ([_Outliner]), and their outer edge is the
/// contour. So it is that of the art, whatever the style, the texture, the
/// tile's own variation and the size, and a full tile or a strip. It is made of
/// paths and not read from the face's pixels, which come only some frames later:
/// the edge is there in the frame the cursor arrives, and as sharp as the art.
library;

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_log.dart';
import 'draw.dart' show rrect;
import 'face.dart';
import 'look.dart';
import 'still.dart';
import 'strips.dart';
import 'view.dart';

/// What says something at the edge of a tile: a line of [color], [width] wide,
/// with a [glow] of [blur] behind the tile. [out] is how far past the tile the
/// line lies; at 0 it is on the outline itself.
typedef TileEdge = ({
  Color color,
  double width,
  Color? glow,
  double blur,
  double out,
  bool dashed,
});

TileEdge tileEdge(
  Color color,
  double width, {
  Color? glow,
  double blur = 0,
  double out = 0,
  bool dashed = false,
}) => (
  color: color,
  width: width,
  glow: glow,
  blur: blur,
  out: out,
  dashed: dashed,
);

/// How far past the tile [e] is drawn at the most.
double edgeReach(TileEdge e) =>
    e.out + e.width + (e.glow == null ? 0 : _sigma(e.blur) * 3);

/// The softness of a box shadow of this blur radius.
double _sigma(double blur) => Shadow.convertRadiusToSigma(blur);

var _failed = false;

void _report(Object e) {
  // (once: it would come back at every frame)
  if (_failed) return;
  _failed = true;
  appLog.w('tiles', 'a tile outline could not be made: ${e.runtimeType}');
}

/// The outlines made, the latest [_most] of them.
final _kept = <Object, Path?>{};
const _most = 300;

Path? _keep(Object key, Path? Function() make) {
  // the one used last goes to the end of the line
  final had = _kept.containsKey(key);
  final path = had ? _kept.remove(key) : _tried(make);
  if (!had && _kept.length >= _most) _kept.remove(_kept.keys.first);
  return _kept[key] = path;
}

Path? _tried(Path? Function() make) {
  try {
    return make();
  } catch (e) {
    _report(e);
    return null;
  }
}

/// The outline of the full tile of [face] in [look], in a box of [size]; null
/// when it cannot be told.
Path? tileContour(TileLook look, TileFace face, Size size) => _keep(
  ('tile', look.style?.number ?? look.texture, face.key, face.size, size),
  () => outlineOf(
    face.palette,
    (canvas) => TileBodyPainter(
      look,
      // (kept by its key, so as it is at rest, whenever it is asked for)
      look.style?.loose ?? false ? face.uncoloured : face.copyWith(after: 1),
    ).paint(canvas, size),
  ),
);

/// The outline of [strip], in a box of [size].
Path? stripContour(StripPainter strip, Size size) => _keep(
  (strip.key, size),
  () => outlineOf(
    strip.face.palette,
    (canvas) =>
        (strip.look.style?.loose ?? false
                ? StripPainter(strip.look, strip.face.uncoloured)
                : strip)
            .paint(canvas, size),
  ),
);

/// The outer edge of all that [draw] fills, in the theme of [palette].
Path? outlineOf(TilePalette palette, void Function(Canvas canvas) draw) {
  final canvas = _Outliner(palette);
  draw(canvas);
  return _outer(canvas.shape);
}

/// The largest closed curve of [shape]: neither its holes nor what lies loose
/// beside it (a drop, a flame).
Path? _outer(Path shape) {
  Path? outer;
  var most = 0.0;
  for (final m in shape.computeMetrics()) {
    final path = m.extractPath(0, m.length)..close();
    final box = path.getBounds();
    final area = box.width * box.height;
    if (area <= most) continue;
    most = area;
    outer = path;
  }
  return outer;
}

/// A canvas that draws nothing and keeps the [shape] of what is filled: not the
/// lines, nor what is see-through (a shadow), nor a second print in the accent
/// colour that misses the tile. What is filled with the page's own colour is a
/// hole.
class _Outliner implements Canvas {
  _Outliner(this.palette);
  final TilePalette palette;

  /// (a paint gives its colour back rounded)
  late final _page = palette.bg.toARGB32(), _accent = palette.pk.toARGB32();
  Path shape = Path();

  /// The turn and the clip in force, and those of the levels under it.
  Matrix4 _at = Matrix4.identity();
  Path? _clip;
  final _levels = <(Matrix4, Path?)>[];

  @override
  void save() => _levels.add((_at.clone(), _clip));
  @override
  void saveLayer(Rect? bounds, Paint paint) => save();
  @override
  void restore() {
    if (_levels.isEmpty) return;
    final (at, clip) = _levels.removeLast();
    _at = at;
    _clip = clip;
  }

  @override
  void restoreToCount(int count) {
    while (_levels.length >= count && _levels.isNotEmpty) {
      restore();
    }
  }

  @override
  int getSaveCount() => _levels.length + 1;

  @override
  void translate(double dx, double dy) => _at.translateByDouble(dx, dy, 0, 1);
  @override
  void scale(double sx, [double? sy]) => _at.scaleByDouble(sx, sy ?? sx, 1, 1);
  @override
  void rotate(double radians) => _at.rotateZ(radians);
  @override
  void transform(Float64List matrix4) =>
      _at.multiply(Matrix4.fromFloat64List(matrix4));

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) {
    final p = path.transform(_at.storage);
    _clip = _clip == null
        ? p
        : Path.combine(PathOperation.intersect, _clip!, p);
  }

  @override
  void drawRect(Rect rect, Paint paint) =>
      drawPath(Path()..addRect(rect), paint);

  @override
  void drawPath(Path path, Paint paint) {
    if (paint.style != PaintingStyle.fill ||
        paint.shader != null ||
        paint.color.a < .5) {
      return;
    }
    final color = paint.color.withValues(alpha: 1).toARGB32();
    if (color == _accent) return;
    var p = path.transform(_at.storage);
    final hole = color == _page;
    // most of a face lies on its body: nothing to add
    if (!hole && _covers(p)) return;
    if (_clip case final clip?) {
      p = Path.combine(PathOperation.intersect, clip, p);
    }
    shape = Path.combine(
      hole ? PathOperation.difference : PathOperation.union,
      shape,
      p,
    );
  }

  /// Whether [p] is inside of [shape] by its looks: eight points round its box.
  bool _covers(Path p) {
    final b = p.getBounds();
    return [
      b.topLeft,
      b.topCenter,
      b.topRight,
      b.centerLeft,
      b.centerRight,
      b.bottomLeft,
      b.bottomCenter,
      b.bottomRight,
    ].every(shape.contains);
  }

  /// No tile is drawn with anything else (see `SplitCanvas`).
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// [path] stretched from its own bounds to [to].
Path _fit(Path path, Rect to) {
  final from = path.getBounds();
  return path.transform(
    (Matrix4.identity()
          ..translateByDouble(to.left, to.top, 0, 1)
          ..scaleByDouble(to.width / from.width, to.height / from.height, 1, 1)
          ..translateByDouble(-from.left, -from.top, 0, 1))
        .storage,
  );
}

/// Draws [edge] round a tile of outline [contour] (null: round its box, with
/// corners of [radius]): with [glow] only what lies behind the tile, else the
/// line over it.
class EdgePainter extends CustomPainter {
  EdgePainter(
    this.edge, {
    required this.contour,
    required this.id,
    required this.radius,
    required this.glow,
  });
  final TileEdge edge;
  final Path? Function(Size size) contour;

  /// What [contour] depends on, but the size.
  final Object id;
  final double radius;
  final bool glow;

  Object get key => ('edge', edge, id, radius, glow);

  @override
  void paint(Canvas canvas, Size size) {
    final box = Offset.zero & size;
    final shape =
        _tried(() => contour(size)) ??
        (Path()
          ..addRRect(RRect.fromRectAndRadius(box, Radius.circular(radius))));
    final w = edge.width;
    // the line runs just outside of the shape where the box has room for it, and
    // on the very edge (over the faint one of the face) where it has none
    final bounds = shape.getBounds();
    double near(double shape) => max(shape - w / 2, min(shape, 0));
    final line = edge.out > 0
        ? bounds.inflate(edge.out)
        : Rect.fromLTRB(
            near(bounds.left),
            near(bounds.top),
            box.right - near(box.right - bounds.right),
            box.bottom - near(box.bottom - bounds.bottom),
          );
    try {
      if (glow) {
        // (none of it under the tile, where a design with gaps would show it)
        canvas.save();
        canvas.clipPath(
          Path()
            ..fillType = PathFillType.evenOdd
            ..addRect(box.inflate(edgeReach(edge) + w))
            ..addPath(_fit(shape, line), Offset.zero),
        );
        canvas.drawPath(
          _fit(shape, line.inflate(w / 2)),
          Paint()
            ..color = edge.glow!
            ..maskFilter = ui.MaskFilter.blur(
              BlurStyle.normal,
              _sigma(edge.blur),
            ),
        );
        canvas.restore();
        return;
      }
      var path = _fit(shape, line);
      if (edge.dashed) path = _dashes(path);
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = w
          ..color = edge.color,
      );
    } catch (e) {
      _report(e);
    }
  }

  /// Whole dashes all the way round.
  static Path _dashes(Path path) {
    final dashes = Path();
    for (final m in path.computeMetrics()) {
      final n = (m.length / 7).round().clamp(4, 200);
      final step = m.length / n;
      for (var i = 0; i < n; i++) {
        dashes.addPath(m.extractPath(i * step, (i + .57) * step), Offset.zero);
      }
    }
    return dashes;
  }

  @override
  bool shouldRepaint(EdgePainter old) => old.key != key;
}

/// A part of an [edge] of a tile, kept as an image as the tile's body is (see
/// [StillTiles]).
class EdgeBox extends StatelessWidget {
  const EdgeBox({super.key, required this.painter, required this.size});
  final EdgePainter painter;
  final Size size;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: StillBox(
      painter: painter,
      still: StillTiles.instance.of(
        painter.key,
        size,
        MediaQuery.devicePixelRatioOf(context),
        (canvas) => painter.paint(canvas, size),
        reach: edgeReach(painter.edge),
      ),
    ),
  );
}

/// The shape of an unassigned tile of [look], filled with [color] (a letter
/// that is not to be seen).
class ContourFill extends CustomPainter {
  ContourFill(this.look, this.face, this.color, {required this.strip});
  final TileLook look;
  final TileFace face;
  final Color color;
  final bool strip;

  @override
  void paint(Canvas canvas, Size size) {
    final shape = strip
        ? stripContour(StripPainter(look, face), size)
        : tileContour(look, face, size);
    canvas.drawPath(
      shape ?? rrect(0, 0, size.width, size.height, 4),
      Paint()..color = color,
    );
  }

  @override
  bool shouldRepaint(ContourFill old) =>
      old.look.style != look.style ||
      old.look.texture != look.texture ||
      old.face.key != face.key ||
      old.face.size != face.size ||
      old.color != color ||
      old.strip != strip;
}
