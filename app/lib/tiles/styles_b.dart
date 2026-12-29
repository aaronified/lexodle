/// The styles 11-19 of the approved mockup: origami, split flap, scratch card,
/// chatai weave, patang kite, diya, filling jar, contour map, punched ticket.
/// The numbers and path strings are the mockup's, in its 100 unit box.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../app_log.dart';
import '../tonal.dart' show tileFoilDark, tileFoilLight, tileLight;
import 'style.dart';
import 'textures.dart';

const stylesB = <TileStyle>[
  _Origami(),
  _SplitFlap(),
  _ScratchCard(),
  _Chatai(),
  _Kite(),
  _Diya(),
  _Jar(),
  _Contour(),
  _Ticket(),
];

// ---------- the mockup's helpers ----------

/// The construction tone of a detail.
Color _detail(TileFace f, [double x = .7]) =>
    f.x ? mix(f.f, f.palette.faint, x) : mix(f.f, f.i, .6);

/// A soft highlight, and a shaded lower edge.
void _gleam(TileCanvas t, String d, [double w = 4.5, double o = .85]) {
  final f = t.face;
  t.line(
    svg(d),
    lit(f.f, f.x && f.palette.dark ? .12 : .6),
    w,
    opacity: f.x ? o * .55 : o,
    shine: true,
  );
}

void _under(TileCanvas t, String d, [double w = 4]) =>
    t.line(svg(d), shade(t.face.f, .3), w, opacity: .55);

/// A polished surface of an unassigned face.
void _sheen(TileCanvas t, String d) => t.line(
  svg(d),
  lit(t.face.palette.blank, t.face.palette.dark ? .16 : .85),
  3.5,
  shine: true,
);

void _thread(TileCanvas t, String d, [double w = 2.2, List<double>? dash]) =>
    t.line(svg(d), t.face.ink, w, dash: dash);

void _card(TileCanvas t, double m, double r) =>
    t.sheet(rrect(m, m, 100 - 2 * m, 100 - 2 * m, r));

/// The mockup's `pop`, `from` and growing keyframes, boosted as its pieces are.
final _pop = [
  const Pose(s: 0).boosted(),
  const Pose(s: 1.3).boosted(),
  Pose.rest,
];
const _popAt = [0.0, .65, 1.0];

List<Pose> _from(double x, double y) => [
  Pose(x: x, y: y, o: 0).boosted(),
  Pose.rest,
];

/// The whole tile through two poses and back (the mockup's `WHOLE`).
TileGesture _whole(double t, Pose a, Pose b) => TileGesture.body(
  t,
  [Pose.rest, a, b, Pose.rest],
  curve: Curves.easeInOut,
  boost: 1,
);

/// Paints in the 100 unit box, over a face.
class _Box extends CustomPainter {
  _Box(this.draw) : super(repaint: TileImages.instance);
  final void Function(Canvas canvas) draw;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final saved = canvas.getSaveCount();
    try {
      draw(canvas);
    } catch (e) {
      appLog.w('tiles', 'a tile change could not be painted: ${e.runtimeType}');
      canvas.restoreToCount(saved);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Box old) => true;
}

/// Shows the part [x0],[y0] to [x1],[y1] (units of the box) of [child].
class _Part extends CustomClipper<Rect> {
  const _Part(this.x0, this.y0, this.x1, this.y1);
  final double x0, y0, x1, y1;

  @override
  Rect getClip(Size s) => Rect.fromLTRB(
    x0 * s.width / 100,
    y0 * s.height / 100,
    x1 * s.width / 100,
    y1 * s.height / 100,
  );

  @override
  bool shouldReclip(_Part old) =>
      old.x0 != x0 || old.y0 != y0 || old.x1 != x1 || old.y1 != y1;
}

Widget _part(double x0, double y0, double x1, double y1, Widget child) =>
    ClipRect(clipper: _Part(x0, y0, x1, y1), child: child);

// ---------- 11 origami ----------

/// Each corner: the triangle, the middle of its crease and the crease's turn.
const _folds = [
  (Offset(0, 0), Offset(50, 0), Offset(0, 50), Offset(25, 25), 45.0),
  (Offset(100, 0), Offset(100, 50), Offset(50, 0), Offset(75, 25), 135.0),
  (Offset(100, 100), Offset(50, 100), Offset(100, 50), Offset(75, 75), 225.0),
  (Offset(0, 100), Offset(0, 50), Offset(50, 100), Offset(25, 75), 315.0),
];

/// The four flaps catch the light differently, away from the letter's colour.
Color _crease(Color f, Color i, int j) =>
    away(f, i, const [.1, .0, .05, .02][j]);

class _Origami extends TileStyle {
  const _Origami();
  @override
  int get number => 11;
  @override
  String get material => 'paper';

  @override
  TileLetter letter(TileFace f) => const TileLetter(markY: 78, patch: true);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    t.rect(0, 0, 100, 100, 2, face.x ? f : shade(f, .08));
    const quarters = [
      'M50 50L0 50L50 0Z',
      'M50 50L50 0L100 50Z',
      'M50 50L100 50L50 100Z',
      'M50 50L50 100L0 50Z',
    ];
    for (var j = 0; j < 4; j++) {
      t.fill(svg(quarters[j]), _crease(f, face.i, j));
    }
    final c = face.x ? mix(f, face.palette.faint, .6) : shade(f, .3);
    final h = face.x ? mix(f, face.palette.faint, .25) : lit(f, .4);
    t.line(svg('M50 0L100 50L50 100L0 50Z'), c, 1.6);
    t.line(svg('M51.5 2L98 48.5'), h, 1);
    t.line(
      svg(
        'M0 0L25 25M100 0L75 25M100 100L75 75M0 100L25 75M50 0V17M100 50H83'
        'M50 100V92M0 50H17',
      ),
      c,
      1.2,
    );
    if (face.y) {
      // a dog ear more where the letter is misplaced
      t.fill(svg('M100 0V26L74 0Z'), face.palette.bg);
      t.fill(svg('M74 0L100 26L78 22Z'), lit(f, .4));
      t.line(svg('M74 0L100 26L78 22Z'), c, 1);
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 3);
    _thread(t, 'M50 2L98 50L50 98L2 50Z', 1.6);
    _thread(
      t,
      'M2 2L25 25M98 2L75 25M98 98L75 75M2 98L25 75M50 2V17M98 50H83'
      'M50 98V83M2 50H17',
      1.2,
    );
  }

  /// The sheet's four corners are folded in one after another, each turning
  /// about its crease and landing with the new colour up.
  @override
  Widget change(TileChange c) {
    const step = .2, len = .4;
    final was = c.from, now = c.to;
    Color fill(TileFace f) => f.blank ? f.palette.blank : f.f;
    final p = [
      for (var j = 0; j < 4; j++) ((c.t - j * step) / len).clamp(0.0, 1.0),
    ];
    void flaps(Canvas canvas) {
      final before = TileCanvas(canvas, was, material: material);
      final after = TileCanvas(canvas, now, material: material);
      final f = fill(now);
      for (var j = 0; j < 4; j++) {
        final (a, b, d, _, _) = _folds[j];
        if (p[j] >= .08) {
          after.fill(poly([a, b, d]), now.x || now.blank ? f : shade(f, .08));
        }
      }
      for (var j = 0; j < 4; j++) {
        final (a, b, d, m, turn) = _folds[j];
        if (p[j] <= 0) continue;
        final s = 1 - 2 * Curves.easeInOut.transform(p[j]);
        final r = turn * pi / 180;
        canvas.save();
        canvas.translate(m.dx, m.dy);
        canvas.rotate(r);
        canvas.scale(s == 0 ? .001 : s, 1);
        canvas.rotate(-r);
        canvas.translate(-m.dx, -m.dy);
        final tri = poly([a, b, d]);
        if (s > 0) {
          final pf = fill(was);
          before.fill(tri, _crease(pf, was.i, j));
          before.line(tri, was.blank ? was.palette.faint : shade(pf, .3), 1.5);
        } else {
          after.fill(tri, _crease(f, now.i, j));
          after.line(tri, shade(f, .3), 1);
        }
        canvas.restore();
      }
    }

    return SizedBox.square(
      dimension: now.size,
      child: Stack(
        children: [
          c.face(was, letter: false),
          Positioned.fill(child: CustomPaint(painter: _Box(flaps))),
          // the letter takes its new colour corner by corner
          for (var j = 0; j < 4; j++)
            _part(
              j == 0 || j == 3 ? 0 : 50,
              j < 2 ? 0 : 50,
              j == 0 || j == 3 ? 50 : 100,
              j < 2 ? 50 : 100,
              c.face(
                Curves.easeInOut.transform(p[j]) < .5 ? was : now,
                body: false,
              ),
            ),
        ],
      ),
    );
  }
}

// ---------- 12 split flap ----------

class _SplitFlap extends TileStyle {
  const _SplitFlap();
  @override
  int get number => 12;
  @override
  String get material => 'matte';
  @override
  bool get turnsOver => false;

  @override
  TileLetter letter(TileFace f) =>
      TileLetter(size: 54, markY: f.blank ? 82 : 80);

  /// The stack of flaps behind, the same under every face.
  void _stack(TileCanvas t) {
    for (final (x, y, w) in const [(11.0, 93.5, 78.0), (7.0, 90.0, 86.0)]) {
      final leaf = rrect(x, y, w, 9, 5);
      t.fill(leaf, t.face.palette.bg);
      t.line(leaf, t.face.palette.faint, 1.8);
    }
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, p = face.palette;
    _stack(t);
    final leaf = rrect(3, 3, 94, 94, 9);
    t.fill(leaf, f);
    t.clip(leaf, () => t.rect(3, 3, 94, 47, 0, away(f, face.i, .12)));
    // the seam stops short of the letter
    t.rect(3, 48.7, 19, 2.6, 0, p.bg);
    t.rect(78, 48.7, 19, 2.6, 0, p.bg);
    t.rect(0, 42, 7, 16, 2, p.faint);
    t.rect(93, 42, 7, 16, 2, p.faint);
    if (face.g) t.circle(14, 14, 4, face.i);
    if (face.g || face.y) t.circle(86, 14, 4, face.i);
    t.line(svg('M16 89H34M66 89H84'), _detail(face), 1.6, opacity: .8);
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    _stack(t);
    _card(t, 3, 9);
    t.rect(3, 48.9, 19, 2.2, 0, p.faint);
    t.rect(78, 48.9, 19, 2.2, 0, p.faint);
    t.rect(0, 42, 7, 16, 2, p.faint);
    t.rect(93, 42, 7, 16, 2, p.faint);
  }

  /// The old top half falls about the middle seam and uncovers the new top;
  /// the new bottom half then drops into place.
  @override
  Widget change(TileChange c) {
    final t = c.t, size = c.to.size;
    final neu = c.face(c.to), old = c.face(c.from);
    Widget turned(Widget child, double degrees) => Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 64 / (260 * size))
        ..rotateX(degrees * pi / 180),
      child: child,
    );
    // a half of a leaf, without the stack below y 97
    Widget top(Widget w) => _part(-10, -10, 110, 50, w);
    Widget bottom(Widget w) => _part(-10, 50, 110, 97, w);

    Widget? falling, landing;
    if (t < .45) {
      final q = const Cubic(.5, 0, 1, 1).transform(t / .45);
      final k = 1 - .25 * q;
      falling = turned(
        top(
          ColorFiltered(
            colorFilter: ColorFilter.matrix([
              k, 0, 0, 0, 0, //
              0, k, 0, 0, 0,
              0, 0, k, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: old,
          ),
        ),
        -90 * q,
      );
    } else {
      final a = t < .82
          ? 90 - 90 * const Cubic(.4, 0, 1, 1).transform((t - .45) / .37)
          : t < .91
          ? 16 * Curves.easeOut.transform((t - .82) / .09)
          : 16 - 16 * Curves.easeIn.transform(span(t, .91, 1));
      landing = turned(bottom(neu), a);
    }
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          _part(-10, 97, 110, 110, c.face(c.from, letter: false)),
          top(neu),
          if (t < .82) bottom(old),
          ?falling,
          ?landing,
        ],
      ),
    );
  }
}

// ---------- 13 scratch card ----------

/// The strokes of one tile's scratching: three broad ones that clear the
/// middle, then stray ones at much the same angle.
class _Scratches {
  factory _Scratches(int seed) {
    if (_made.length > 500) _made.clear();
    return _made[seed] ??= _Scratches._(seed);
  }

  _Scratches._(int seed) {
    final r = rnd(seed * 48271 % 2147483646 + 1);
    for (var n = 0; n < 4; n++) {
      r();
    }
    final a = r() * pi;
    Offset pt(double u, double v, double t) =>
        Offset(50 + u * cos(t) - v * sin(t), 50 + u * sin(t) + v * cos(t));
    Path stroke(double v, double from, double to, double t) {
      final path = Path();
      for (var j = 0; j <= 4; j++) {
        final o = pt(from + (to - from) * j / 4, v + (r() - .5) * 7, t);
        j == 0 ? path.moveTo(o.dx, o.dy) : path.lineTo(o.dx, o.dy);
      }
      return path;
    }

    for (var j = 0; j < 3; j++) {
      final x = 34 + r() * 9, y = 34 + r() * 9, s = j.isOdd ? -1 : 1;
      final path = stroke(
        const [-20.0, 0.0, 20.0][j] + (r() - .5) * 5,
        -x * s,
        y * s,
        a,
      );
      strokes.add((path, 23 + r() * 4));
    }
    for (var j = 0; j < 7; j++) {
      final x = 30 + r() * 30, y = 30 + r() * 30, s = j.isOdd ? -1 : 1;
      final v = (r() - .5) * 84;
      final turn = a + (r() - .5) * .7;
      final path = stroke(v, -x * s, y * s, turn);
      strokes.add((path, 3 + r() * 7));
    }
    for (var n = 0; n < 12; n++) {
      final t = r() * 6.283, h = 36 + r() * 10;
      r(); // (drawn and not used in the mockup, so the sequence matches)
      final l = 2 + r() * 7;
      final x = 50 + h * cos(t), y = 50 + h * sin(t);
      final dx = l * cos(a + (r() - .5) * .6);
      final dy = l * sin(a + (r() - .5) * .6);
      flecks
        ..moveTo(x, y)
        ..relativeLineTo(dx, dy);
    }
    for (var n = 0; n < 7; n++) {
      final t = r() * 6.283, h = 35 + r() * 11;
      crumbs.add((50 + h * cos(t), 50 + h * sin(t), .8 + r() * 1.3));
    }
  }

  static final _made = <int, _Scratches>{};

  final strokes = <(Path, double)>[];
  final flecks = Path();
  final crumbs = <(double, double, double)>[];
}

class _ScratchCard extends TileStyle {
  const _ScratchCard();
  @override
  int get number => 13;
  @override
  String get material => 'paper-photo';

  @override
  TileLetter letter(TileFace f) =>
      TileLetter(markY: f.blank ? 82 : 80, patch: true);

  Color _foil(TileFace f) => f.palette.dark ? tileFoilDark : tileFoilLight;

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, foil = _foil(face);
    final s = _Scratches(face.seed);
    t.fill(rrect(0, 0, 100, 100, 14), foil, mat: 'brushed', grainAt: .26);
    _gleam(t, 'M7 30V15Q7 7 15 7H30', 3.5, .6);
    _under(t, 'M70 95H86Q95 95 95 86V70', 3);
    final middle = oval(50, 51, 31, 34);
    t.clip(rrect(4, 4, 92, 92, 10), () {
      for (final (path, w) in s.strokes) {
        t.line(path, f, w);
      }
      t.fill(middle, f, raw: true);
      // the paper of what was uncovered
      final (side, a, _) = grain(face);
      final shader = TileImages.instance.shader(material, side);
      if (shader == null) return;
      final canvas = t.canvas;
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(0, 0, 0, a));
      final mask = Paint()..color = tileLight;
      canvas.drawPath(middle, mask);
      for (final (path, w) in s.strokes) {
        canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = w
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = mask.color,
        );
      }
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()
          ..shader = shader
          ..blendMode = BlendMode.srcIn,
      );
      canvas.restore();
    });
    t.line(s.flecks, foil, 1.6);
    for (final (x, y, r) in s.crumbs) {
      t.circle(x, y, r, lit(foil, .25), raw: true);
    }
    void spark(double x, double y) => t.piece(
      x,
      y,
      Pose.at(face.part(.6, .4), _pop, _popAt),
      () => t.fill(
        svg(
          'M$x ${y - 8}l2.2 5.8l5.8 2.2l-5.8 2.2l-2.2 5.8l-2.2-5.8'
          'l-5.8-2.2l5.8-2.2z',
        ),
        mix(f, face.i, .85),
      ),
    );
    if (face.g) {
      spark(17, 18);
      spark(83, 79);
    }
    if (face.y) spark(83, 18);
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    _card(t, 1, 14);
    final panel = rrect(7, 7, 86, 86, 9);
    t.fill(
      panel,
      mix(p.blank, _foil(t.face), p.dark ? .02 : .17),
      mat: 'brushed',
      grainAt: p.dark ? .02 : null,
    );
    t.line(panel, t.face.ink, 1.4);
    t.line(svg('M15 38L38 15M62 85L85 62'), lit(p.blank, p.dark ? .14 : .8), 3);
    for (final (x, y) in const [
      (17.0, 83.0),
      (24.0, 83.0),
      (83.0, 17.0),
      (76.0, 17.0),
    ]) {
      t.circle(x, y, 1.6, t.face.ink);
    }
  }

  /// No new layer comes over: a coin takes the old one off stroke by stroke,
  /// and the new face is underneath.
  @override
  Widget change(TileChange c) {
    final s = _Scratches(c.removing ? c.from.seed : c.to.seed);
    final all = s.strokes.sublist(0, c.quick ? 5 : 7);
    return SizedBox.square(
      dimension: c.to.size,
      child: Stack(
        children: [
          c.face(c.to),
          if (c.t < 1)
            Opacity(
              opacity: 1 - span(c.t, .76, 1),
              child: _Scraped(
                strokes: [
                  for (var j = 0; j < all.length; j++)
                    (
                      all[j].$1,
                      j < 3 ? all[j].$2 + 7 : all[j].$2,
                      j < 3
                          ? span(c.t, j * .22, j * .22 + .34)
                          : span(c.t, .44 + (j - 3) * .09, .64 + (j - 3) * .09),
                    ),
                ],
                child: c.face(c.from),
              ),
            ),
        ],
      ),
    );
  }
}

/// [child] with the drawn part of [strokes] (path, width, how far) scraped out.
class _Scraped extends SingleChildRenderObjectWidget {
  const _Scraped({required this.strokes, required super.child});
  final List<(Path, double, double)> strokes;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderScraped(strokes);

  @override
  void updateRenderObject(BuildContext context, _RenderScraped r) =>
      r.strokes = strokes;
}

class _RenderScraped extends RenderProxyBox {
  _RenderScraped(this._strokes);
  List<(Path, double, double)> _strokes;
  set strokes(List<(Path, double, double)> v) {
    _strokes = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    canvas.saveLayer(offset & size, Paint());
    super.paint(context, offset);
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(size.width / 100, size.height / 100);
    for (final (path, width, drawn) in _strokes) {
      if (drawn <= 0) continue;
      final coin = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..blendMode = BlendMode.dstOut;
      for (final ui.PathMetric m in path.computeMetrics()) {
        canvas.drawPath(m.extractPath(0, m.length * drawn), coin);
      }
    }
    canvas.restore();
    canvas.restore();
  }
}

// ---------- 14 chatai weave ----------

class _Chatai extends TileStyle {
  const _Chatai();
  @override
  int get number => 14;
  @override
  String get material => 'wood';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) =>
      TileLetter(size: 44, markY: f.blank ? 82 : (f.y ? 74 : 71));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final deep = shade(f, face.palette.dark ? .45 : .4);
    // strip [i] of [n] lying across (h) slides in from the left, the others
    // from above
    void strip(bool h, int i, int n, VoidCallback body) => t.piece(
      0,
      0,
      Pose.at(
        face.part(h ? 0 : .2, .8, i: i, n: n, step: .02),
        h ? _from(-24, 0) : _from(0, -24),
      ),
      body,
    );
    if (face.g) {
      t.rect(0, 0, 100, 100, 6, deep);
      var hs = 0, vs = 0;
      for (var r = 0; r < 4; r++) {
        for (var c = 0; c < 4; c++) {
          final h = (r + c).isEven;
          final x = c * 25.0, y = r * 25.0;
          strip(h, h ? hs++ : vs++, 8, () {
            for (var n = 0; n < 3; n++) {
              final col = h
                  ? lit(f, n == 1 ? .28 : .08)
                  : shade(f, n == 1 ? 0 : .14);
              h
                  ? t.rect(x + .8, y + 1.4 + n * 7.9, 23.4, 6.2, 3, col)
                  : t.rect(x + 1.4 + n * 7.9, y + .8, 6.2, 23.4, 3, col);
            }
          });
        }
      }
    } else if (face.y) {
      t.rect(0, 0, 100, 100, 6, deep);
      t.clip(rrect(0, 0, 100, 100, 6), () {
        t.canvas.save();
        t.canvas.translate(50, 50);
        t.canvas.rotate(pi / 4);
        t.canvas.translate(-50, -50);
        for (var n = 0; n < 14; n++) {
          strip(
            n.isOdd,
            n ~/ 2,
            7,
            () =>
                t.rect(-33 + n * 12, -30, 10, 160, 4, n.isOdd ? f : lit(f, .3)),
          );
        }
        t.canvas.restore();
      });
    } else {
      t.rect(0, 0, 100, 100, 6, f);
      final c = mix(f, face.palette.faint, .6);
      var i = 0;
      for (final x in const [6, 17, 83, 94]) {
        strip(false, i++, 4, () => t.line(svg('M$x 3V97'), c, 2.4));
      }
      strip(true, 0, 1, () => t.line(svg('M3 9H97M3 91H97'), c, 2.4));
    }
    t.circle(50, 50, 34, f);
    t.ring(50, 50, 34, deep, 2.5);
    for (final y in const [1.0, 91.0]) {
      t.rect(
        1,
        y,
        98,
        8,
        2,
        face.x ? mix(f, face.palette.faint, .35) : shade(f, .22),
      );
      t.line(svg('M6 ${y + 4}H94'), lit(f, .4), 1.6, dash: const [3, 4]);
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 6);
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        final x = c * 25, y = r * 25;
        for (var n = 1; n < 3; n++) {
          _thread(
            t,
            (r + c).isEven
                ? 'M${x + 4} ${y + n * 8.3}h17'
                : 'M${x + n * 8.3} ${y + 4}v17',
            1.6,
          );
        }
      }
    }
    t.circle(50, 50, 34, t.face.palette.blank);
    t.ring(50, 50, 34, t.face.ink, 2);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(sx: 1.18, sy: .84), const Pose(sx: .86, sy: 1.15));
}

// ---------- 15 patang kite ----------

class _Kite extends TileStyle {
  const _Kite();
  @override
  int get number => 15;
  @override
  String get material => 'paper';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => TileLetter(
    y: 54,
    size: 44,
    markY: f.blank ? 82 : 73,
    patch: true,
    // with the grey kite's body
    tilt: f.x ? -7 : 0,
  );

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final k = svg('M50 0Q76 22 99 45Q78 70 50 93Q22 70 1 45Q24 22 50 0Z');
    final c = face.x ? mix(f, face.palette.faint, .8) : mix(f, i, .7);
    final seam = away(f, i, .2) == f ? f : shade(f, .16);
    t.canvas.save();
    if (face.x) {
      // the grey kite hangs a little askew
      t.canvas.translate(50, 50);
      t.canvas.rotate(-7 * pi / 180);
      t.canvas.translate(-50, -50);
    }
    t.fill(k, f);
    t.clip(k, () {
      if (face.g) {
        t.rect(0, 0, 100, 17, 0, mix(f, i, .3));
        t.rect(0, 82, 100, 20, 0, mix(f, i, .3));
      }
      if (face.y) {
        t.fill(svg('M0 0H17V100H0ZM83 0H100V100H83Z'), mix(f, i, .25));
      }
      t.line(k, seam, 11, opacity: .6);
      t.line(
        svg('M50 5Q74 24 93 45Q74 68 50 87Q26 68 7 45Q26 24 50 5Z'),
        shade(f, .3),
        1,
        dash: const [7, 2.5],
      );
      t.line(svg('M50 2V21M50 84V92'), lit(f, .35), 7, opacity: .8);
    });
    t.line(svg('M50 1V22M50 83V92'), c, 3);
    t.line(svg('M2 45Q50 -3 98 45'), c, 3.4);
    t.line(svg('M7 42Q50 -5 93 42'), lit(f, .45), 1.1);
    t.line(svg('M46 18l8 7M54 18l-8 7'), shade(f, .45), 1.5);
    t.fill(svg('M1 45l9-5v10zM99 45l-9-5v10zM50 93l-6-9h12z'), shade(f, .22));
    t.fill(svg(face.x ? 'M50 93L44 100H56Z' : 'M50 92L37 103H63Z'), f);
    t.canvas.restore();
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(svg('M50 1Q76 22 99 45Q78 70 50 93Q22 70 1 45Q24 22 50 1Z'));
    _thread(t, 'M50 3V22M50 83V92M3 45Q50 -2 97 45', 2.4);
    _thread(t, 'M46 18l8 7M54 18l-8 7', 1.4);
    t.sheet(svg('M50 93L40 99.5H60Z'));
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      TileGesture.body(
        t,
        const [Pose(r: -15), Pose(r: 9), Pose(r: -4), Pose.rest],
        offsets: const [0, .4, .72, 1],
        origin: const Alignment(0, -.4),
        curve: Curves.easeInOut,
      );
}

// ---------- 16 diya ----------

class _Diya extends TileStyle {
  const _Diya();
  @override
  int get number => 16;
  @override
  String get material => 'leather-021';

  static const _bowl = 'M2 30Q50 40 98 30Q99 92 50 99Q1 92 2 30Z';

  @override
  TileLetter letter(TileFace f) =>
      TileLetter(y: 65, size: 42, markY: f.blank ? 82 : 87);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final dot = mix(f, i, .7);
    Pose popped(int k, int n) =>
        // by hand the flame is all there is time for
        face.quick && !face.x
        ? Pose.rest
        : Pose.at(face.part(.3, .7, i: k, n: n), _pop, _popAt);
    void flame(double s) {
      t.canvas.save();
      t.canvas.translate(50, 33);
      t.canvas.scale(s);
      t.piece(
        0,
        0,
        Pose.at(
          face.part(0, 1),
          [
            const Pose(s: .2).boosted(),
            const Pose(sx: .8, sy: 1.45).boosted(),
            const Pose(sx: 1.15, sy: .88).boosted(),
            Pose.rest,
          ],
          const [0, .45, .75, 1],
        ),
        () {
          t.fill(
            svg(
              'M0 -36C10 -22 15 -15 13 -8C11 3 -11 3 -13 -8'
              'C-15 -16 -3 -22 0 -36Z',
            ),
            f,
          );
          t.fill(
            svg('M0 -17C5 -11 7 -7 5 -3C3 1 -3 1 -5 -3C-6 -8 -1 -10 0 -17Z'),
            lit(f, .6),
          );
        },
      );
      t.canvas.restore();
    }

    void dots(List<double> xs) {
      for (var k = 0; k < xs.length; k++) {
        final x = xs[k], y = x == 34 || x == 66 ? 32.0 : 30.0;
        t.piece(x, y, popped(k, xs.length), () => t.circle(x, y, 2.6, dot));
      }
    }

    if (face.g) {
      t.piece(
        50,
        18,
        Pose.at(face.part(.1, .9), [const Pose(s: .3).boosted(), Pose.rest]),
        () => t.circle(50, 18, 22, f, opacity: .25),
      );
    }
    t.fill(svg(_bowl), f);
    t.line(svg('M9 34Q50 42 91 34'), mix(f, i, .45), 2.4);
    if (face.g) {
      flame(.92);
      dots(const [18, 34, 66, 82]);
    }
    if (face.y) {
      flame(.6);
      dots(const [34, 66]);
    }
    if (face.x) {
      t.piece(
        50,
        27.5,
        popped(0, 1),
        () => t.line(svg('M50 33V22'), face.palette.faint, 3.5),
      );
    }
    t.line(svg('M13 37Q50 46 87 37'), shade(f, .3), 1.6);
    t.line(svg('M50 34q-2-5 1-8'), lit(f, .6), 2.6);
    for (final x in const [24.0, 37.0, 63.0, 76.0]) {
      t.circle(x, x < 30 || x > 70 ? 42.5 : 44.5, 1.5, _detail(face));
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(svg(_bowl));
    _thread(t, 'M9 34Q50 43 91 34', 1.8);
    t.line(svg('M50 34q-2-6 1-13'), t.face.palette.faint, 3.2);
    for (final x in const [24.0, 37.0, 63.0, 76.0]) {
      t.circle(x, x < 30 || x > 70 ? 43 : 45, 1.7, t.face.ink);
    }
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(sx: .9, sy: 1.2), const Pose(sx: 1.08, sy: .93));
}

// ---------- 17 filling jar ----------

class _Jar extends TileStyle {
  const _Jar();
  @override
  int get number => 17;
  @override
  String get material => 'glass';

  @override
  TileLetter letter(TileFace f) => TileLetter(markY: f.blank ? 82 : 80);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final jar = rrect(3, 3, 94, 94, 26);
    t.line(jar, f, 5);
    t.clip(jar, () {
      // the liquid rises and its wave runs
      final rise = Pose.at(
        face.part(0, 1),
        [const Pose(y: 70).boosted(), const Pose(y: -5).boosted(), Pose.rest],
        const [0, .75, 1],
      );
      t.piece(50, 50, rise, () {
        if (face.x) {
          t.rect(0, 13, 100, 90, 0, f);
          return;
        }
        final y = face.g ? -12 : 19;
        t.piece(
          50,
          50,
          Pose.at(face.part(0, 1), [const Pose(x: -25).boosted(), Pose.rest]),
          () => t.fill(
            svg(
              'M-50 ${y}q12.5-9 25 0t25 0t25 0t25 0t25 0t25 0t25 0t25 0'
              'V120H-50Z',
            ),
            f,
          ),
        );
      });
    });
    if (face.g) {
      const bubbles = [(21.0, 24.0, 4.5), (29.0, 13.0, 2.5), (81.0, 80.0, 3.5)];
      for (var k = 0; k < 3; k++) {
        final (x, y, r) = bubbles[k];
        t.piece(
          x,
          y,
          Pose.at(face.part(.3, .7, i: k, n: 3, step: .1), _from(0, 14)),
          () => t.circle(x, y, r, away(f, i, .55)),
        );
      }
    }
    t.line(svg('M24 6H76M22 11H78'), _detail(face), 1.8, opacity: .75);
    _gleam(t, 'M11 70V32Q11 23 16 18');
    _gleam(t, 'M90 62V72', 3.5);
    _under(t, 'M20 90Q50 95 80 90');
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 3, 26);
    _thread(t, 'M24 9H76M27 15H73', 2);
    _sheen(t, 'M11 68V34Q11 27 15 22');
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(r: -13), const Pose(r: 9));
}

// ---------- 18 contour map ----------

class _Contour extends TileStyle {
  const _Contour();
  @override
  int get number => 18;
  @override
  String get material => 'paper';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => TileLetter(markY: f.blank ? 82 : 76);

  Path _ring(double cx, double cy, double radius, double s) => poly([
    for (var n = 0; n < 60; n++)
      () {
        final a = n / 60 * 2 * pi;
        final r =
            radius * (1 + .08 * sin(3 * a + s) + .04 * sin(5 * a + s * 2));
        return Offset(cx + r * cos(a), cy + r * sin(a));
      }(),
  ]);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final c = face.x ? mix(f, face.palette.faint, .65) : mix(f, face.i, .45);
    t.rect(0, 0, 100, 100, 16, f);
    // the lines in order, each with its middle
    final lines = <(Offset, Path)>[
      if (face.g)
        for (final (n, r) in const [40.0, 48.0, 57.0, 66.0].indexed)
          (const Offset(50, 50), _ring(50, 50, r, 1 + n * .25)),
      if (face.y) ...[
        for (final (n, r) in const [30.0, 42.0, 54.0, 66.0, 78.0].indexed)
          (const Offset(104, 104), _ring(104, 104, r, 2 + n * .3)),
        (const Offset(-4, -4), _ring(-4, -4, 22, 4)),
      ],
      if (face.x)
        (
          const Offset(50, 50),
          svg('M-2 14Q30 6 52 14T102 10M-2 89Q28 82 55 90T102 86'),
        ),
    ];
    t.clip(rrect(0, 0, 100, 100, 16), () {
      for (var i = 0; i < lines.length; i++) {
        final (at, path) = lines[i];
        t.piece(
          at.dx,
          at.dy,
          Pose.at(face.part(0, .8, i: i, n: lines.length, step: .07), [
            const Pose(s: .7, o: 0).boosted(),
            Pose.rest,
          ]),
          () => t.line(path, c, 2.2),
        );
      }
    });
    t.circle(50, 50, 32, f);
    t.line(svg('M33 1V14M67 86V99M1 62H12M88 38H99'), lit(f, .35), 2.2);
    t.line(svg('M35 1V14M69 86V99M1 64H12M88 40H99'), shade(f, .25), 1);
    t.fill(svg('M89 7l4 12l-4-3l-4 3z'), _detail(face, .7));
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 16);
    _thread(
      t,
      'M35 4Q50 -1 68 6M94 30Q100 50 92 70M66 94Q48 100 30 93M6 68Q1 50 8 32'
      'M2 20Q14 16 18 2M98 82Q86 84 82 98',
      1.6,
    );
    t.ring(50, 50, 37, t.face.ink, 1.6);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(s: 1.24), const Pose(s: .93));
}

// ---------- 19 punched ticket ----------

class _Ticket extends TileStyle {
  const _Ticket();
  @override
  int get number => 19;
  @override
  String get material => 'matte';
  @override
  bool get busy => true;

  static const _stub =
      'M5 3H95Q97 3 97 5V38A12 12 0 0 0 97 62V95Q97 97 95 97H5Q3 97 3 95V62'
      'A12 12 0 0 0 3 38V5Q3 3 5 3Z';

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(y: 45, size: 48)
      : TileLetter(y: f.marked ? 41 : 45, size: f.marked ? 46 : 48, markY: 68);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, p = face.palette;
    t.fill(svg(_stub), f);
    t.line(svg('M9 76H91'), mix(f, face.i, .4), 2, dash: const [3.5, 5]);
    // the punches come down one after another
    void punch(double x, double y, int i, int n, VoidCallback body) => t.piece(
      x,
      y,
      Pose.at(
        face.part(0, .65, i: i, n: n, step: .12),
        [const Pose(s: 2.2).boosted(), const Pose(s: .75).boosted(), Pose.rest],
        const [0, .65, 1],
        Curves.easeIn,
      ),
      body,
    );
    if (face.g) {
      for (var i = 0; i < 3; i++) {
        final x = const [27.0, 50.0, 73.0][i];
        final outer = ngon(x, 87, 8.5, 10, -pi / 2);
        final inner = ngon(x, 87, 8.5 * .45, 10, -pi / 2);
        punch(
          x,
          87,
          i,
          3,
          () => t.fill(
            poly([for (var n = 0; n < 10; n++) n.isOdd ? inner[n] : outer[n]]),
            p.bg,
          ),
        );
      }
    }
    if (face.y) punch(50, 86, 0, 1, () => t.circle(50, 86, 6.5, p.bg));
    if (face.x) {
      punch(
        53,
        87,
        0,
        1,
        () => t.line(
          svg('M24 92L38 82M43 92L57 82M62 92L76 82'),
          mix(f, p.faint, .85),
          3,
        ),
      );
    }
    t.line(svg('M13 13H29M71 13H87'), mix(f, face.i, .45), 3);
    for (var n = 0; n < 8; n++) {
      t.circle(20 + n * 8.6, 4.5, 1.4, p.bg);
    }
    if (face.x) {
      t.line(
        svg(
          'M38 88V93M41 88V93M45 88V93M48 88V93M50 88V93M54 88V93'
          'M59 88V93M62 88V93',
        ),
        _detail(face),
        1.4,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(svg(_stub));
    _thread(t, 'M9 76H91', 2, const [3.5, 5]);
    _thread(t, 'M13 13H29M71 13H87', 3);
    for (var n = 0; n < 7; n++) {
      _thread(t, 'M${32 + n * 6} 83v8', n % 3 > 0 ? 1.4 : 2.6);
    }
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      TileGesture.body(
        t,
        const [Pose.rest, Pose(y: 4), Pose(y: -1), Pose.rest],
        offsets: const [0, .45, .75, 1],
      );
}
