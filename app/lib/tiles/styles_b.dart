/// The styles 11-19 of the approved mockup: origami, split flap, scratch card,
/// chatai weave, patang kite, diya, filling jar, contour map, punched ticket.
/// The numbers and path strings are the mockup's, in its 100 unit box.
library;

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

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

/// A flap of a fold: the paper as it lies before folding, and the crease it
/// turns about.
class _Flap {
  const _Flap(this.paper, this.a, this.b, {this.off = false});
  final List<Offset> paper;
  final Offset a, b;

  /// Whether it is paper already folded once, so that where it lay shows the
  /// sheet under it again.
  final bool off;

  /// Where it is as it turns about its crease: flat where it lay at [s] 1,
  /// folded over at -1.
  List<Offset> turned(double s) {
    final d = (b - a) / (b - a).distance;
    return [
      for (final p in paper)
        () {
          final v = p - a;
          final along = d * (v.dx * d.dx + v.dy * d.dy);
          return a + along + (v - along) * s;
        }(),
    ];
  }

  /// What presses a drawing towards the crease, to [s] of its width.
  Matrix4 pressed(double s) {
    final turn = atan2(b.dy - a.dy, b.dx - a.dx);
    return Matrix4.identity()
      ..translateByDouble(a.dx, a.dy, 0, 1)
      ..rotateZ(turn)
      ..scaleByDouble(1, s, 1, 1)
      ..rotateZ(-turn)
      ..translateByDouble(-a.dx, -a.dy, 0, 1);
  }

  /// Where it lies once folded over its crease.
  List<Offset> get folded => turned(-1);
}

/// How one sheet is folded: one of four folds, turned (and mirrored) as this
/// tile has it, each creased a little by hand. The unassigned face shows the
/// creases of the fold to come.
class _Sheet {
  factory _Sheet(TileFace f) {
    // (by the tile's own place, so that every colour of it creases alike)
    final r = rnd(f.place * 48271 % 2147483646 + 1);
    for (var n = 0; n < 4; n++) {
      r();
    }
    double h(double by) => (r() * 2 - 1) * by;
    final fold = f.pick(4, 1);
    final turn = f.pick(4, 2), mirror = f.pick(2, 3) == 1;
    Offset at(double x, double y) {
      if (mirror) x = 100 - x;
      for (var k = 0; k < turn; k++) {
        (x, y) = (100 - y, x);
      }
      return Offset(x, y);
    }

    final flaps = <_Flap>[];
    final short = <(Offset, Offset)>[];
    Offset? centre;
    switch (fold) {
      // blintz: the four corners to the middle
      case 0:
        final top = 50 + h(4), right = 50 + h(4);
        final bottom = 50 + h(4), left = 50 + h(4);
        final t = Offset(top, 0), rt = Offset(100, right);
        final bt = Offset(bottom, 100), l = Offset(0, left);
        centre = Offset(50 + h(4), 50 + h(4));
        for (final (corner, a, b) in [
          (Offset.zero, t, l),
          (const Offset(100, 0), rt, t),
          (const Offset(100, 100), bt, rt),
          (const Offset(0, 100), l, bt),
        ]) {
          flaps.add(_Flap([corner, a, b], a, b));
          short.add((corner, (a + b) / 2));
        }
        short.addAll([
          (t, t + const Offset(0, 15)),
          (rt, rt - const Offset(15, 0)),
          (bt, bt - const Offset(0, 8)),
          (l, l + const Offset(15, 0)),
        ]);
      // gate fold: two sides to meet in the middle
      case 1:
        final meet = 50 + h(3);
        final a = meet / 2, b = (100 + meet) / 2;
        flaps
          ..add(
            _Flap(
              [at(0, 0), at(a, 0), at(a, 100), at(0, 100)],
              at(a, 0),
              at(a, 100),
            ),
          )
          ..add(
            _Flap(
              [at(b, 0), at(100, 0), at(100, 100), at(b, 100)],
              at(b, 0),
              at(b, 100),
            ),
          );
        // then their four inner corners turned back, to open a window
        final c = 25 + h(2.5);
        for (final y in [0.0, 100.0]) {
          for (final x in [meet - c, meet + c]) {
            flaps.add(
              _Flap(
                [at(meet, y), at(x, y), at(meet, y == 0 ? c : 100 - c)],
                at(x, y),
                at(meet, y == 0 ? c : 100 - c),
                off: true,
              ),
            );
          }
        }
      // kite base: two sides to the diagonal, then the point
      case 2:
        final k = 41.4 + h(.8);
        flaps
          ..add(_Flap([at(0, 100), at(0, 0), at(k, 0)], at(0, 100), at(k, 0)))
          ..add(
            _Flap(
              [at(0, 100), at(100, 100), at(100, 100 - k)],
              at(0, 100),
              at(100, 100 - k),
            ),
          )
          ..add(
            _Flap(
              [at(k, 0), at(100, 0), at(100, 100 - k)],
              at(k, 0),
              at(100, 100 - k),
            ),
          );
        short.add((at(0, 100), at(100, 0)));
      // envelope: a third up, a third down, its corners back to a point
      default:
        final t = 100 / 3 + h(1.6), b = 100 - t;
        flaps
          ..add(
            _Flap(
              [at(0, b), at(100, b), at(100, 100), at(0, 100)],
              at(0, b),
              at(100, b),
            ),
          )
          ..add(
            _Flap(
              [at(0, 0), at(100, 0), at(100, t), at(0, t)],
              at(0, t),
              at(100, t),
            ),
          );
        // the top flap now lies from t down to 2t
        final c = 29 + h(3);
        for (final (x, to) in [(0.0, c), (100.0, 100 - c)]) {
          flaps.add(
            _Flap(
              [at(x, 2 * t), at(to, 2 * t), at(x, t + 3)],
              at(to, 2 * t),
              at(x, t + 3),
              off: true,
            ),
          );
        }
        short.addAll([
          (at(0, b), at(17 + h(3), 100)),
          (at(100, b), at(83 + h(3), 100)),
        ]);
    }
    return _Sheet._(fold, flaps, short, centre, [
      for (final tone in const [.11, .0, .065, .03]) max(0.0, tone + h(.045)),
    ], 24 + h(7));
  }

  _Sheet._(
    this.fold,
    this.flaps,
    this.short,
    this.centre,
    this.tones,
    this.ear,
  );

  final int fold;
  final List<_Flap> flaps;

  /// The creases that are no hinge.
  final List<(Offset, Offset)> short;

  /// Where the blintz's four flaps meet.
  final Offset? centre;
  final List<double> tones;
  final double ear;

  /// Where flap [j] lies folded.
  List<Offset> lies(int j) => switch (centre) {
    final c? => [c, flaps[j].a, flaps[j].b],
    _ => flaps[j].folded,
  };

  /// The creases to see: each hinge, and the short ones.
  Path get creases {
    final path = Path();
    void seg(Offset a, Offset b) => path
      ..moveTo(a.dx, a.dy)
      ..lineTo(b.dx, b.dy);
    for (final flap in flaps) {
      seg(flap.a, flap.b);
    }
    for (final (a, b) in short) {
      seg(a, b);
    }
    return path;
  }

  /// The edges of the folded paper.
  Path get edges {
    final path = Path();
    for (var j = 0; j < flaps.length; j++) {
      path.addPolygon(lies(j), true);
    }
    return path;
  }

  /// The flaps catch the light differently, away from the letter's colour.
  Color tone(Color f, Color i, int j) => away(f, i, tones[j % 4]);

  /// The whole tile but the middle, where the letter is.
  static final clear = Path()
    ..fillType = PathFillType.evenOdd
    ..addRect(const Rect.fromLTWH(-2, -2, 104, 104))
    ..addOval(Rect.fromCircle(center: const Offset(50, 50), radius: 23));
}

/// Clips to pieces of a fold, given in the 100 unit box.
class _Folded extends CustomClipper<Path> {
  const _Folded(this.pieces);
  final List<List<Offset>> pieces;

  @override
  Path getClip(Size size) {
    final path = Path();
    for (final piece in pieces) {
      path.addPolygon([for (final p in piece) p * (size.width / 100)], true);
    }
    return path;
  }

  // (the flaps turn: it is another shape at every frame)
  @override
  bool shouldReclip(_Folded old) => true;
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
    for (var j = 0; j < sheet.flaps.length; j++) {
      final flap = sheet.flaps[j];
      if (flap.off) t.fill(poly(flap.paper), face.x ? f : shade(f, .08));
      t.fill(poly(sheet.lies(j)), sheet.tone(f, face.i, j));
    }
    final c = face.x ? mix(f, face.palette.faint, .6) : shade(f, .3);
    final h = face.x ? mix(f, face.palette.faint, .25) : lit(f, .4);
    t.clip(_Sheet.clear, () {
      t.line(sheet.edges, c, 1.5);
      t.line(sheet.creases, c, 1.2);
      // the light along the top of each fold
      t.line(sheet.edges.shift(const Offset(1, 1.2)), h, .9, opacity: .45);
    });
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
    _card(t, 1, 3);
    t.clip(_Sheet.clear, () => t.line(_Sheet(t.face).creases, t.face.ink, 1.4));
  }

  /// How far each of [n] flaps is through its fold at [t] of the change.
  static List<double> _folds(double t, int n) {
    final len = n > 4 ? .34 : (n > 3 ? .4 : (n == 3 ? .46 : .6));
    final step = (1 - len) / (n - 1);
    return [for (var j = 0; j < n; j++) ((t - j * step) / len).clamp(0.0, 1.0)];
  }

  @override
  bool get paintsChange => true;

  @override
  void paintChange(TileCanvas from, TileCanvas to, double t) {
    final was = from.face, now = to.face;
    final sheet = _Sheet(now), n = sheet.flaps.length;
    final p = _folds(t, n);
    Color fill(TileFace f) => f.blank ? f.palette.blank : f.f;
    final f = fill(now), pf = fill(was);
    for (var j = 0; j < n; j++) {
      to.moved(
        null,
        seen: p[j] >= .08,
        () => to.fill(
          poly(sheet.flaps[j].paper),
          now.x || now.blank ? f : shade(f, .08),
        ),
      );
    }
    for (var j = 0; j < n; j++) {
      final flap = sheet.flaps[j];
      final over = _turn(p[j]);
      // the old side up, as it lay, then the new one, as it will lie: each is
      // pressed towards the crease it turns about
      from.moved(flap.pressed(over), seen: p[j] > 0 && over > 0, () {
        final paper = poly(flap.paper);
        from.fill(paper, sheet.tone(pf, was.i, j));
        from.line(paper, was.blank ? was.palette.faint : shade(pf, .3), 1.5);
      });
      to.moved(flap.pressed(-over), seen: p[j] > 0 && over <= 0, () {
        final paper = poly(flap.folded);
        to.fill(paper, sheet.tone(f, now.i, j));
        to.line(paper, now.blank ? now.palette.faint : shade(f, .3), 1);
      });
    }
  }

  /// The flaps are folded one after another, each turning about its own crease
  /// and landing with the new colour up.
  @override
  Widget change(TileChange c) {
    final was = c.from, now = c.to;
    final sheet = _Sheet(now), n = sheet.flaps.length;
    final p = _folds(c.t, n);
    return SizedBox.square(
      dimension: now.size,
      child: Stack(
        children: [
          c.face(was, letter: false),
          Positioned.fill(child: c.moving!),
          c.face(was, body: false),
          // the letter takes the colour of whatever paper is on top of it
          // (the small turn-backs never reach the letter)
          for (var j = 0; j < n; j++)
            if (p[j] > 0 && !sheet.flaps[j].off)
              ClipPath(
                clipper: _Folded([
                  sheet.flaps[j].turned(_turn(p[j])),
                  // and what it has uncovered
                  if (_turn(p[j]) < 0) sheet.flaps[j].paper,
                ]),
                child: c.face(_turn(p[j]) >= 0 ? was : now, body: false),
              ),
        ],
      ),
    );
  }

  /// How a flap stands at [p] of its fold: 1 flat where it lay, -1 folded.
  static double _turn(double p) => 1 - 2 * Curves.easeInOut.transform(p);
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
    // the plait this mat was woven in
    final way = face.pick(4);
    // strip [i] of [n] lying across (h) slides in from one side, the others
    // from above or below
    final fromX = face.pick(2, 1) == 0 ? -24.0 : 24.0;
    final fromY = face.pick(2, 2) == 0 ? -24.0 : 24.0;
    final first = face.pick(2, 3) == 0;
    void strip(bool h, int i, int n, VoidCallback body) => t.piece(
      0,
      0,
      Pose.at(
        face.part(h == first ? 0 : .2, .8, i: i, n: n, step: .02),
        h ? _from(fromX, 0) : _from(0, fromY),
      ),
      body,
    );
    // a basket of [n] by [n] blocks of [m] strands, one lying across and the
    // next down
    void basket(int n, int m, [double turn = 0, double grow = 1]) {
      final side = 100 / n;
      final gap = (side - 1.4) / m;
      var hs = 0, vs = 0;
      t.clip(rrect(0, 0, 100, 100, 6), () {
        t.canvas
          ..save()
          ..translate(50, 50)
          ..rotate(turn)
          ..scale(grow)
          ..translate(-50, -50);
        for (var r = 0; r < n; r++) {
          for (var c = 0; c < n; c++) {
            final h = (r + c).isEven;
            final x = c * side + j(.7), y = r * side + j(.7);
            final dye = j(.07);
            final at = [for (var k = 0; k < m; k++) 1.2 + k * gap + j(.7)];
            strip(h, h ? hs++ : vs++, (n * n + 1) ~/ 2, () {
              for (var k = 0; k < m; k++) {
                final mid = k == m ~/ 2;
                final col = h
                    ? lit(f, max(0, (mid ? .28 : .08) + dye))
                    : shade(f, max(0, (mid ? .02 : .14) + dye * .6));
                h
                    ? t.rect(x + .8, y + at[k], side - 1.6, gap - 1.7, 3, col)
                    : t.rect(x + at[k], y + .8, gap - 1.7, side - 1.6, 3, col);
              }
            });
          }
        }
        t.canvas.restore();
      });
    }

    // strips on the slant over the box, clipped to [to]
    void slant(double turn, double pitch, Path to) {
      final slide = j(6);
      t.clip(to, () {
        t.canvas
          ..save()
          ..translate(50, 50)
          ..rotate(turn)
          ..translate(-50 + slide, -50);
        final count = (168 / pitch).ceil();
        for (var n = 0; n < count; n++) {
          final x = -33 + n * pitch + j(.9), w = pitch - 2 + j(.9);
          final dye = j(.08);
          strip(
            n.isOdd,
            n ~/ 2,
            count ~/ 2,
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
    }

    if (face.g) {
      t.rect(0, 0, 100, 100, 6, deep);
      switch (way) {
        case 0:
          basket(4, 3);
        case 1:
          basket(5, 2);
        case 2:
          basket(3, 3);
        default:
          // the basket on the corner
          basket(4, 3, pi / 4, 1.45);
      }
    } else if (face.y) {
      t.rect(0, 0, 100, 100, 6, deep);
      final turn = pi / 4 + j(.04);
      final all = rrect(0, 0, 100, 100, 6);
      switch (way) {
        case 0:
          slant(turn, 12, all);
        case 1:
          slant(-turn, 17, all);
        case 2:
          // a chevron: the two halves lean against each other
          slant(turn, 13, rrect(0, 0, 50, 100, 0));
          slant(-turn, 13, rrect(50, 0, 50, 100, 0));
          t.still(() => t.line(_seg(50, 2, 50, 98), deep, 2));
        default:
          // chevrons the other way up
          slant(turn, 14, rrect(0, 0, 100, 50, 0));
          slant(-turn, 14, rrect(0, 50, 100, 50, 0));
          t.still(() => t.line(_seg(2, 50, 98, 50), deep, 2));
      }
    } else {
      t.rect(0, 0, 100, 100, 6, f);
      final c = mix(f, face.palette.faint, .6);
      var i = 0;
      final ups = switch (way) {
        1 => const [8, 20, 31, 69, 80, 92],
        3 => const [9, 91],
        _ => const [6, 17, 83, 94],
      };
      for (final x0 in ups) {
        final top = x0 + j(1.8), foot = x0 + j(1.8);
        strip(
          false,
          i++,
          ups.length,
          () => t.line(_seg(top, 3, foot, 97), c, way == 1 ? 1.8 : 2.4),
        );
      }
      final across = switch (way) {
        2 => const [12, 22, 78, 88],
        3 => const [9, 20, 30, 70, 80, 91],
        _ => const [9, 91],
      };
      final rows = [for (final y0 in across) y0 + j(1.8)];
      strip(true, 0, 1, () {
        for (final y in rows) {
          t.line(_seg(3, y, 97, y), c, way == 3 ? 1.8 : 2.4);
        }
      });
    }
    t.still(() {
      final disc = 34 + j(.8);
      t.circle(50, 50, disc, f);
      switch (face.pick(3, 4)) {
        case 0:
          t.ring(50, 50, disc, deep, 2.5);
        case 1:
          // a twisted cord round the middle
          t.ring(50, 50, disc, deep, 4);
          t.line(oval(50, 50, disc), lit(f, .4), 1.6, dash: const [3, 5]);
        default:
          t.ring(50, 50, disc, deep, 1.8);
          t.ring(50, 50, disc - 3.6, deep, 1.2);
      }
      // the mat's binding, at head and foot or down its sides
      final sides = face.pick(3, 5) == 0;
      final binding = face.x ? mix(f, face.palette.faint, .35) : shade(f, .22);
      for (final y in const [1.0, 91.0]) {
        final from = 7.5 + j(2.5);
        t.canvas.save();
        if (sides) {
          t.canvas
            ..translate(100, 0)
            ..rotate(pi / 2);
        }
        t.rect(1, y, 98, 8, 2, binding);
        t.line(
          _seg(from, y + 4, 94, y + 4),
          lit(f, .4),
          1.6,
          dash: const [3, 4],
        );
        t.canvas.restore();
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 6);
    final j = _hand(t.face);
    final way = t.face.pick(4);
    final n = way == 1 ? 5 : (way == 2 ? 3 : 4);
    final side = 100 / n;
    t.clip(rrect(3, 3, 94, 94, 5), () {
      t.canvas.save();
      if (way == 3) {
        t.canvas
          ..translate(50, 50)
          ..rotate(pi / 4)
          ..scale(1.45)
          ..translate(-50, -50);
      }
      for (var r = 0; r < n; r++) {
        for (var c = 0; c < n; c++) {
          final x = c * side, y = r * side;
          for (var k = 1; k < 3; k++) {
            final from = 4.0 + j(1.5), to = side - 4 + j(1.5);
            final at = k * side / 3 + j(1.2);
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
      t.canvas.restore();
    });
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
    tilt: f.x ? _askew(f) : 0,
  );

  /// How far a grey kite hangs to one side or the other.
  static double _askew(TileFace f) => f.pick(2, 4) == 0 ? -7 : 7;

  /// The tail, tied on below: a triangle, a fishtail or three ribbons.
  static List<Path> _tail(int way, double lean, double half, double y0) {
    final y1 = y0 + 8;
    final mid = 50 + lean;
    return switch (way) {
      0 => [
        poly([
          Offset(50, y0),
          Offset(mid - half, y1 + 3),
          Offset(mid + half, y1 + 3),
        ]),
      ],
      1 => [
        poly([
          Offset(50, y0),
          Offset(mid - half - 2, y1 + 5),
          Offset(mid, y1),
          Offset(mid + half + 2, y1 + 5),
        ]),
      ],
      _ => [
        for (var k = -1; k <= 1; k++)
          poly([
            Offset(50, y0 - 1),
            Offset(mid + k * half * .9 - 3.4, y1 + 5 - k.abs() * 1.5),
            Offset(mid + k * half * .9 + 3.4, y1 + 5 - k.abs() * 1.5),
          ]),
      ],
    };
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final k = svg('M50 0Q76 22 99 45Q78 70 50 93Q22 70 1 45Q24 22 50 0Z');
    final c = face.x ? mix(f, face.palette.faint, .8) : mix(f, i, .7);
    final seam = away(f, i, .2) == f ? f : shade(f, .16);
    // each kite is glued and tied by hand, and hangs its own way
    final h = _hand(face);
    final hang = h(4), bow = h(6), knot = 50 + h(3), lean = h(6);
    final half = 13 + h(2.5), over = 17 + h(3), under = 18 + h(3);
    final left = 17 + h(3), right = 17 + h(3);
    final stitch = [7 + h(1.5), 2.5 + h(.7)];
    // the pieces of coloured paper it was cut from
    final way = face.pick(4);
    t.canvas.save();
    t.canvas.translate(50, 50);
    // (the grey kite hangs a little askew)
    t.canvas.rotate(((face.x ? _askew(face) : 0) + hang) * pi / 180);
    t.canvas.translate(-50, -50);
    t.fill(k, f);
    t.clip(k, () {
      // a bright paper for the tips, and a deeper one, away from the letter's
      // colour, for whole halves
      final paper = mix(f, i, .45);
      final deep = away(f, i, face.x ? .22 : .4);
      void cut(List<double> xy, Color c) => t.fill(
        poly([for (var n = 0; n < xy.length; n += 2) Offset(xy[n], xy[n + 1])]),
        c,
      );
      if (face.g) {
        switch (way) {
          case 0:
            t.rect(0, 0, 100, over + 4, 0, paper);
            t.rect(0, 96 - under, 100, under + 6, 0, paper);
          case 1:
            // one half of another paper
            t.rect(0, 0, 50 + h(1), 100, 0, deep);
            t.circle(50, over - 14, 24, paper);
          case 2:
            // quarters, corner to corner
            t.rect(0, 0, 50, 45 + bow / 2, 0, deep);
            t.rect(50, 45 + bow / 2, 50, 60, 0, deep);
            cut([50, -2, 70, over, 30, over], paper);
          default:
            // a moon at the head and two stripes at the foot
            t.circle(50, over - 12, 26, paper);
            t.circle(50, over - 19, 22, f);
            cut([0, 70, 50, 86, 100, 70, 100, 77, 50, 93, 0, 77], paper);
            cut([0, 82, 50, 98, 100, 82, 100, 90, 50, 106, 0, 90], deep);
        }
      }
      if (face.y) {
        switch (way) {
          case 0:
            t.rect(0, 0, left + 4, 100, 0, paper);
            t.rect(96 - right, 0, right + 4, 100, 0, paper);
          case 1:
            // the lower half of another paper
            t.rect(0, 45 + bow / 2, 100, 60, 0, deep);
          case 2:
            // a diamond out of each side
            for (final x in [3.0, 97.0]) {
              t.fill(
                poly(ngon(x, 45, x < 50 ? left + 10 : right + 10, 4)),
                paper,
              );
            }
          default:
            // sashes across two shoulders
            cut([0, 36, 36, 0, 46, 0, 0, 46], paper);
            cut([100, 52, 100, 66, 66, 100, 52, 100], paper);
        }
      }
      if (face.x && way == 1) t.rect(0, 0, 50, 100, 0, deep);
      if (face.x && way == 2) t.rect(0, 45 + bow / 2, 100, 60, 0, deep);
      t.line(k, seam, 7, opacity: .6);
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
    for (final piece in _tail(
      face.pick(3, 2),
      lean,
      face.x ? half / 1.6 : half,
      face.x ? 92 : 91,
    )) {
      t.fill(piece, f);
    }
    // a patch of paper glued over a tear
    final patch = face.pick(4, 3);
    if (patch < 2) {
      t.canvas
        ..save()
        ..translate(patch == 0 ? 27 : 73, 62 + h(3))
        ..rotate(h(.5));
      final bit = rrect(-6, -5, 12, 10, 1.5);
      t.fill(bit, face.x ? mix(f, face.palette.faint, .5) : mix(f, i, .45));
      t.line(bit, shade(f, .3), 1, dash: const [2.5, 2]);
      t.canvas.restore();
    }
    t.canvas.restore();
  }

  @override
  void paintBlank(TileCanvas t) {
    final h = _hand(t.face);
    final hang = h(4), bow = h(6), knot = 50 + h(3), lean = h(6);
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
    for (final piece in _tail(t.face.pick(3, 2), lean, half, 91.5)) {
      t.sheet(piece);
    }
    final patch = t.face.pick(4, 3);
    if (patch < 2) {
      t.line(
        rrect(patch == 0 ? 21 : 67, 57, 12, 10, 1.5),
        t.face.ink,
        1.2,
        dash: const [2.5, 2],
      );
    }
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

  /// The flames a wick can burn with, from its foot at the origin: upright,
  /// leaning in a draught, two-tongued and tall; each with its core.
  static const _flames = [
    (
      'M0 -36C10 -22 15 -15 13 -8C11 3 -11 3 -13 -8C-15 -16 -3 -22 0 -36Z',
      'M0 -17C5 -11 7 -7 5 -3C3 1 -3 1 -5 -3C-6 -8 -1 -10 0 -17Z',
    ),
    (
      'M9 -35C7 -24 16 -18 13 -8C10 3 -10 3 -13 -8C-16 -19 2 -21 9 -35Z',
      'M3 -17C2 -12 7 -9 5 -3C3 1 -3 1 -5 -3C-7 -9 0 -10 3 -17Z',
    ),
    (
      'M-7 -33C-6 -23 1 -22 1 -16C4 -22 9 -22 12 -28C11 -18 18 -12 13 -5'
          'C7 3 -9 3 -13 -6C-18 -16 -8 -21 -7 -33Z',
      'M-2 -16C1 -11 6 -10 5 -4C3 1 -4 1 -6 -3C-8 -8 -3 -10 -2 -16Z',
    ),
    (
      'M-2 -36C1 -27 10 -19 9 -10C8 2 -8 2 -9 -9C-10 -20 -1 -25 -2 -36Z',
      'M0 -20C2 -14 5 -10 4 -5C2 1 -2 1 -4 -5C-5 -10 -2 -13 0 -20Z',
    ),
  ];

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final dot = mix(f, i, .7);
    // no two lamps burn or are stamped alike
    final h = _hand(face);
    final burn = face.pick(4);
    // which side the flame leans to, and the light falls with it
    final toward = face.pick(3, 1) - 1.0;
    final lean = h(.08) + toward * .12, wide = 1 + h(.1), tall = 1 + h(.08);
    final glow = 22 + h(2);
    final rim = 42 + h(2), fold = 46 + h(1.8), wick = h(3.5);
    final off = [for (var k = 0; k < 6; k++) (h(1.6), h(1.4), 2.6 + h(.45))];
    final stamp = [for (var k = 0; k < 4; k++) (h(2), h(1.3), 1.5 + h(.35))];
    Pose popped(int k, int n) =>
        // by hand the flame is all there is time for
        face.quick && !face.x
        ? Pose.rest
        : Pose.at(face.part(.3, .7, i: k, n: n), _pop, _popAt);
    // how the flame takes: it flares up, it sways in, or it flickers
    final takes = face.pick(3, 2);
    void flame(double s) {
      final (body, core) = _flames[burn];
      t.canvas.save();
      t.canvas.translate(50, 33);
      t.canvas.rotate(lean);
      t.canvas.scale(s * wide, s * tall);
      if (burn == 1 && toward < 0) t.canvas.scale(-1, 1);
      final side = face.pick(2, 5) == 0 ? 1.0 : -1.0;
      t.piece(
        0,
        0,
        switch (takes) {
          0 => Pose.at(
            face.part(0, 1),
            [
              const Pose(s: .2).boosted(),
              const Pose(sx: .8, sy: 1.45).boosted(),
              const Pose(sx: 1.15, sy: .88).boosted(),
              Pose.rest,
            ],
            const [0, .45, .75, 1],
          ),
          1 => Pose.at(face.part(0, 1), [
            Pose(sx: .3, sy: .2, r: 34 * side),
            Pose(sy: 1.15, r: -22 * side),
            Pose(r: 10 * side),
            Pose.rest,
          ]),
          _ => Pose.at(face.part(0, 1), const [
            Pose(s: .25),
            Pose(sx: 1.1, sy: 1.25),
            Pose(sx: .8, sy: .65),
            Pose(sx: .9, sy: 1.3),
            Pose(sx: 1.12, sy: .85),
            Pose.rest,
          ]),
        },
        () {
          t.fill(svg(body), f);
          t.fill(svg(core), lit(f, .6));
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

    // the light about the flame: a ball of it, rings, or rays one by one
    final shines = face.pick(3, 3);
    final centre = Offset(50 + toward * 5, 18);
    if (face.g) {
      final grows = Pose.at(face.part(.1, .9), [
        const Pose(s: .3).boosted(),
        Pose.rest,
      ]);
      t.piece(centre.dx, centre.dy, grows, () {
        if (shines == 0) {
          t.circle(centre.dx, centre.dy, glow, f, opacity: .25);
        } else {
          t.circle(centre.dx, centre.dy, glow - 6, f, opacity: .22);
          if (shines == 1) {
            t.ring(centre.dx, centre.dy, glow + 1, f, 2.4, opacity: .5);
          }
        }
      });
      if (shines == 2) {
        const n = 6;
        for (var k = 0; k < n; k++) {
          final a = pi + (k + .5) * pi / n + h(.08);
          final from = centre + Offset.fromDirection(a, 19);
          final to = centre + Offset.fromDirection(a, 27 + h(2));
          final turn = toward < 0 ? n - 1 - k : k;
          t.piece(
            from.dx,
            from.dy,
            Pose.at(face.part(.25, .55, i: turn, n: n, step: .06), const [
              Pose(s: 0),
              Pose(s: 1.3),
              Pose.rest,
            ]),
            () => t.line(_seg(from.dx, from.dy, to.dx, to.dy), f, 2.6),
          );
        }
      }
    }
    t.still(() {
      t.fill(svg(_bowl), f);
      t.line(_bend(9, 34, 50, rim, 91, 34), mix(f, i, .45), 2.4);
    });
    if (face.g) {
      flame(.92);
      burn == 2 ? dots(const [18, 30, 70, 82]) : dots(const [18, 34, 66, 82]);
    }
    if (face.y) {
      flame(.62);
      dots(switch (toward.toInt()) {
        -1 => const [20, 34],
        1 => const [66, 80],
        _ => const [34, 66],
      });
    }
    if (face.x) {
      final bend = toward * 8 + wick;
      t.piece(
        50,
        27.5,
        popped(0, 1),
        () => t.line(
          _bend(50, 33, 50, 25, 50 + bend, 21),
          face.palette.faint,
          3.5,
        ),
      );
      if (burn > 1) {
        // the last of the smoke
        t.still(
          () => t.line(
            svg('M${50 + bend} 18q${toward < 0 ? 7 : -7} -4 0 -8t0 -8'),
            face.palette.faint,
            1.4,
            opacity: .7,
          ),
        );
      }
    }
    // the light runs along the lip from the side the flame leans to
    if (!face.x) {
      final from = face.pick(3, 4);
      final (a, b) = switch (from) {
        0 => (const Offset(8, 36), const Offset(34, 41)),
        1 => (const Offset(92, 36), const Offset(66, 41)),
        _ => (const Offset(36, 43), const Offset(64, 43)),
      };
      final runs = face.after >= 1
          ? 1.0
          : Curves.easeOut.transform(face.part(.4, .6));
      if (runs > 0) {
        t.line(
          _seg(a.dx, a.dy, b.dx, b.dy),
          lit(f, .6),
          2.4,
          drawn: runs,
          opacity: .85,
        );
      }
    }
    t.still(() {
      t.line(_bend(13, 37, 50, fold, 87, 37), shade(f, .3), 1.6);
      t.line(_bend(50, 34, 48, 29, 51 + wick / 2, 26), lit(f, .6), 2.6);
      // what is pressed into the clay
      final pressed = face.pick(4, 6);
      for (final (k, x) in const [24.0, 37.0, 63.0, 76.0].indexed) {
        final (dx, dy, r) = stamp[k];
        final y = (x < 30 || x > 70 ? 42.5 : 44.5) + dy + 1.5;
        final c = _detail(face);
        switch (pressed) {
          case 0:
            t.circle(x + dx, y, r, c);
          case 1:
            t.fill(poly(ngon(x + dx, y, r * 1.9, 3, pi / 2)), c);
          case 2:
            t.line(_seg(x + dx - 3, y + 2.5, x + dx + 3, y - 2.5), c, 2);
          default:
            t.line(oval(x + dx, y, r + 1), c, 1.4);
        }
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final h = _hand(t.face);
    final rim = 43 + h(2), wick = h(4);
    final toward = t.face.pick(3, 1) - 1.0;
    t.sheet(svg(_bowl));
    t.line(_bend(9, 34, 50, rim, 91, 34), t.face.ink, 1.8);
    t.line(
      _bend(50, 34, 48, 27, 51 + wick + toward * 8, 20),
      t.face.palette.faint,
      3.2,
    );
    final pressed = t.face.pick(4, 6);
    for (final x in const [24.0, 37.0, 63.0, 76.0]) {
      final at = x + h(2);
      final y = (x < 30 || x > 70 ? 44 : 46) + h(1.3);
      final r = 1.7 + h(.35);
      switch (pressed) {
        case 0:
          t.circle(at, y, r, t.face.ink);
        case 1:
          t.fill(poly(ngon(at, y, r * 1.9, 3, pi / 2)), t.face.ink);
        case 2:
          t.line(_seg(at - 3, y + 2.5, at + 3, y - 2.5), t.face.ink, 2);
        default:
          t.line(oval(at, y, r + 1), t.face.ink, 1.4);
      }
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
  // (what is in the jar is filled, its glass is a line)
  @override
  bool get loose => true;
  @override
  String get material => 'glass';

  @override
  TileLetter letter(TileFace f) => TileLetter(markY: f.blank ? 82 : 80);

  /// The top of what is in the jar, across from [from] to [from] + 250 at
  /// height [y]: rolling, rippling, sloshed to one side or calm.
  static Path _surface(int way, double from, double y, double crest) {
    final path = Path()..moveTo(from, y);
    switch (way) {
      case 0 || 1:
        final w = way == 0 ? 25.0 : 13.0;
        final c = way == 0 ? crest : crest * .5;
        path.relativeQuadraticBezierTo(w / 2, -c, w, 0);
        // each hump the mirror of the one before (the mockup's `t`)
        for (var n = 1; n * w < 250; n++) {
          path.relativeQuadraticBezierTo(w / 2, n.isOdd ? c : -c, w, 0);
        }
      case 2:
        // tipped: high on one side, falling to the other
        final tip = crest > 9 ? 1.0 : -1.0;
        path
          ..moveTo(from, y + 9 * tip)
          ..lineTo(-from - 75, y + 9 * tip)
          ..cubicTo(35, y + 10 * tip, 60, y - 12 * tip, 100, y - 9 * tip)
          ..lineTo(from + 250, y - 9 * tip);
      default:
        // calm, drawn up where it meets the glass
        path
          ..lineTo(3, y - 4)
          ..quadraticBezierTo(8, y + 3, 26, y + 3)
          ..lineTo(74, y + 3)
          ..quadraticBezierTo(92, y + 3, 97, y - 4)
          ..lineTo(from + 250, y - 4);
    }
    return path
      ..lineTo(from + 250, 120)
      ..lineTo(from, 120)
      ..close();
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final jar = rrect(3, 3, 94, 94, 26);
    // no two jars are filled quite level, nor catch the light the same
    final h = _hand(face);
    final level = h(4), from = -75 + h(25), crest = 9 + h(2.5);
    final tiltL = 13 + h(3.5), tiltR = 13 + h(3.5);
    // how it sits, and how it was filled
    final sits = face.pick(4);
    final fill = face.pick(4, 1);
    final spoutLeft = face.pick(2, 2) == 0;
    // a green jar is full to the brim, or has a surface just under the neck
    final brim = face.g && face.pick(3, 3) == 0;
    final y = face.g ? (brim ? -12.0 : 17.0 + level * .4) : 21 + level;
    final rise = Pose.at(
      face.part(0, 1),
      switch (fill) {
        // poured in, or tipped in and rocking to a level
        1 => const [Pose(y: 80), Pose(y: 20), Pose.rest],
        2 => const [
          Pose(y: 70, r: 26),
          Pose(y: 8, r: -18),
          Pose(r: 7),
          Pose.rest,
        ],
        _ => [
          const Pose(y: 70).boosted(),
          const Pose(y: -5).boosted(),
          Pose.rest,
        ],
      },
      fill == 0 || fill == 3 ? const [0, .75, 1] : null,
      fill == 1 ? Curves.easeInOut : Curves.easeOut,
    );
    t.still(() => t.line(jar, f, 5));
    t.clip(jar, () {
      // the liquid rises and its wave runs
      t.piece(50, 50, rise, () {
        if (face.x) {
          if (sits == 3) {
            t.fill(_surface(0, from, 14 + level * .5, 5), f);
            return;
          }
          final flat = sits == 1 ? (tiltL + tiltR) / 2 : null;
          t.fill(
            poly([
              Offset(0, flat ?? tiltL),
              Offset(100, flat ?? tiltR),
              const Offset(100, 103),
              const Offset(0, 103),
            ]),
            f,
          );
          return;
        }
        t.piece(
          50,
          50,
          Pose.at(face.part(0, 1), [
            Pose(x: spoutLeft ? -25 : 25).boosted(),
            Pose.rest,
          ]),
          () => t.fill(_surface(sits, from, y, crest), f),
        );
      });
      // the stream that poured it, gone once the jar has what it takes
      if (fill == 1 && !face.x && face.after < 1) {
        final a = face.part(0, .25), b = face.part(.6, .4);
        if (a > 0 && b < 1) {
          final x = spoutLeft ? 26.0 : 74.0;
          t.line(
            _seg(x, -2 + 100 * b, x + (spoutLeft ? 4 : -4), 100 * a),
            f,
            9,
          );
        }
      }
      if (face.y && face.after < 1 && fill == 3) {
        // bubbles come up as it fills (by a hand of their own: the rest of the
        // jar does not move with how many there are)
        final h = _hand(face);
        for (var k = 0; k < 4; k++) {
          final p = face.part(.1 + k * .08, .6), x = 24 + k * 17.0 + h(4);
          if (p <= 0 || p >= 1) continue;
          t.ring(x, 96 - 70 * p, 3 + k % 2, lit(f, .5), 1.6);
        }
      }
    });
    if (!face.x) {
      // where the bubbles stayed
      final sets = face.g
          ? const [
              [(21.0, 24.0, 4.5), (29.0, 13.0, 2.5), (81.0, 80.0, 3.5)],
              [(80.0, 23.0, 4.8), (74.0, 34.0, 2.4), (20.0, 77.0, 3.0)],
              [(19.0, 66.0, 3.0), (23.0, 79.0, 4.4), (16.0, 53.0, 2.0)],
              [(83.0, 58.0, 3.2), (78.0, 72.0, 4.6), (18.0, 30.0, 3.0)],
            ]
          : const [
              <(double, double, double)>[],
              [(22.0, 76.0, 3.4), (28.0, 85.0, 2.2)],
              [(80.0, 72.0, 4.0)],
              [(79.0, 84.0, 2.6), (84.0, 74.0, 2.0), (18.0, 45.0, 2.4)],
            ];
      final set = sets[face.pick(4, 4)];
      for (final (k, (x0, y0, r0)) in set.indexed) {
        final x = x0 + h(2.5), y = y0 + h(2.5), r = r0 + h(.7);
        t.piece(
          x,
          y,
          Pose.at(face.part(.3, .7, i: k, n: 3, step: .1), _from(0, 14)),
          () => t.circle(x, y, r, away(f, i, .55)),
        );
      }
    }
    t.still(() {
      // the neck: bands, one thick ring, or string wound and tied
      final neck = face.pick(3, 5);
      final c = _detail(face);
      final a = h(4), b = h(4);
      switch (neck) {
        case 0:
          t.line(_seg(24 + a, 6, 76 + a, 6), c, 1.8, opacity: .75);
          t.line(_seg(22 + b, 11, 78 + b, 11), c, 1.8, opacity: .75);
        case 1:
          t.line(_seg(23 + a, 8, 77 + a, 8), c, 5, opacity: .7);
        default:
          for (var k = 0; k < 8; k++) {
            final x = 26.0 + k * 6.5 + a / 2;
            t.line(_seg(x, 11.5, x + 5, 5), c, 2, opacity: .8);
          }
      }
      final shine = lit(f, face.x && face.palette.dark ? .12 : .6);
      final glint = face.x ? .47 : .85;
      final other = face.pick(2, 6) == 1;
      t.canvas.save();
      if (other) {
        t.canvas
          ..translate(100, 0)
          ..scale(-1, 1);
      }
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
      t.canvas.restore();
      t.line(
        _bend(20 + h(4), 90, 50, 95 + h(1.5), 80 + h(4), 90),
        shade(f, .3),
        4,
        opacity: .55,
      );
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    final h = _hand(t.face);
    _card(t, 3, 26);
    final ink = t.face.ink;
    final a = h(4), b = h(4);
    switch (t.face.pick(3, 5)) {
      case 0:
        t.line(_seg(24 + a, 9, 76 + a, 9), ink, 2);
        t.line(_seg(27 + b, 15, 73 + b, 15), ink, 2);
      case 1:
        t.line(_seg(24 + a, 11, 76 + a, 11), ink, 4.5);
      default:
        for (var k = 0; k < 8; k++) {
          final x = 26.0 + k * 6.5 + a / 2;
          t.line(_seg(x, 14, x + 5, 8), ink, 1.8);
        }
    }
    t.canvas.save();
    if (t.face.pick(2, 6) == 1) {
      t.canvas
        ..translate(100, 0)
        ..scale(-1, 1);
    }
    t.line(
      Path()
        ..moveTo(11, 66 + h(9))
        ..lineTo(11, 34)
        ..quadraticBezierTo(11, 27, 15, 22),
      lit(p.blank, p.dark ? .16 : .85),
      3.5,
      shine: true,
    );
    t.canvas.restore();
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

  /// A line across the whole sheet at height [y], rolling by [by].
  static Path _across(double y, double by, double phase) {
    final path = Path();
    for (var k = 0; k <= 24; k++) {
      final x = -4 + k * 4.5;
      final at =
          y + by * sin(x / 17 + phase) + by * .4 * sin(x / 7 + phase * 2);
      k == 0 ? path.moveTo(x, at) : path.lineTo(x, at);
    }
    return path;
  }

  /// [path] turned a quarter [n] times about the middle.
  static Path _quarter(Path path, num n) => n == 0
      ? path
      : path.transform(Pose(r: n * 90).matrix(const Offset(50, 50)).storage);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final c = face.x ? mix(f, face.palette.faint, .65) : mix(f, face.i, .45);
    t.rect(0, 0, 100, 100, 16, f);
    // every tile is another piece of the map
    final h = _hand(face);
    final turn = h(pi);
    final near = Offset(50 + h(3), 50 + h(3));
    final land = face.pick(4);
    final side = face.pick(4, 1);
    // the lines in order, each with its middle, and the heavier ones
    final lines = <(Offset, Path, double)>[];
    void add(Offset at, Path path, [double w = 2.2]) =>
        lines.add((at, path, w));
    void across(double y, double by, [double slant = 0, double w = 2.2]) {
      var path = _across(y, by, turn);
      path = path.transform(
        Pose(r: slant + side * 90).matrix(const Offset(50, 50)).storage,
      );
      add(const Offset(50, 50), path, w);
    }

    Offset corner(double x, double y, [num more = 0]) {
      var p = Offset(x, y);
      for (var k = 0; k < (side + more) % 4; k++) {
        p = Offset(100 - p.dy, p.dx);
      }
      return p;
    }

    void hill(Offset at, double r, double s) =>
        add(at, _ring(at.dx, at.dy, r + h(1.5), s + turn));
    if (face.g) {
      switch (land) {
        case 0:
          // the one summit
          for (final (n, r) in const [40.0, 48.0, 57.0, 66.0].indexed) {
            hill(near, r, 1 + n * .25);
          }
        case 1:
          // two hills and the saddle between
          for (var n = 0; n < 5; n++) {
            hill(corner(-4, -4), 20 + n * 9.0, 1 + n * .2);
          }
          for (var n = 0; n < 5; n++) {
            hill(corner(104, 104), 20 + n * 9.0, 3 + n * .2);
          }
        case 2:
          // a ridge
          for (final (n, y) in const [
            2.0,
            10.0,
            19.0,
            81.0,
            90.0,
            98.0,
          ].indexed) {
            across(y, 3.5, 0, n == 2 || n == 3 ? 3.4 : 1.8);
          }
          for (final (n, y) in const [6.0, 15.0, 85.0, 94.0].indexed) {
            across(y, 4, 90, n.isOdd ? 2.6 : 1.6);
          }
        default:
          // a summit at one corner, its slopes all across the sheet
          for (var n = 0; n < 9; n++) {
            hill(corner(8, 8), 10 + n * 14.0, 2 + n * .3);
          }
      }
    }
    if (face.y) {
      switch (land) {
        case 0:
          for (final (n, r) in const [30.0, 42.0, 54.0, 66.0, 78.0].indexed) {
            hill(corner(104 + h(4), 104 + h(4)), r, 2 + n * .3);
          }
          hill(corner(-4, -4), 22, 4);
        case 1:
          for (final (n, y) in const [6.0, 16.0, 84.0, 94.0].indexed) {
            across(y, 4.5, 0, n == 1 ? 3.2 : 2);
          }
        case 2:
          for (var n = 0; n < 3; n++) {
            hill(corner(2, 98), 14 + n * 10.0, 1 + n * .2);
            hill(corner(98, 2), 14 + n * 10.0, 3 + n * .2);
          }
        default:
          // a river across the corner, between its two banks
          for (final y in const [12.0, 19.0]) {
            across(y, 5, -32);
          }
          for (var n = 0; n < 3; n++) {
            hill(corner(100, 100), 18 + n * 10.0, 2 + n * .3);
          }
      }
    }
    if (face.x) {
      switch (land) {
        case 0 || 1:
          final p = Path()
            ..moveTo(-2, 14 + h(4))
            ..quadraticBezierTo(30, 6 + h(6), 52, 14 + h(4))
            ..quadraticBezierTo(74, 22 + h(6), 102, 10 + h(4))
            ..moveTo(-2, 89 + h(4))
            ..quadraticBezierTo(28, 82 + h(6), 55, 90 + h(4))
            ..quadraticBezierTo(82, 98 + h(5), 102, 86 + h(4));
          add(const Offset(50, 50), _quarter(p, land));
        case 2:
          for (var n = 0; n < 2; n++) {
            hill(corner(0, 0), 18 + n * 11.0, 1 + n * .3);
          }
          hill(corner(100, 100), 22, 3);
        default:
          for (final y in const [8.0, 17.0, 90.0]) {
            across(y, 3, -20);
          }
      }
    }
    final needle = h(.45);
    // drawn on as a surveyor would, or swelling out of the paper
    final inked = face.pick(2, 2) == 0;
    final inward = face.pick(2, 3) == 0;
    t.clip(rrect(0, 0, 100, 100, 16), () {
      for (var i = 0; i < lines.length; i++) {
        final (at, path, w) = lines[i];
        final k = inward ? lines.length - 1 - i : i;
        if (inked) {
          final p = face.after >= 1
              ? 1.0
              : Curves.easeInOut.transform(
                  face.part(0, .8, i: k, n: lines.length, step: .05),
                );
          t.trace(path, c, w, p);
          continue;
        }
        t.piece(
          at.dx,
          at.dy,
          Pose.at(face.part(0, .8, i: k, n: lines.length, step: .06), [
            const Pose(s: .7, o: 0).boosted(),
            Pose.rest,
          ]),
          () => t.line(path, c, w),
        );
      }
    });
    t.still(() {
      t.circle(50, 50, 32, f);
      // the survey's ticks and its north
      final grid = face.pick(2, 4) == 0;
      t.line(
        svg(
          grid
              ? 'M33 1V14M67 86V99M1 62H12M88 38H99'
              : 'M67 1V14M33 86V99M1 38H12M88 62H99',
        ),
        lit(f, .35),
        2.2,
      );
      t.line(
        svg(
          grid
              ? 'M35 1V14M69 86V99M1 64H12M88 40H99'
              : 'M69 1V14M35 86V99M1 40H12M88 64H99',
        ),
        shade(f, .25),
        1,
      );
      final north = [
        const Offset(89, 15),
        const Offset(11, 15),
        const Offset(89, 80),
      ][face.pick(3, 5)];
      t.canvas.save();
      t.canvas.translate(north.dx, north.dy);
      t.canvas.rotate(needle);
      t.fill(svg('M0 -8l4 12l-4-3l-4 3z'), _detail(face, .7));
      t.canvas.restore();
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 16);
    // the sheet's scraps of line, turned and mirrored as this tile has them
    final h = _hand(t.face);
    final quarter = t.face.pick(4, 1);
    final flip = t.face.pick(2, 2) == 0 ? -1.0 : 1.0;
    final slant = h(.07), r = 37 + h(1.5);
    t.canvas.save();
    t.canvas.translate(50, 50);
    t.canvas.rotate(quarter * pi / 2 + slant);
    t.canvas.scale(flip * .97, .97);
    t.canvas.translate(-50, -50);
    _thread(t, switch (t.face.pick(4)) {
      0 =>
        'M35 4Q50 -1 68 6M94 30Q100 50 92 70M66 94Q48 100 30 93M6 68Q1 50 8 32'
            'M2 20Q14 16 18 2M98 82Q86 84 82 98',
      1 =>
        'M2 26Q20 24 24 2M2 40Q34 36 38 2M98 74Q80 76 76 98M98 60Q66 64 62 98',
      2 =>
        'M3 9Q28 15 52 8T97 11M3 17Q28 23 52 16T97 19M3 90Q30 82 55 89T97 87',
      _ => 'M2 22Q30 28 22 2M2 36Q46 46 36 2M76 98Q70 74 98 80',
    }, 1.6);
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

  /// What the conductor's punch cuts, about ([x], [y]).
  static Path _punch(int way, double x, double y, double r, double turn) {
    switch (way) {
      case 0:
        // a star
        final outer = ngon(x, y, r, 10, -pi / 2 + turn);
        final inner = ngon(x, y, r * .45, 10, -pi / 2 + turn);
        return poly([
          for (var n = 0; n < 10; n++) n.isOdd ? inner[n] : outer[n],
        ]);
      case 1:
        return poly(ngon(x, y, r, 4, turn));
      case 2:
        // a clover of four
        final path = Path();
        for (final p in ngon(x, y, r * .55, 4, pi / 4 + turn)) {
          path.addOval(Rect.fromCircle(center: p, radius: r * .46));
        }
        return path;
      case 3:
        return poly(ngon(x, y, r * 1.1, 3, -pi / 2 + turn));
      default:
        return oval(x, y, r * .82);
    }
  }

  /// The two marks at the head of the stub.
  static void _head(TileCanvas t, int way, double dx, double dy, Color c) {
    for (final (from, to) in const [(13.0, 29.0), (71.0, 87.0)]) {
      switch (way) {
        case 0:
          t.line(_seg(from + dx, 13 + dy, to + dx, 13 + dy), c, 3);
        case 1:
          for (var k = 0; k < 3; k++) {
            t.circle(from + 2 + k * 6.5 + dx, 13 + dy, 2.1, c);
          }
        case 2:
          for (var k = 0; k < 6; k++) {
            final x = from + 1 + k * 3 + dx;
            t.line(_seg(x, 9 + dy, x, 17 + dy), c, k % 3 == 0 ? 2 : 1);
          }
        default:
          t.line(_seg(from + dx, 11 + dy, to + dx, 11 + dy), c, 1.6);
          t.line(_seg(from + dx, 16 + dy, to - 4 + dx, 16 + dy), c, 1.6);
      }
    }
  }

  static const _tears = [
    [3.5, 5.0],
    [.1, 5.5],
    [8.0, 5.0],
    [1.0, 4.0, 5.0, 4.0],
  ];

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, p = face.palette;
    t.fill(svg(_stub), f);
    // each stub was printed a shade off register and punched by hand
    final h = _hand(face);
    final tear = 10.5 + h(2.5), holes = h(2.5);
    final dx = h(2), dy = h(1.4);
    t.line(
      _seg(tear, 76, 91, 76),
      mix(f, face.i, .4),
      2,
      dash: _tears[face.pick(4, 1)],
    );
    // the punches come down one after another, from one end or the middle
    final turns = face.pick(3, 2);
    void punch(double x, double y, int i, int n, VoidCallback body) => t.piece(
      x,
      y,
      Pose.at(
        face.part(
          0,
          .65,
          i: turns == 0 ? i : (turns == 1 ? n - 1 - i : [1, 0, 2][i % 3]),
          n: n,
          step: .12,
        ),
        [const Pose(s: 2.2).boosted(), const Pose(s: .75).boosted(), Pose.rest],
        const [0, .65, 1],
        Curves.easeIn,
      ),
      body,
    );
    // which punch this conductor carried
    final die = face.pick(5, 3);
    final apart = face.pick(3, 4);
    if (face.g) {
      for (var i = 0; i < 3; i++) {
        final x =
            const [
              [27.0, 50.0, 73.0],
              [19.0, 36.0, 53.0],
              [47.0, 64.0, 81.0],
            ][apart][i] +
            h(2.2);
        final y = 86.5 + h(1.8), turn = h(.35);
        punch(x, y, i, 3, () => t.fill(_punch(die, x, y, 8.5, turn), p.bg));
      }
    }
    if (face.y) {
      final x = const [50.0, 27.0, 73.0][apart] + h(6), y = 86 + h(2);
      final r = 8.5 + h(.6), turn = h(.35);
      punch(x, y, 0, 1, () => t.fill(_punch(die, x, y, r, turn), p.bg));
    }
    if (face.x) {
      // cancelled: struck through, crossed or postmarked
      final strike = Path();
      final slide = h(4), rise = h(1.2);
      final way = face.pick(3, 5);
      for (final x in const [24.0, 43.0, 62.0]) {
        final a = x + slide + h(1.5), w = 14 + h(2);
        switch (way) {
          case 0:
            strike
              ..moveTo(a, 92 + rise)
              ..lineTo(a + w, 82 + rise);
          case 1:
            strike
              ..moveTo(a + 2, 92 + rise)
              ..lineTo(a + w - 2, 82 + rise)
              ..moveTo(a + 2, 82 + rise)
              ..lineTo(a + w - 2, 92 + rise);
          default:
            strike
              ..moveTo(a - 3, 87 + rise)
              ..relativeQuadraticBezierTo(5, -7, 10, 0)
              ..relativeQuadraticBezierTo(5, 7, 10, 0);
        }
      }
      punch(53, 87, 0, 1, () => t.line(strike, mix(f, p.faint, .85), 3));
    }
    t.still(() {
      _head(t, face.pick(4, 6), dx, dy, mix(f, face.i, .45));
      final perf = face.pick(3, 7);
      for (var n = 0; n < 8; n++) {
        final x = 20 + n * 8.6 + holes;
        switch (perf) {
          case 0:
            t.circle(x, 4.5, 1.4, p.bg);
          case 1:
            t.rect(x - 2.2, 3, 4.4, 2.6, 1, p.bg);
          default:
            t.fill(
              poly([Offset(x - 3, 2), Offset(x + 3, 2), Offset(x, 7)]),
              p.bg,
            );
        }
      }
      if (face.x) {
        for (final x in const [
          38.0,
          41.0,
          45.0,
          48.0,
          50.0,
          54.0,
          59.0,
          62.0,
        ]) {
          t.line(_seg(x, 88, x, 93), _detail(face), h(1) > 0 ? 2.2 : 1.1);
        }
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final h = _hand(t.face);
    final tear = 10.5 + h(2.5), dx = h(2), dy = h(1.4);
    final ink = t.face.ink;
    t.sheet(svg(_stub));
    t.line(_seg(tear, 76, 91, 76), ink, 2, dash: _tears[t.face.pick(4, 1)]);
    _head(t, t.face.pick(4, 6), dx, dy, ink);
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
