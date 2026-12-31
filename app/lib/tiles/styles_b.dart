/// The styles 11-19 of the approved mockup: origami, split flap, scratch card,
/// chatai weave, patang kite, diya, filling jar, contour map, punched ticket.
/// The numbers and path strings are the mockup's, in its 100 unit box.
library;

import 'dart:math';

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

void _thread(TileCanvas t, String d, [double w = 2.2, List<double>? dash]) =>
    t.line(svg(d), t.face.ink, w, dash: dash);

void _card(TileCanvas t, double m, double r) =>
    t.sheet(rrect(m, m, 100 - 2 * m, 100 - 2 * m, r));

/// This tile's own small departures from the drawing: each call gives the next
/// one, from -[by] to [by], the same for the same seed. Take them in a fixed
/// order and never inside a piece's body, which is not run while it is hidden.
double Function(double by) _hand(TileFace f) {
  // (scrambled, so that seeds next to each other do not draw alike)
  final r = rnd(f.seed * 48271 % 2147483646 + 1);
  for (var n = 0; n < 4; n++) {
    r();
  }
  return (by) => (r() * 2 - 1) * by;
}

Path _seg(double x0, double y0, double x1, double y1) => Path()
  ..moveTo(x0, y0)
  ..lineTo(x1, y1);

Path _bend(double x0, double y0, double cx, double cy, double x1, double y1) =>
    Path()
      ..moveTo(x0, y0)
      ..quadraticBezierTo(cx, cy, x1, y1);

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

/// How one sheet came out: where the middle diamond meets each side, where its
/// four quarters meet, how far each flap catches the light and the dog ear.
class _Sheet {
  factory _Sheet(TileFace f) {
    final h = _hand(f);
    final top = 50 + h(4), right = 50 + h(4);
    final bottom = 50 + h(4), left = 50 + h(4);
    return _Sheet._(
      Offset(top, 0),
      Offset(100, right),
      Offset(bottom, 100),
      Offset(0, left),
      Offset(50 + h(4), 50 + h(4)),
      [
        for (final tone in const [.1, .0, .05, .02]) max(0.0, tone + h(.055)),
      ],
      26 + h(5),
    );
  }

  _Sheet._(
    this.top,
    this.right,
    this.bottom,
    this.left,
    this.centre,
    this.tones,
    this.ear,
  );

  final Offset top, right, bottom, left, centre;
  final List<double> tones;
  final double ear;

  /// A corner's flap: the corner and the two ends of its crease.
  (Offset, Offset, Offset) flap(int j) => switch (j) {
    0 => (Offset.zero, top, left),
    1 => (const Offset(100, 0), right, top),
    2 => (const Offset(100, 100), bottom, right),
    _ => (const Offset(0, 100), left, bottom),
  };

  /// A quarter of the middle diamond, the one against flap [j].
  Path quarter(int j) {
    final (_, a, b) = flap(j);
    return poly([centre, a, b]);
  }

  Path get diamond => poly([top, right, bottom, left]);

  /// The short creases from the corners and the sides, down to [under].
  Path creases(double under) {
    final path = Path();
    void seg(Offset a, Offset b) => path
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    for (var j = 0; j < 4; j++) {
      final (corner, a, b) = flap(j);
      seg(corner, (a + b) / 2);
    }
    seg(top, top + const Offset(0, 17));
    seg(right, right - const Offset(17, 0));
    seg(bottom, Offset(bottom.dx, under));
    seg(left, left + const Offset(17, 0));
    return path;
  }

  /// The flaps catch the light differently, away from the letter's colour.
  Color crease(Color f, Color i, int j) => away(f, i, tones[j]);
}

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
    final sheet = _Sheet(face);
    t.rect(0, 0, 100, 100, 2, face.x ? f : shade(f, .08));
    for (var j = 0; j < 4; j++) {
      t.fill(sheet.quarter(j), sheet.crease(f, face.i, j));
    }
    final c = face.x ? mix(f, face.palette.faint, .6) : shade(f, .3);
    final h = face.x ? mix(f, face.palette.faint, .25) : lit(f, .4);
    t.line(sheet.diamond, c, 1.6);
    t.line(_seg(sheet.top.dx + 1.5, 2, 98, sheet.right.dy - 1.5), h, 1);
    t.line(sheet.creases(92), c, 1.2);
    if (face.y) {
      // a dog ear more where the letter is misplaced
      final e = sheet.ear;
      t.fill(
        poly([const Offset(100, 0), Offset(100, e), Offset(100 - e, 0)]),
        face.palette.bg,
      );
      final ear = poly([
        Offset(100 - e, 0),
        Offset(100, e),
        Offset(104 - e, e - 4),
      ]);
      t.fill(ear, lit(f, .4));
      t.line(ear, c, 1);
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final sheet = _Sheet(t.face);
    _card(t, 1, 3);
    t.line(sheet.diamond, t.face.ink, 1.6);
    t.line(sheet.creases(83), t.face.ink, 1.2);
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
    final old = _Sheet(was), sheet = _Sheet(now);
    void flaps(Canvas canvas) {
      final before = TileCanvas(canvas, was, material: material);
      final after = TileCanvas(canvas, now, material: material);
      final f = fill(now);
      for (var j = 0; j < 4; j++) {
        final (a, b, d) = sheet.flap(j);
        if (p[j] >= .08) {
          after.fill(poly([a, b, d]), now.x || now.blank ? f : shade(f, .08));
        }
      }
      for (var j = 0; j < 4; j++) {
        final (a, b, d) = sheet.flap(j);
        final m = (b + d) / 2;
        if (p[j] <= 0) continue;
        final s = 1 - 2 * Curves.easeInOut.transform(p[j]);
        final r = atan2(d.dy - b.dy, d.dx - b.dx) + pi / 2;
        canvas.save();
        canvas.translate(m.dx, m.dy);
        canvas.rotate(r);
        canvas.scale(s == 0 ? .001 : s, 1);
        canvas.rotate(-r);
        canvas.translate(-m.dx, -m.dy);
        final tri = poly([a, b, d]);
        if (s > 0) {
          final pf = fill(was);
          before.fill(tri, old.crease(pf, was.i, j));
          before.line(tri, was.blank ? was.palette.faint : shade(pf, .3), 1.5);
        } else {
          after.fill(tri, sheet.crease(f, now.i, j));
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

  /// The strokes measured, once for all the frames of a scratch.
  late final lengths = [
    for (final (path, _) in strokes) path.computeMetrics().toList(),
  ];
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
    // the card's own foil: how far its light and shade run
    final h = _hand(face);
    final down = 30 + h(7), along = 30 + h(7), from = 70 + h(7);
    t.line(
      Path()
        ..moveTo(7, down)
        ..lineTo(7, 15)
        ..quadraticBezierTo(7, 7, 15, 7)
        ..lineTo(along, 7),
      lit(f, face.x && face.palette.dark ? .12 : .6),
      3.5,
      opacity: face.x ? .33 : .6,
      shine: true,
    );
    t.line(
      Path()
        ..moveTo(from, 95)
        ..lineTo(86, 95)
        ..quadraticBezierTo(95, 95, 95, 86)
        ..lineTo(95, 140 - from),
      shade(f, .3),
      3,
      opacity: .55,
    );
    final middle = oval(50, 51, 31, 34);
    t.clip(rrect(4, 4, 92, 92, 10), () {
      for (final (path, w) in s.strokes) {
        t.line(path, f, w);
      }
      t.fill(middle, f, raw: true);
      // the paper of what was uncovered
      final (side, a, _) = grain(face);
      final shader = TileImages.instance.shader(material, side, face.seed);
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
    void spark(double x0, double y0) {
      final x = x0 + h(3), y = y0 + h(3), turn = h(.4), r = 8 + h(1.2);
      final waist = r * .35;
      t.piece(
        x,
        y,
        Pose.at(face.part(.6, .4), _pop, _popAt),
        () => t.fill(
          poly([
            for (var n = 0; n < 8; n++)
              Offset(x, y) +
                  Offset.fromDirection(
                    turn + n * pi / 4 - pi / 2,
                    n.isEven ? r : waist,
                  ),
          ]),
          mix(f, face.i, .85),
        ),
      );
    }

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
    // where the light falls across this card, and how its dots were printed
    final h = _hand(t.face);
    final sheen = lit(p.blank, p.dark ? .14 : .8);
    final a = 38 + h(8), b = 62 + h(8);
    t.line(_seg(15, a, a, 15), sheen, 3);
    t.line(_seg(b, 85, 85, b), sheen, 3);
    for (final (x, y) in const [(17.0, 83.0), (83.0, 17.0)]) {
      final dx = h(1.5), dy = h(1.5), gap = (x < 50 ? 7 : -7) + h(1);
      t.circle(x + dx, y + dy, 1.6, t.face.ink);
      t.circle(x + dx + gap, y + dy + h(1), 1.6, t.face.ink);
    }
  }

  /// No new layer comes over: a coin takes the old one off stroke by stroke,
  /// and the new face is underneath.
  @override
  Widget change(TileChange c) {
    final s = _Scratches(c.removing ? c.from.seed : c.to.seed);
    final n = c.quick ? 5 : 7;
    return SizedBox.square(
      dimension: c.to.size,
      child: Stack(
        children: [
          c.face(c.to),
          if (c.t < 1)
            _Scraped(
              scratches: s,
              drawn: [
                for (var j = 0; j < n; j++)
                  j < 3
                      ? span(c.t, j * .22, j * .22 + .34)
                      : span(c.t, .44 + (j - 3) * .09, .64 + (j - 3) * .09),
              ],
              left: 1 - span(c.t, .76, 1),
              child: c.face(c.from),
            ),
        ],
      ),
    );
  }
}

/// [child] with the first strokes of [scratches] scraped out, each as far as
/// [drawn] says, and what is left of it seen through at [left].
class _Scraped extends SingleChildRenderObjectWidget {
  const _Scraped({
    required this.scratches,
    required this.drawn,
    required this.left,
    required super.child,
  });
  final _Scratches scratches;
  final List<double> drawn;
  final double left;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderScraped(this);

  @override
  void updateRenderObject(BuildContext context, _RenderScraped r) =>
      r.show(this);
}

class _RenderScraped extends RenderProxyBox {
  _RenderScraped(this._at);
  _Scraped _at;
  void show(_Scraped v) {
    _at = v;
    markNeedsPaint();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    canvas.saveLayer(
      offset & size,
      Paint()..color = Color.fromRGBO(0, 0, 0, _at.left),
    );
    super.paint(context, offset);
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(size.width / 100, size.height / 100);
    for (final (j, drawn) in _at.drawn.indexed) {
      if (drawn <= 0) continue;
      final (path, width) = _at.scratches.strokes[j];
      final coin = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = j < 3 ? width + 7 : width
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..blendMode = BlendMode.dstOut;
      if (drawn >= 1) {
        canvas.drawPath(path, coin);
        continue;
      }
      for (final m in _at.scratches.lengths[j]) {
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
    // the hand that wove it: no strip lies or is dyed quite like the next
    final j = _hand(face);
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
          final x = c * 25.0 + j(.7), y = r * 25.0 + j(.7);
          final dye = j(.07);
          final at = [for (var n = 0; n < 3; n++) 1.4 + n * 7.9 + j(.7)];
          strip(h, h ? hs++ : vs++, 8, () {
            for (var n = 0; n < 3; n++) {
              final col = h
                  ? lit(f, max(0, (n == 1 ? .28 : .08) + dye))
                  : shade(f, max(0, (n == 1 ? .02 : .14) + dye * .6));
              h
                  ? t.rect(x + .8, y + at[n], 23.4, 6.2, 3, col)
                  : t.rect(x + at[n], y + .8, 6.2, 23.4, 3, col);
            }
          });
        }
      }
    } else if (face.y) {
      t.rect(0, 0, 100, 100, 6, deep);
      t.clip(rrect(0, 0, 100, 100, 6), () {
        final turn = pi / 4 + j(.04), slide = j(6);
        t.canvas.save();
        t.canvas.translate(50, 50);
        t.canvas.rotate(turn);
        t.canvas.translate(-50 + slide, -50);
        for (var n = 0; n < 14; n++) {
          final x = -33 + n * 12 + j(.9), w = 10 + j(.9), dye = j(.08);
          strip(
            n.isOdd,
            n ~/ 2,
            7,
            () => t.rect(
              x,
              -30,
              w,
              160,
              4,
              n.isOdd ? lit(f, max(0, dye)) : lit(f, .3 + dye),
            ),
          );
        }
        t.canvas.restore();
      });
    } else {
      t.rect(0, 0, 100, 100, 6, f);
      final c = mix(f, face.palette.faint, .6);
      var i = 0;
      for (final x0 in const [6, 17, 83, 94]) {
        final top = x0 + j(1.8), foot = x0 + j(1.8);
        strip(false, i++, 4, () => t.line(_seg(top, 3, foot, 97), c, 2.4));
      }
      final over = 9 + j(1.8), under = 91 + j(1.8);
      strip(true, 0, 1, () {
        t.line(_seg(3, over, 97, over), c, 2.4);
        t.line(_seg(3, under, 97, under), c, 2.4);
      });
    }
    final disc = 34 + j(.8);
    t.circle(50, 50, disc, f);
    t.ring(50, 50, disc, deep, 2.5);
    for (final y in const [1.0, 91.0]) {
      t.rect(
        1,
        y,
        98,
        8,
        2,
        face.x ? mix(f, face.palette.faint, .35) : shade(f, .22),
      );
      t.line(
        _seg(7.5 + j(2.5), y + 4, 94, y + 4),
        lit(f, .4),
        1.6,
        dash: const [3, 4],
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 6);
    final j = _hand(t.face);
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        final x = c * 25, y = r * 25;
        for (var n = 1; n < 3; n++) {
          final from = 4.0 + j(1.5), to = 21.0 + j(1.5);
          final at = n * 8.3 + j(1.2);
          t.line(
            (r + c).isEven
                ? _seg(x + from, y + at, x + to, y + at)
                : _seg(x + at, y + from, x + at, y + to),
            t.face.ink,
            1.6,
          );
        }
      }
    }
    final disc = 34 + j(.8);
    t.circle(50, 50, disc, t.face.palette.blank);
    t.ring(50, 50, disc, t.face.ink, 2);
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
    // each kite is glued and tied by hand, and hangs its own way
    final h = _hand(face);
    final hang = h(2.2), bow = h(5), knot = 50 + h(3), lean = h(5);
    final half = 13 + h(2.5), over = 17 + h(3), under = 18 + h(3);
    final left = 17 + h(3), right = 17 + h(3);
    final stitch = [7 + h(1.5), 2.5 + h(.7)];
    t.canvas.save();
    t.canvas.translate(50, 50);
    // (the grey kite hangs a little askew)
    t.canvas.rotate(((face.x ? -7 : 0) + hang) * pi / 180);
    t.canvas.translate(-50, -50);
    t.fill(k, f);
    t.clip(k, () {
      if (face.g) {
        t.rect(0, 0, 100, over, 0, mix(f, i, .3));
        t.rect(0, 100 - under, 100, under + 2, 0, mix(f, i, .3));
      }
      if (face.y) {
        t.rect(0, 0, left, 100, 0, mix(f, i, .25));
        t.rect(100 - right, 0, right, 100, 0, mix(f, i, .25));
      }
      t.line(k, seam, 11, opacity: .6);
      t.line(
        svg('M50 5Q74 24 93 45Q74 68 50 87Q26 68 7 45Q26 24 50 5Z'),
        shade(f, .3),
        1,
        dash: stitch,
      );
      t.line(svg('M50 2V21M50 84V92'), lit(f, .35), 7, opacity: .8);
    });
    t.line(svg('M50 1V22M50 83V92'), c, 3);
    t.line(_bend(2, 45, 50, -3 + bow, 98, 45), c, 3.4);
    t.line(_bend(7, 42, 50, -5 + bow, 93, 42), lit(f, .45), 1.1);
    t.line(_seg(knot - 4, 18, knot + 4, 25), shade(f, .45), 1.5);
    t.line(_seg(knot + 4, 18, knot - 4, 25), shade(f, .45), 1.5);
    t.fill(svg('M1 45l9-5v10zM99 45l-9-5v10zM50 93l-6-9h12z'), shade(f, .22));
    final (y0, y1, w) = face.x ? (93.0, 100.0, half / 2) : (92.0, 103.0, half);
    t.fill(
      poly([
        Offset(50, y0),
        Offset(50 - w + lean, y1),
        Offset(50 + w + lean, y1),
      ]),
      f,
    );
    t.canvas.restore();
  }

  @override
  void paintBlank(TileCanvas t) {
    final h = _hand(t.face);
    final hang = h(2.2), bow = h(5), knot = 50 + h(3), lean = h(5);
    final half = 10 + h(2);
    t.canvas.save();
    t.canvas.translate(50, 50);
    t.canvas.rotate(hang * pi / 180);
    t.canvas.translate(-50, -50);
    t.sheet(svg('M50 1Q76 22 99 45Q78 70 50 93Q22 70 1 45Q24 22 50 1Z'));
    _thread(t, 'M50 3V22M50 83V92', 2.4);
    t.line(_bend(3, 45, 50, -2 + bow, 97, 45), t.face.ink, 2.4);
    t.line(_seg(knot - 4, 18, knot + 4, 25), t.face.ink, 1.4);
    t.line(_seg(knot + 4, 18, knot - 4, 25), t.face.ink, 1.4);
    t.sheet(
      poly([
        const Offset(50, 93),
        Offset(50 - half + lean, 99.5),
        Offset(50 + half + lean, 99.5),
      ]),
    );
    t.canvas.restore();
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
    // no two lamps burn or are stamped alike
    final h = _hand(face);
    final lean = h(.14), wide = 1 + h(.1), tall = 1 + h(.08), glow = 22 + h(2);
    final rim = 42 + h(2), fold = 46 + h(1.8), wick = h(3.5);
    final off = [for (var k = 0; k < 4; k++) (h(1.6), h(1.4), 2.6 + h(.45))];
    final stamp = [for (var k = 0; k < 4; k++) (h(2), h(1.3), 1.5 + h(.35))];
    Pose popped(int k, int n) =>
        // by hand the flame is all there is time for
        face.quick && !face.x
        ? Pose.rest
        : Pose.at(face.part(.3, .7, i: k, n: n), _pop, _popAt);
    void flame(double s) {
      t.canvas.save();
      t.canvas.translate(50, 33);
      t.canvas.rotate(lean);
      t.canvas.scale(s * wide, s * tall);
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
        final (dx, dy, r) = off[k];
        final x = xs[k] + dx;
        final y = (xs[k] == 34 || xs[k] == 66 ? 32.0 : 30.0) + dy;
        t.piece(x, y, popped(k, xs.length), () => t.circle(x, y, r, dot));
      }
    }

    if (face.g) {
      t.piece(
        50,
        18,
        Pose.at(face.part(.1, .9), [const Pose(s: .3).boosted(), Pose.rest]),
        () => t.circle(50, 18, glow, f, opacity: .25),
      );
    }
    t.fill(svg(_bowl), f);
    t.line(_bend(9, 34, 50, rim, 91, 34), mix(f, i, .45), 2.4);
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
        () => t.line(
          _bend(50, 33, 50, 27, 50 + wick, 22),
          face.palette.faint,
          3.5,
        ),
      );
    }
    t.line(_bend(13, 37, 50, fold, 87, 37), shade(f, .3), 1.6);
    t.line(_bend(50, 34, 48, 29, 51 + wick / 2, 26), lit(f, .6), 2.6);
    for (final (k, x) in const [24.0, 37.0, 63.0, 76.0].indexed) {
      final (dx, dy, r) = stamp[k];
      t.circle(x + dx, (x < 30 || x > 70 ? 42.5 : 44.5) + dy, r, _detail(face));
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final h = _hand(t.face);
    final rim = 43 + h(2), wick = h(4);
    t.sheet(svg(_bowl));
    t.line(_bend(9, 34, 50, rim, 91, 34), t.face.ink, 1.8);
    t.line(_bend(50, 34, 48, 28, 51 + wick, 21), t.face.palette.faint, 3.2);
    for (final x in const [24.0, 37.0, 63.0, 76.0]) {
      t.circle(
        x + h(2),
        (x < 30 || x > 70 ? 43 : 45) + h(1.3),
        1.7 + h(.35),
        t.face.ink,
      );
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
    // no two jars are filled quite level, nor catch the light the same
    final h = _hand(face);
    final level = h(3.5), from = -75 + h(25), crest = 9 + h(2.5);
    final tiltL = 13 + h(3.5), tiltR = 13 + h(3.5);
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
          t.fill(
            poly([
              Offset(0, tiltL),
              Offset(100, tiltR),
              const Offset(100, 103),
              const Offset(0, 103),
            ]),
            f,
          );
          return;
        }
        final y = (face.g ? -12 : 19) + level;
        t.piece(
          50,
          50,
          Pose.at(face.part(0, 1), [const Pose(x: -25).boosted(), Pose.rest]),
          () {
            final wave = Path()
              ..moveTo(from, y)
              ..relativeQuadraticBezierTo(12.5, -crest, 25, 0);
            // each hump the mirror of the one before (the mockup's `t`)
            for (var n = 1; n < 10; n++) {
              wave.relativeQuadraticBezierTo(
                12.5,
                n.isOdd ? crest : -crest,
                25,
                0,
              );
            }
            wave
              ..lineTo(from + 250, 120)
              ..lineTo(from, 120)
              ..close();
            t.fill(wave, f);
          },
        );
      });
    });
    if (face.g) {
      const bubbles = [(21.0, 24.0, 4.5), (29.0, 13.0, 2.5), (81.0, 80.0, 3.5)];
      for (var k = 0; k < 3; k++) {
        final (x0, y0, r0) = bubbles[k];
        final x = x0 + h(3.5), y = y0 + h(3.5), r = r0 + h(.9);
        t.piece(
          x,
          y,
          Pose.at(face.part(.3, .7, i: k, n: 3, step: .1), _from(0, 14)),
          () => t.circle(x, y, r, away(f, i, .55)),
        );
      }
    }
    t.line(_seg(24 + h(4), 6, 76 + h(4), 6), _detail(face), 1.8, opacity: .75);
    t.line(
      _seg(22 + h(4), 11, 78 + h(4), 11),
      _detail(face),
      1.8,
      opacity: .75,
    );
    final shine = lit(f, face.x && face.palette.dark ? .12 : .6);
    final glint = face.x ? .47 : .85;
    t.line(
      Path()
        ..moveTo(11, 68 + h(8))
        ..lineTo(11, 32)
        ..quadraticBezierTo(11, 23, 16, 18),
      shine,
      4.5,
      opacity: glint,
      shine: true,
    );
    final spot = 62 + h(8);
    t.line(
      _seg(90, spot, 90, spot + 10 + h(3)),
      shine,
      3.5,
      opacity: glint,
      shine: true,
    );
    t.line(
      _bend(20 + h(4), 90, 50, 95 + h(1.5), 80 + h(4), 90),
      shade(f, .3),
      4,
      opacity: .55,
    );
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    final h = _hand(t.face);
    _card(t, 3, 26);
    t.line(_seg(24 + h(4), 9, 76 + h(4), 9), t.face.ink, 2);
    t.line(_seg(27 + h(4), 15, 73 + h(4), 15), t.face.ink, 2);
    t.line(
      Path()
        ..moveTo(11, 66 + h(9))
        ..lineTo(11, 34)
        ..quadraticBezierTo(11, 27, 15, 22),
      lit(p.blank, p.dark ? .16 : .85),
      3.5,
      shine: true,
    );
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
    // every tile is another piece of the map: the same hills, seen elsewhere
    final h = _hand(face);
    final turn = h(pi);
    final near = Offset(50 + h(3), 50 + h(3));
    final far = Offset(104 + h(8), 104 + h(8));
    final knoll = Offset(-4 + h(5), -4 + h(5));
    // the lines in order, each with its middle
    final lines = <(Offset, Path)>[
      if (face.g)
        for (final (n, r) in const [40.0, 48.0, 57.0, 66.0].indexed)
          (near, _ring(near.dx, near.dy, r + h(1.5), 1 + n * .25 + turn)),
      if (face.y) ...[
        for (final (n, r) in const [30.0, 42.0, 54.0, 66.0, 78.0].indexed)
          (far, _ring(far.dx, far.dy, r + h(2.5), 2 + n * .3 + turn)),
        (knoll, _ring(knoll.dx, knoll.dy, 22 + h(3), 4 + turn)),
      ],
      if (face.x)
        (
          const Offset(50, 50),
          Path()
            ..moveTo(-2, 14 + h(4))
            ..quadraticBezierTo(30, 6 + h(6), 52, 14 + h(4))
            ..quadraticBezierTo(74, 22 + h(6), 102, 10 + h(4))
            ..moveTo(-2, 89 + h(4))
            ..quadraticBezierTo(28, 82 + h(6), 55, 90 + h(4))
            ..quadraticBezierTo(82, 98 + h(5), 102, 86 + h(4)),
        ),
    ];
    final needle = h(.45);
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
    t.canvas.save();
    t.canvas.translate(89, 15);
    t.canvas.rotate(needle);
    t.canvas.translate(-89, -15);
    t.fill(svg('M89 7l4 12l-4-3l-4 3z'), _detail(face, .7));
    t.canvas.restore();
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 16);
    // the sheet's scraps of line, turned and mirrored as this tile has them
    final h = _hand(t.face);
    final quarter = (h(2) + 2).floor();
    final flip = h(1) < 0 ? -1.0 : 1.0;
    final slant = h(.07), r = 37 + h(1.5);
    t.canvas.save();
    t.canvas.translate(50, 50);
    t.canvas.rotate(quarter * pi / 2 + slant);
    t.canvas.scale(flip * .97, .97);
    t.canvas.translate(-50, -50);
    _thread(
      t,
      'M35 4Q50 -1 68 6M94 30Q100 50 92 70M66 94Q48 100 30 93M6 68Q1 50 8 32'
      'M2 20Q14 16 18 2M98 82Q86 84 82 98',
      1.6,
    );
    t.canvas.restore();
    t.ring(50, 50, r, t.face.ink, 1.6);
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
    // each stub was printed a shade off register and punched by hand
    final h = _hand(face);
    final tear = 10.5 + h(2.5), holes = h(2.5);
    final dx = h(2), dy = h(1.4);
    t.line(_seg(tear, 76, 91, 76), mix(f, face.i, .4), 2, dash: const [3.5, 5]);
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
        final x = const [27.0, 50.0, 73.0][i] + h(2.2);
        final y = 86.5 + h(1.8), turn = -pi / 2 + h(.35);
        final outer = ngon(x, y, 8.5, 10, turn);
        final inner = ngon(x, y, 8.5 * .45, 10, turn);
        punch(
          x,
          y,
          i,
          3,
          () => t.fill(
            poly([for (var n = 0; n < 10; n++) n.isOdd ? inner[n] : outer[n]]),
            p.bg,
          ),
        );
      }
    }
    if (face.y) {
      final x = 50 + h(9), y = 86 + h(2), r = 6.5 + h(.6);
      punch(x, y, 0, 1, () => t.circle(x, y, r, p.bg));
    }
    if (face.x) {
      final strike = Path();
      final slide = h(4), rise = h(1.2);
      for (final x in const [24.0, 43.0, 62.0]) {
        final a = x + slide + h(1.5);
        strike
          ..moveTo(a, 92 + rise)
          ..lineTo(a + 14 + h(2), 82 + rise);
      }
      punch(53, 87, 0, 1, () => t.line(strike, mix(f, p.faint, .85), 3));
    }
    final head = mix(f, face.i, .45);
    t.line(_seg(13 + dx, 13 + dy, 29 + dx, 13 + dy), head, 3);
    t.line(_seg(71 + dx, 13 + dy, 87 + dx, 13 + dy), head, 3);
    for (var n = 0; n < 8; n++) {
      t.circle(20 + n * 8.6 + holes, 4.5, 1.4, p.bg);
    }
    if (face.x) {
      for (final x in const [38.0, 41.0, 45.0, 48.0, 50.0, 54.0, 59.0, 62.0]) {
        t.line(_seg(x, 88, x, 93), _detail(face), h(1) > 0 ? 2.2 : 1.1);
      }
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final h = _hand(t.face);
    final tear = 10.5 + h(2.5), dx = h(2), dy = h(1.4);
    final ink = t.face.ink;
    t.sheet(svg(_stub));
    t.line(_seg(tear, 76, 91, 76), ink, 2, dash: const [3.5, 5]);
    t.line(_seg(13 + dx, 13 + dy, 29 + dx, 13 + dy), ink, 3);
    t.line(_seg(71 + dx, 13 + dy, 87 + dx, 13 + dy), ink, 3);
    // its own number
    for (var n = 0; n < 7; n++) {
      final x = 32.0 + n * 6 + h(.8);
      t.line(_seg(x, 83, x, 91), ink, h(1) > .2 ? 2.6 : 1.3);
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
