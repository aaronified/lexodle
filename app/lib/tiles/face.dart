/// What a tile style is given to draw: the theme's tile colours, one face of
/// one tile, and the canvas in the mockup's 100 unit box.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../logic.dart';
import '../tonal.dart';
import '../ui.dart';
import 'draw.dart';
import 'motion.dart';
import 'pieces.dart';
import 'textures.dart';

/// The colours of the theme in use (the mockup's `P`).
@immutable
class TilePalette {
  const TilePalette({
    required this.dark,
    required this.cb,
    required this.hc,
    required this.bg,
    required this.tx,
    required this.faint,
    required this.pk,
    required this.scheme,
  });

  factory TilePalette.of(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return TilePalette(
      dark: c.brightness == Brightness.dark,
      cb: isColourBlind(c),
      hc: isHighContrast(c),
      bg: c.surface,
      tx: c.onSurface,
      faint: tonesOf(context).faint,
      pk: c.primary,
      scheme: c,
    );
  }

  final bool dark, cb, hc;

  /// The page, the text, the faint edge and the accent.
  final Color bg, tx, faint, pk;
  final ColorScheme scheme;

  /// The unassigned material: the page colour, a breath off it.
  Color get blank => mix(bg, dark ? tileLight : tileShadow, dark ? .035 : .022);
}

/// One face of one tile: coloured by [mark], or unassigned (null).
@immutable
class TileFace {
  TileFace({
    required this.palette,
    required this.mark,
    required this.size,
    required this.seed,
    double after = 1,
    this.quick = false,
    this.busy = false,
    this.onMove,
  }) : _after = after;

  final TilePalette palette;
  final Mark? mark;

  /// The tile's side in logical pixels (the mockup's `SIZE`).
  final double size;

  /// Stable for this tile and colour: give it to [rnd] for what is random.
  final int seed;

  /// The seed of the face of colour [mark] (null: unassigned) of the tile
  /// whose own place is [place].
  static int seedFor(int place, Mark? mark) =>
      (place ^ _turn(mark)) & 0x3fffffff;

  static int _turn(Mark? mark) => (mark?.index ?? 3) * 7919 + 1;

  /// The tile's own place, the same whatever its colour (see [seedFor]).
  int get place => seed ^ _turn(mark);

  /// The way this tile was made: one of [n], the same for every colour of it,
  /// so that an unassigned face shows what its coloured one will be. [choice]
  /// tells one decision of a style from another.
  int pick(int n, [int choice = 0]) {
    final r = rnd((place ^ (choice * 0x2545f49)) * 48271 % 2147483646 + 1);
    r();
    r();
    return min(n - 1, (r() * n).floor());
  }

  /// How far the gesture after the colour has appeared is, 0 to 1; 1 at rest.
  double get after {
    onMove?.call();
    return _after;
  }

  final double _after;

  /// Told when the drawing asks how far the gesture is. All that it has drawn
  /// by then is the same at every moment of it (see [SplitCanvas]).
  final VoidCallback? onMove;

  /// A change by hand (160 ms), the shorter take of a gesture.
  final bool quick;

  /// The style keeps its details far weaker than the letter.
  final bool busy;

  bool get blank => mark == null;
  bool get g => mark == Mark.correct;
  bool get y => mark == Mark.present;
  bool get x => mark == Mark.absent;

  /// Whether the tile carries the colour-blind bar or ring.
  bool get marked => palette.cb && (g || y);

  /// The tile's colour (the page when unassigned) and the letter's on it.
  Color get f => _colours.$1;
  Color get i => _colours.$2;
  late final _colours = blank
      ? (palette.bg, palette.tx)
      : markColors(palette.scheme, mark!);

  /// All that the drawing of a face at rest depends on, but its size and its
  /// design.
  Object get key => (
    mark,
    seed,
    busy,
    (f, i, palette.bg, palette.tx, palette.faint, palette.pk),
    (palette.dark, palette.cb, palette.hc, _mono),
  );

  /// Whether the theme has no colour to tell green from yellow.
  bool get _mono =>
      palette.cb && palette.scheme.secondaryFixed == tileContrastGrey;

  /// The construction tone of an unassigned face.
  Color get ink => mix(palette.blank, palette.faint, busy ? .48 : .72);

  /// One hundred units of the box over the tile's side: `u` of the mockup.
  double get u => 100 / size;

  /// The faint edge of an unassigned shape.
  double get edgeWidth => 150 / size;

  /// The mockup's `run`: the progress of piece [i] of [n] that starts at [at]
  /// and takes [d] (both parts of the gesture), [step] after the one before.
  /// Give the result to [Pose.at], which eases it.
  double part(double at, double d, {int i = 0, int n = 1, double step = 0}) {
    final st = n > 1 ? min(step, max(0.0, 1 - at - d) / (n - 1)) : 0.0;
    return ((after - at - i * st) / d).clamp(0.0, 1.0);
  }

  /// The same tile with no colour.
  TileFace get uncoloured => TileFace(
    palette: palette,
    mark: null,
    size: size,
    seed: seedFor(place, null),
    busy: busy,
  );

  TileFace copyWith({double? after, bool? quick, VoidCallback? onMove}) =>
      TileFace(
        palette: palette,
        mark: mark,
        size: size,
        seed: seed,
        after: after ?? _after,
        quick: quick ?? this.quick,
        busy: busy,
        onMove: onMove ?? this.onMove,
      );
}

/// How loud each material is: a smooth one at a rough one's strength reads as
/// stone.
const _rough = {
  'matte': .75,
  'rubber-flat': .55,
  'satin': .5,
  'glass': .4,
  'metal': .5,
  'brushed': .55,
  'marble': .65,
  'concrete': .8,
  'wool': .8,
  'paper': .8,
  'paper-photo': .8,
  'leather-021': .75,
  'leather-034d': .85,
  'sandstone': .85,
  'granite': .85,
};

/// How far a colour can be taken towards white or black before the letter on it
/// falls under 4.5:1, or the colour fades into the page: which side of the
/// material is stronger (0 light, 1 dark), its strength, the other's.
///
/// It takes a hundred measures of contrast and every fill of a tile asks for
/// it, so what was worked out for a colour is kept.
(int, double, double) grain(TileFace f) {
  if (_grains.length > 60) _grains.clear();
  return _grains[(f.f, f.i, f.palette.bg, f.x, f._mono)] ??= _grain(f);
}

final _grains = <Object, (int, double, double)>{};

(int, double, double) _grain(TileFace f) {
  bool ok(Color c) =>
      contrast(c, f.i) >= 4.66 &&
      contrast(c, f.palette.bg) >= (f.x ? 1.28 : 3.04);
  double room(Color to, double top) {
    var a = 0.0;
    while (a < top && ok(mix(f.f, to, a + .01))) {
      a += .01;
    }
    return a;
  }

  // with no colour to tell green from yellow, the grain must not bring their
  // greys together
  final top = f._mono ? .18 : .34;
  final w = room(tileLight, top);
  final b = room(tileShadow, top);
  return w >= b ? (0, max(.06, w), min(.14, b)) : (1, max(.06, b), min(.14, w));
}

/// The canvas of a tile, in the 100 unit box. Lays the style's [material] over
/// every coloured fill (the mockup's `skin`) and, for a busy style, keeps the
/// details weak (`quiet`).
class TileCanvas {
  TileCanvas(this.canvas, this.face, {this.material});
  final Canvas canvas;
  final TileFace face;
  final String? material;

  static final _quieted = <(Color, Color, double), Color>{};

  Color _quiet(Color c) {
    if (!face.busy || face.blank) return c;
    final cap = face.x ? 1.45 : (face.palette.hc ? 2.1 : 1.75);
    if (_quieted.length > 400) _quieted.clear();
    return _quieted[(c, face.f, cap)] ??= _quieter(c, face.f, cap);
  }

  static Color _quieter(Color c, Color f, double cap) {
    var v = c.withValues(alpha: 1);
    for (var t = .04; contrast(v, f) > cap && t <= 1; t += .04) {
      v = mix(c.withValues(alpha: 1), f, t);
    }
    return v.withValues(alpha: c.a);
  }

  /// Whether a fill of [c] is the material showing, not ink or light.
  bool _skinned(Color c) {
    final p = face.palette;
    return ![
      face.i,
      p.bg,
      p.tx,
      p.pk,
      p.faint,
      tileShadow,
      tileLight,
    ].contains(c);
  }

  /// Fills [path] with [color]. [raw] leaves the material off; [mat] is another
  /// material than the style's; [grainAt] sets its strength (`data-g`).
  /// [shine] keeps a busy style from weakening it. [opacity] below 1 also
  /// leaves the material off.
  void fill(
    Path path,
    Color color, {
    double opacity = 1,
    bool raw = false,
    bool shine = false,
    String? mat,
    double? grainAt,
  }) {
    final c = shine ? color : _quiet(color);
    canvas.drawPath(
      path,
      Paint()..color = c.withValues(alpha: c.a * opacity * _seen),
    );
    final m = mat ?? material;
    if (m == null || raw || opacity < 1 || !_skinned(c)) return;
    var (side, a, b) = switch (grainAt) {
      final g? => (0, g, g),
      _ when face.blank => face.palette.dark ? (0, .085, .2) : (1, .11, .3),
      _ => grain(face),
    };
    if (grainAt == null) {
      a *= _rough[m] ?? 1;
      b *= _rough[m] ?? 1;
    }
    over(path, m, side, a);
    over(path, m, 1 - side, b);
  }

  /// Lays side [side] (0 light, 1 dark) of material [m] over [path].
  void over(Path path, String m, int side, double opacity) {
    if (opacity < .01) return;
    final shader = TileImages.instance.shader(m, side, face.seed);
    if (shader == null) return;
    canvas.drawPath(
      path,
      Paint()
        ..shader = shader
        ..color = Color.fromRGBO(0, 0, 0, min(1, opacity) * _seen),
    );
  }

  /// A line along [path] with round ends. [dash] is on and off lengths; [drawn]
  /// below 1 draws only the start of each contour.
  void line(
    Path path,
    Color color,
    double width, {
    double opacity = 1,
    bool shine = false,
    List<double>? dash,
    double drawn = 1,
  }) {
    final c = shine ? color : _quiet(color);
    var p = path;
    if (dash != null || drawn < 1) {
      p = Path();
      for (final m in path.computeMetrics()) {
        if (dash == null) {
          p.addPath(m.extractPath(0, m.length * drawn), Offset.zero);
          continue;
        }
        var at = 0.0;
        var k = 0;
        final end = m.length * drawn;
        while (at < end) {
          final len = dash[k % dash.length];
          if (k.isEven) {
            p.addPath(m.extractPath(at, min(at + len, end)), Offset.zero);
          }
          at += max(len, .01);
          k++;
        }
      }
    }
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = c.withValues(alpha: c.a * opacity * _seen),
    );
  }

  void rect(
    double x,
    double y,
    double w,
    double h,
    double r,
    Color color, {
    double opacity = 1,
    bool raw = false,
  }) => fill(rrect(x, y, w, h, r), color, opacity: opacity, raw: raw);

  void circle(
    double x,
    double y,
    double r,
    Color color, {
    double opacity = 1,
    bool raw = false,
  }) => fill(oval(x, y, r), color, opacity: opacity, raw: raw);

  void ring(
    double x,
    double y,
    double r,
    Color color,
    double width, {
    double opacity = 1,
  }) => line(oval(x, y, r), color, width, opacity: opacity);

  /// An unassigned shape: the blank material with its faint edge.
  void sheet(Path path, {String? mat, double? grainAt}) {
    fill(path, face.palette.blank, mat: mat, grainAt: grainAt);
    line(path, face.palette.faint, face.edgeWidth, shine: true);
  }

  /// Draws [body] clipped to [path].
  void clip(Path path, VoidCallback body) {
    canvas.save();
    canvas.clipPath(path);
    body();
    canvas.restore();
  }

  /// Draws [body] posed about ([x], [y]) (the mockup's `at` with its motion);
  /// the pose's x and y are units of the box. Unless [body] asks how far the
  /// move is, it is drawn once and moved as an image (see [PieceCanvas]), so
  /// nothing after it may depend on its having run, and a piece of a moving
  /// face is always asked for, seen or not.
  void piece(double x, double y, Pose pose, VoidCallback body) {
    final shown = pose.o > 0 && (pose.sx != 0 || pose.sy != 0);
    if (canvas case final PieceCanvas c) {
      final seen = _seen;
      c.piece(
        pose.isRest ? null : pose.matrix(Offset(x, y)),
        seen * pose.o,
        shown,
        () => _posed(x, y, pose, body),
        () {
          _seen = 1;
          body();
          _seen = seen;
        },
      );
    } else if (shown) {
      _posed(x, y, pose, body);
    }
  }

  void _posed(double x, double y, Pose pose, VoidCallback body) {
    if (pose.isRest) return body();
    canvas.save();
    canvas.transform(pose.matrix(Offset(x, y)).storage);
    // each thing in it is see-through by itself: a layer for every piece, at
    // every frame, is most of what such a gesture costs
    final seen = _seen;
    _seen = seen * pose.o;
    body();
    _seen = seen;
    canvas.restore();
  }

  /// Draws [body], which does not move, among or after what does: as a
  /// [piece], it is drawn once.
  void still(VoidCallback body) => piece(0, 0, Pose.rest, body);

  /// Draws [body] moved by [move], [seen] or not, as a [piece].
  void moved(Matrix4? move, VoidCallback body, {bool seen = true}) {
    void live() {
      if (move == null) return body();
      canvas.save();
      canvas.transform(move.storage);
      body();
      canvas.restore();
    }

    if (canvas case final PieceCanvas c) {
      c.piece(move, 1, seen, live, body);
    } else if (seen) {
      live();
    }
  }

  /// A line that is being drawn on, [drawn] of it so far (see [line]): once it
  /// is whole it is a [still] one.
  void trace(Path path, Color color, double width, double drawn) {
    final whole = drawn >= 1;
    if (canvas is PieceCanvas) {
      (canvas as PieceCanvas).piece(
        null,
        _seen,
        whole,
        () => line(path, color, width),
        () => line(path, color, width),
      );
      if (whole) return;
    }
    if (drawn > 0) line(path, color, width, drawn: drawn);
  }

  /// How far what is drawn now shows, 0 to 1 (see [piece]).
  double _seen = 1;
}
