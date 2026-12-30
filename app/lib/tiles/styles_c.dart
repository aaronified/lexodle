/// The styles 20-28 of the approved mockup: mosaic and the plump shapes. A
/// style not in this list shows as plain; see style.dart. Each tile is made a
/// little differently from the next (from its seed, so it stays itself).
library;

import 'dart:math';

import 'package:flutter/material.dart';

import 'style.dart';

const stylesC = <TileStyle>[
  _Mosaic(),
  _ButtonCushion(),
  _Pillow(),
  _Heart(),
  _Flower(),
  _HoneyHexagon(),
  _Cloud(),
  _Dewdrop(),
  _PlumpStar(),
];

/* ---------- shared pieces ---------- */

/// This face's own random numbers, the same at every repaint. The seed is
/// scrambled first: near seeds would give near numbers. [salt] makes another
/// run of them.
double Function() _own(TileFace f, [int salt = 0]) {
  final r = rnd((f.seed + salt * 7919) * 48271 % 2147483646 + 1);
  r();
  return r;
}

/// A number from -[by] to [by].
double _about(double Function() r, double by) => (r() - .5) * 2 * by;

/// Draws [body] turned [degrees] about (50, [y]).
void _turned(TileCanvas t, double degrees, VoidCallback body, [double y = 50]) {
  t.canvas.save();
  t.canvas.translate(50, y);
  t.canvas.rotate(degrees * pi / 180);
  t.canvas.translate(-50, -y);
  body();
  t.canvas.restore();
}

/// The stitches of a line along [path], sewn by hand: each a little long or
/// short, early or late, and in or out of the line.
Path _stitches(
  Path path,
  double Function() r, {
  double on = 4,
  double off = 5.5,
}) {
  final out = Path();
  for (final m in path.computeMetrics()) {
    var at = r() * (on + off);
    while (at < m.length - on * .5) {
      final a = max(0.0, at + _about(r, .8));
      final b = min(m.length, a + on + _about(r, .8));
      final n = m.getTangentForOffset((a + b) / 2)!.vector;
      out.addPath(m.extractPath(a, b), Offset(-n.dy, n.dx) * _about(r, .7));
      at += on + off;
    }
  }
  return out;
}

/// What catches the light on a glazed face.
void _gleam(
  TileCanvas t,
  String d,
  double w,
  double o, {
  Offset by = Offset.zero,
  double drawn = 1,
}) {
  final f = t.face;
  t.line(
    svg(d).shift(by),
    drawn: drawn,
    lit(f.f, f.x && f.palette.dark ? .12 : .6),
    w,
    opacity: f.x ? o * .55 : o,
    shine: true,
  );
}

/// A shaded lower edge.
void _under(TileCanvas t, String d, double w, {double drawn = 1}) =>
    t.line(svg(d), shade(t.face.f, .3), w, opacity: .55, drawn: drawn);

/// The plump shapes' highlight; [o] replaces its own opacity.
void _shine(
  TileCanvas t,
  String d, [
  double w = 6,
  double? o,
  Offset by = Offset.zero,
  double drawn = 1,
]) {
  final f = t.face;
  t.line(
    svg(d).shift(by),
    drawn: drawn,
    lit(f.f, f.x && f.palette.dark ? .12 : .55),
    w,
    opacity: o ?? (f.x ? .6 : .9),
    shine: true,
  );
}

/// The colour of the construction of a coloured face.
Color _detail(TileFace f) =>
    f.x ? mix(f.f, f.palette.faint, .7) : mix(f.f, f.i, .6);

/// A shape with its lip under it, unless [matte].
void _plump(TileCanvas t, void Function(Color c) body, {bool matte = false}) {
  final f = t.face;
  if (!matte) {
    t.canvas.save();
    t.canvas.translate(0, 4);
    body(shade(f.f, f.palette.dark ? .42 : .28));
    t.canvas.restore();
  }
  body(f.f);
}

/// The stitched line of a right-place shape; with the colour-blind bar it
/// stands a little further out. [centre] is where [pose] scales about.
void _seam(TileCanvas t, Path path, Offset centre, {Pose pose = Pose.rest}) {
  final f = t.face;
  if (!f.g) return;
  final sewn = _stitches(path, _own(f, 1));
  void stitch() => t.line(sewn, mix(f.f, f.i, .6), 2.4);
  final c = f.marked ? const Offset(50, 55) : centre;
  t.piece(
    c.dx,
    c.dy,
    pose,
    () => f.marked ? t.piece(50, 55, const Pose(s: 1.08), stitch) : stitch(),
  );
}

/// The polygon through [pts] (clockwise on screen) grown by [r], round at its
/// outer corners: what a fill with a round-joined stroke of 2[r] covers.
Path _grown(List<Offset> pts, double r) {
  final n = pts.length;
  Offset normal(Offset a, Offset b) {
    final d = b - a;
    return Offset(d.dy, -d.dx) / d.distance;
  }

  final path = Path();
  for (var k = 0; k < n; k++) {
    final a = pts[(k + n - 1) % n], v = pts[k], b = pts[(k + 1) % n];
    final n1 = normal(a, v), n2 = normal(v, b);
    final d1 = v - a, d2 = b - v;
    final outer = d1.dx * d2.dy - d1.dy * d2.dx > 0;
    final p = outer
        ? v + n1 * r
        : v + (n1 + n2) * (r / (1 + n1.dx * n2.dx + n1.dy * n2.dy));
    k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    if (outer) path.arcToPoint(v + n2 * r, radius: Radius.circular(r));
  }
  return path..close();
}

/// The points of a star of ten: radius [r1] at the tips, [r2] between.
List<Offset> _star(double r1, double r2) {
  final a = ngon(50, 52, r1, 10, -pi / 2), b = ngon(50, 52, r2, 10, -pi / 2);
  return [for (var k = 0; k < 10; k++) k.isOdd ? b[k] : a[k]];
}

/// The unassigned edge, then fill, of overlapping pieces: [els] draws them
/// grown by what it is given.
void _union(TileCanvas t, void Function(double grow, Color c, bool raw) els) {
  els(t.face.edgeWidth, t.face.palette.faint, true);
  els(0, t.face.palette.blank, false);
}

/// Short lines out from ([x], [y]) in [n] directions, from [from] to [to].
void _rays(
  TileCanvas t,
  double y,
  int n,
  double from,
  double to,
  Color c, [
  double Function()? r,
]) {
  final m = Offset(50, y);
  for (var p in ngon(0, 0, 1, n, -pi / 2)) {
    var end = to;
    if (r != null) {
      // each ray a little off its place and its length
      final a = p.direction + _about(r, .07);
      p = Offset.fromDirection(a);
      end += _about(r, 1.8);
    }
    final a = m + p * from, b = m + p * end;
    t.line(
      Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy),
      c,
      1.8,
    );
  }
}

/// The move of the whole tile (the mockup's `m.body`): nothing before .35.
TileGesture? _body(
  double t,
  List<Pose> frames,
  List<double> offsets, {
  Alignment origin = Alignment.center,
  Curve curve = Curves.easeOut,
  double boost = 1.6,
}) => t < .35
    ? null
    : TileGesture.body(
        t,
        frames,
        offsets: offsets,
        origin: origin,
        curve: curve,
        boost: boost,
      );

/* ---------- 20 mosaic ---------- */

class _Mosaic extends TileStyle {
  const _Mosaic();

  @override
  int get number => 20;
  @override
  String? get material => 'granite';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => const TileLetter(size: 44, markY: 72);

  // where each tessera flies in from: x, y, turn
  static const _from = <(double, double, double)>[
    (-14, -10, -40), (0, -16, 25), (14, -10, 45), (16, 0, -30), //
    (12, 14, 35), (0, 16, -25), (-14, 12, 30), (-16, 0, -45),
  ];

  /// The 16 places round the edge, as (row, column).
  static const _places = <(int, int)>[
    (0, 0), (0, 1), (0, 2), (0, 3), (0, 4), (1, 0), (1, 4), (2, 0), //
    (2, 4), (3, 0), (3, 4), (4, 0), (4, 1), (4, 2), (4, 3), (4, 4),
  ];

  static Path _tessera(double x, double y, double side, double Function() j) {
    Offset at(double dx, double dy) {
      final px = x + dx + j();
      return Offset(px, y + dy + j());
    }

    return poly([at(0, 0), at(side, 0), at(side, side), at(0, side)]);
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, bg = face.palette.bg;
    final r = _own(face);
    double j() => (r() - .5) * 4.6;
    for (var k = 0; k < _places.length; k++) {
      final (row, col) = _places[k];
      final x = col * 20 + 1.5, y = row * 20 + 1.5;
      final q = _tessera(x, y, 17, j);
      final Color c;
      if (face.g) {
        c = [f, lit(f, .22), shade(f, .18)][(r() * 3).floor()];
      } else if (face.y) {
        c = (row + col).isEven
            ? [f, lit(f, .2), shade(f, .12)][(r() * 3).floor()]
            : mix(f, bg, .62);
      } else {
        // some are gone from a grey tile
        if (r() <= .3) continue;
        c = mix(f, bg, r() * .3);
      }
      final (dx, dy, turn) = _from[k % 8];
      final pose = Pose.at(
        face.part((k % 8) * .02, .8),
        [Pose(x: dx, y: dy, r: turn, o: 0).boosted(), Pose.rest],
        null,
        const Cubic(.3, 1.4, .6, 1),
      );
      t.piece(x + 8.5, y + 8.5, pose, () => t.fill(q, c));
    }
    t.rect(19.5, 19.5, 61, 61, 5, f);
    if (!face.x) {
      // five of the sixteen catch the light, not the same five on every tile
      final g = _own(face, 2);
      for (var n = 0; n < 5; n++) {
        final (row, col) = _places[n * 3 + (g() * 3).floor()];
        final x = col * 20 + 5, y = row * 20 + 5;
        _gleam(t, 'M$x ${y + 7}V${y}H${x + 7}', 2.4, 1);
      }
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    double j() => (r() - .5) * 3;
    t.sheet(rrect(1, 1, 98, 98, 7));
    for (final (row, col) in _places) {
      final q = _tessera(col * 19 + 4, row * 19 + 4, 15, j);
      t.fill(q, t.face.palette.blank);
      t.line(q, t.face.ink, 1.5);
    }
    t.rect(21.5, 21.5, 57, 57, 5, t.face.palette.blank);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [Pose.rest, Pose(s: .78), Pose(s: 1.12), Pose.rest],
        const [0, .33, .67, 1],
        curve: Curves.easeInOut,
        boost: 1,
      );
}

/* ---------- 21 button cushion ---------- */

class _ButtonCushion extends TileStyle {
  const _ButtonCushion();

  @override
  int get number => 21;
  @override
  String? get material => 'leather-034d';

  @override
  TileLetter letter(TileFace f) => const TileLetter(y: 48, size: 48, markY: 75);

  /// The creases round the buttonholes, no two buttons pulled alike.
  static Path _creases(double Function() r) {
    final path = Path();
    void crease(
      double x,
      double y,
      double cx,
      double cy,
      double ex,
      double ey,
    ) {
      path
        ..moveTo(x, y)
        ..relativeQuadraticBezierTo(
          cx + _about(r, 1.5),
          cy + _about(r, 1.5),
          ex + _about(r, 2.5),
          ey + _about(r, 2),
        );
    }

    crease(37, 12, -5, -2, -9, 1);
    crease(63, 12, 5, -2, 9, 1);
    crease(43, 18, -3, 4, -8, 5);
    crease(57, 18, 3, 4, 8, 5);
    return path;
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final turn = _about(r, 9);
    final light = Offset(_about(r, 1.5), _about(r, 1.5));
    // stuffed by hand: never quite round
    final body = oval(50, 48, 46 + _about(r, 1.1), 46 + _about(r, 1.1));
    _plump(t, (c) => t.fill(body, c));
    _shine(t, 'M16 36A36 36 0 0 1 36 15', 6, null, light, .82 + r() * .18);
    _seam(t, svg('M50 10.5a37.5 37.5 0 1 1-.1 0z'), const Offset(50, 48));
    // the button sits as it was sewn on: a little round
    _turned(t, turn, () {
      if (face.y) {
        final c = mix(f, face.i, .6);
        t.circle(43, 14, 3.2, c);
        t.circle(57, 14, 3.2, c);
      }
      t.line(_creases(r), shade(f, .3), 1.6, opacity: .8);
    }, 48);
    _under(t, 'M22 77Q50 97 78 77', 3);
  }

  @override
  void paintBlank(TileCanvas t) {
    final face = t.face;
    final r = _own(face);
    final rx = 47 + _about(r, 1.1), ry = 47 + _about(r, 1.1);
    _union(
      t,
      (grow, c, raw) => t.fill(oval(50, 50, rx + grow, ry + grow), c, raw: raw),
    );
    t.line(_stitches(oval(50, 50, 39), r, off: 5), face.ink, 1.6);
    _turned(t, _about(r, 9), () {
      t.circle(43, 15, 2.8, face.ink);
      t.circle(57, 15, 2.8, face.ink);
    });
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [
          Pose(sx: 1.14, sy: .82),
          Pose(sx: .93, sy: 1.09, y: -4),
          Pose(sx: 1.05, sy: .96),
          Pose.rest,
        ],
        const [0, .4, .72, 1],
        origin: Alignment.bottomCenter,
        curve: Curves.easeInOut,
      );
}

/* ---------- 22 pillow ---------- */

class _Pillow extends TileStyle {
  const _Pillow();

  /// The pillow, each side drawn in by its own amount and one corner or
  /// another fuller.
  static Path _shape(double Function() r) {
    final top = 9 + _about(r, 2), right = 91 + _about(r, 2);
    final bottom = 87 + _about(r, 2), left = 9 + _about(r, 2);
    final a = _about(r, 1.2), b = _about(r, 1.2);
    final c = _about(r, 1.2), d = _about(r, 1.2);
    return Path()
      ..moveTo(22 + a, 4)
      ..quadraticBezierTo(50 + _about(r, 8), top, 78 + b, 4)
      ..quadraticBezierTo(97 + b * .5, 1, 96, 20 + b)
      ..quadraticBezierTo(right, 48 + _about(r, 8), 96, 74 + c)
      ..quadraticBezierTo(99, 95 + c * .5, 78 + c, 92)
      ..quadraticBezierTo(50 + _about(r, 8), bottom, 22 + d, 92)
      ..quadraticBezierTo(1, 95 + d * .5, 4, 74 + d)
      ..quadraticBezierTo(left, 48 + _about(r, 8), 4, 20 + a)
      ..quadraticBezierTo(3 - a * .5, 1, 22 + a, 4)
      ..close();
  }

  static const _inner =
      'M24 13Q50 17 76 13Q87 12 87 23Q83 48 87 72Q88 84 76 83Q50 79 24 83'
      'Q12 84 13 72Q17 48 13 23Q13 12 24 13Z';

  /// Two creases at each corner, as they happen to have fallen.
  static Path _creases(double Function() r) {
    final path = Path();
    for (final (x, y, dx, dy) in const [
      (6.0, 8.0, 8.0, 6.0), (9.0, 6.0, 4.0, 9.0), //
      (94.0, 8.0, -8.0, 6.0), (91.0, 6.0, -4.0, 9.0),
      (6.0, 89.0, 8.0, -6.0), (94.0, 89.0, -8.0, -6.0),
    ]) {
      path
        ..moveTo(x, y)
        ..relativeLineTo(dx + _about(r, 2.5), dy + _about(r, 2.5));
    }
    return path;
  }

  @override
  int get number => 22;
  @override
  String? get material => 'denim';

  @override
  TileLetter letter(TileFace f) => const TileLetter(y: 48, markY: 73);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final fade = Pose.at(face.part(.3, .7), const [Pose(o: 0), Pose.rest]);
    final r = _own(face);
    final shape = _shape(r);
    _plump(t, (c) => t.fill(shape, c), matte: true);
    _seam(t, svg(_inner), const Offset(50, 48), pose: fade);
    if (face.y) {
      t.piece(
        50,
        48,
        fade,
        () => t.line(
          svg('M13 13l5 5M87 13l-5 5M13 83l5-5M87 83l-5-5'),
          mix(f, face.i, .55),
          3,
        ),
      );
    }
    if (!face.g) t.line(svg(_inner), _detail(face), 1.8);
    t.line(_creases(r), shade(f, .3), 1.5);
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    t.sheet(_shape(r));
    t.line(_stitches(svg(_inner), r, off: 5), t.face.ink, 1.6);
    t.line(_creases(r), t.face.ink, 1.6);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [
          Pose(s: .86),
          Pose(sx: 1.13, sy: 1.08),
          Pose(sx: .98, sy: .99),
          Pose.rest,
        ],
        const [0, .45, .78, 1],
      );
}

/* ---------- 23 heart ---------- */

class _Heart extends TileStyle {
  const _Heart();

  static const _shape =
      'M50 93C30 84 2 64 2 34C2 15 15 3 29 3C39 3 46 8 50 15C54 8 61 3 71 3'
      'C85 3 98 15 98 34C98 64 70 84 50 93Z';
  static const _inner =
      'M50 83C32 74 11 57 11 34C11 21 19 12 29 12C40 12 46 18 50 26'
      'C54 18 60 12 71 12C81 12 89 21 89 34C89 57 68 74 50 83Z';

  @override
  int get number => 23;
  @override
  String? get material => 'metal';

  @override
  TileLetter letter(TileFace f) =>
      const TileLetter(y: 44, size: 44, markY: 68, patch: true);

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    final r = _own(face);
    // no two cut quite upright, and the metal catches the light where it will
    final turn = _about(r, 4);
    final high = Offset(_about(r, 1.8), _about(r, 1.8));
    final low = Offset(_about(r, 2), _about(r, 2));
    final long = .7 + r() * .3, short = .55 + r() * .45;
    _turned(t, turn, () {
      _plump(t, (c) => t.fill(svg(_shape), c));
      _shine(t, 'M13 30Q13 15 28 13', 6, null, high, long);
      _seam(t, svg(_inner), const Offset(50, 47.5));
      if (face.y) {
        t.circle(77 + high.dx, 20 + high.dy, 4, mix(face.f, face.i, .6));
      }
      _gleam(t, 'M85 56Q78 69 63 80', 3.5, .65, by: low, drawn: short);
      if (!face.g) t.line(svg(_inner), _detail(face), 1.6, opacity: .7);
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    _turned(t, _about(r, 4), () {
      t.sheet(svg(_shape));
      t.line(_stitches(svg(_inner), r, off: 5), t.face.ink, 1.8);
    });
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [Pose.rest, Pose(s: 1.18), Pose(s: .95), Pose.rest],
        const [0, .35, .68, 1],
        origin: const Alignment(0, .1),
        curve: Curves.easeInOut,
      );
}

/* ---------- 24 flower ---------- */

class _Flower extends TileStyle {
  const _Flower();

  @override
  int get number => 24;
  @override
  String? get material => 'rubber-flat';

  @override
  TileLetter letter(TileFace f) => const TileLetter(y: 48, size: 44, markY: 72);

  /// The six petals, none quite the size or the place of the next: middle and
  /// radius.
  static List<(Offset, double)> _petals(double Function() r) => [
    for (var k = 0; k < 6; k++)
      (
        const Offset(50, 48) +
            Offset.fromDirection(
              -pi / 2 + k * pi / 3 + _about(r, .06),
              29 + _about(r, 1.4),
            ),
        19 + _about(r, 1.3),
      ),
  ];

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    _turned(t, _about(_own(face, 3), 9), () => _bloom(t), 48);
  }

  void _bloom(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final petals = _petals(r);
    // the petals open one after another, those of the lip first
    var i = 0;
    _plump(t, (c) {
      for (final (p, size) in petals) {
        final pose = Pose.at(
          face.part(0, .85, i: i++, n: 12, step: .03),
          [
            const Pose(r: -35, s: .55).boosted(),
            const Pose(r: 5, s: 1.1).boosted(),
            Pose.rest,
          ],
          const [0, .7, 1],
        );
        t.piece(50, 48, pose, () => t.circle(p.dx, p.dy, size, c));
      }
      t.circle(50, 48, 32, c);
    });
    final late_ = face.part(.5, .5);
    final glow = late_ >= 1
        ? null
        : Pose.at(late_, const [Pose(o: 0), Pose(o: .9)]).o;
    final top = Offset(_about(r, 1.5), _about(r, 1));
    final side = Offset(_about(r, 1), _about(r, 1.5));
    _shine(t, 'M41 16Q45 8 53 8', 4.5, glow, top, .7 + r() * .3);
    _shine(t, 'M12 32Q13 24 20 22', 4.5, glow, side, .7 + r() * .3);
    if (!face.x) {
      t.piece(50, 48, Pose.at(late_, const [Pose(o: 0), Pose.rest]), () {
        final ring = oval(50, 48, face.marked ? 38 : 33);
        t.line(
          face.g ? _stitches(ring, _own(face, 1)) : ring,
          mix(f, face.i, face.g ? .6 : .4),
          2.4,
        );
      });
    }
    _rays(t, 48, 6, 37, 45, shade(f, .28), r);
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    final petals = _petals(r);
    _turned(t, _about(_own(t.face, 3), 9), () {
      _union(t, (grow, c, raw) {
        for (final (p, size) in petals) {
          t.circle(p.dx, p.dy, size + grow, c, raw: raw);
        }
        t.circle(50, 48, 32 + grow, c, raw: raw);
      });
      t.line(_stitches(oval(50, 48, 33), r, off: 5), t.face.ink, 1.8);
      _rays(t, 48, 6, 37, 45, t.face.ink, r);
    }, 48);
  }
}

/* ---------- 25 honey hexagon ---------- */

class _HoneyHexagon extends TileStyle {
  const _HoneyHexagon();

  static List<Offset> _hex(double r) => ngon(50, 48, r, 6);

  @override
  int get number => 25;
  @override
  String? get material => 'satin';

  @override
  TileLetter letter(TileFace f) =>
      const TileLetter(y: 48, markY: 74, patch: true);

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    _turned(t, _about(_own(face, 3), 4), () => _cell(t), 48);
  }

  void _cell(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final pop = Pose.at(
      face.part(.35, .65),
      [const Pose(s: 0).boosted(), const Pose(s: 1.3).boosted(), Pose.rest],
      const [0, .65, 1],
    );
    final shape = _grown(_hex(41), 6);
    _plump(t, (c) => t.fill(shape, c));
    final light = Offset(_about(r, 1.5), _about(r, 1.5));
    _shine(t, 'M16 41L29 19Q31 15 37 15', 6, null, light, .75 + r() * .25);
    _seam(t, poly(_hex(37)), const Offset(50, 48), pose: pop);
    if (face.y) {
      final c = mix(f, face.i, .6);
      final x = _about(r, 2), y = _about(r, 2), size = 4 + _about(r, .8);
      t.piece(74, 26, pop, () {
        t.circle(74 + x, 26 + y, size, c);
        t.circle(68 - y, 17 + x * .5, 6.4 - size, c);
      });
    }
    // the wax of the cell is not pressed evenly
    final wall = [
      for (final p in _hex(32)) p + Offset(_about(r, 1.3), _about(r, 1.3)),
    ];
    t.line(poly(wall), shade(f, .25), 1.6, opacity: .7);
    _bubbles(t, r);
    _under(t, 'M27 78H71L82 61', 4, drawn: .72 + r() * .28);
  }

  /// One to three bubbles held in the honey, clear of the letter.
  static void _bubbles(TileCanvas t, double Function() r) {
    final f = t.face;
    final n = 1 + (r() * 3).floor();
    // the lower flanks and the upper right, where nothing else is
    var at = (r() * 3).floor();
    for (var k = 0; k < n; k++, at++) {
      final angle = const [-.2, .5, 2.65][at % 3] + _about(r, .2);
      final p =
          const Offset(50, 48) + Offset.fromDirection(angle, 26 + _about(r, 2));
      t.line(
        oval(p.dx, p.dy, 1.4 + r() * 1.4),
        lit(f.f, f.x && f.palette.dark ? .12 : .45),
        1.3,
        opacity: f.x ? .5 : .8,
        shine: true,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    _turned(t, _about(_own(t.face, 3), 4), () {
      _union(
        t,
        (grow, c, raw) => t.fill(_grown(_hex(41), 6 + grow), c, raw: raw),
      );
      final wall = [
        for (final p in _hex(34)) p + Offset(_about(r, 1.5), _about(r, 1.5)),
      ];
      t.line(poly(wall), t.face.ink, 1.8);
    }, 48);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [
          Pose(sx: 1.15, sy: .86),
          Pose(sx: .9, sy: 1.11),
          Pose(sx: 1.06, sy: .95),
          Pose.rest,
        ],
        const [0, .33, .66, 1],
      );
}

/* ---------- 26 cloud ---------- */

class _Cloud extends TileStyle {
  const _Cloud();

  /// The three puffs, blown a little differently each time: x, y, radius.
  static List<(double, double, double)> _puffs(double Function() r) => [
    for (final (x, y, size) in const [
      (26.0, 56.0, 23.0), (50.0, 38.0, 31.0), (75.0, 55.0, 22.0), //
    ])
      (x + _about(r, 2.5), y + _about(r, 2), size + _about(r, 2)),
  ];

  /// The stray ends of the wool along the bottom and at the sides.
  static Path _fuzz(double Function() r) {
    final path = Path();
    for (final (x, y, dx, dy) in const [
      (13.0, 84.0, 2.0, -5.0),
      (23.0, 87.0, 0.0, -5.0),
      (33.0, 87.0, 0.0, -5.0),
      (43.0, 87.0, 0.0, -5.0),
      (57.0, 87.0, 0.0, -5.0),
      (67.0, 87.0, 0.0, -5.0),
      (77.0, 87.0, 0.0, -5.0),
      (87.0, 84.0, -2.0, -5.0),
      (7.0, 74.0, 5.0, -2.0),
      (93.0, 74.0, -5.0, -2.0),
    ]) {
      path
        ..moveTo(x + _about(r, 1.5), y)
        ..relativeLineTo(dx + _about(r, 1.8), dy + _about(r, 1.2));
    }
    return path;
  }

  @override
  int get number => 26;
  @override
  String? get material => 'wool';

  @override
  TileLetter letter(TileFace f) =>
      const TileLetter(y: 53, size: 46, markY: 80, patch: true);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final next = _own(face);
    final puffs = _puffs(next);
    for (var i = 0; i < puffs.length; i++) {
      final (x, y, r) = puffs[i];
      final pose = Pose.at(
        face.part(0, .75, i: i, n: 3, step: .12),
        [
          const Pose(s: .45).boosted(),
          const Pose(s: 1.12).boosted(),
          Pose.rest,
        ],
        const [0, .65, 1],
      );
      t.piece(x, y, pose, () => t.circle(x, y, r, f));
    }
    t.rect(4, 50, 92, 39, 19.5, f);
    final c = mix(f, face.i, .6);
    if (face.g) {
      final sewn = _stitches(svg('M22 81H32M68 81H78'), _own(face, 1), off: 5);
      t.line(sewn, c, 2.6);
    }
    if (face.y) t.circle(78, 54, 3.5, c);
    t.line(_fuzz(next), _detail(face), 1.8);
  }

  @override
  void paintBlank(TileCanvas t) {
    final next = _own(t.face);
    final puffs = _puffs(next);
    _union(t, (grow, c, raw) {
      for (final (x, y, r) in puffs) {
        t.circle(x, y, r + grow, c, raw: raw);
      }
      final w = 92 + 2 * grow, h = 39 + 2 * grow;
      t.rect(4 - grow, 50 - grow, w, h, 19.5 + grow, c, raw: raw);
    });
    t.line(_stitches(svg('M23 82H77'), next, off: 5), t.face.ink, 2);
    // the two curls, each on its puff
    final (lx, ly, _) = puffs[0];
    final (mx, my, _) = puffs[1];
    t.line(
      svg('M14 56Q14 43 25 40').shift(Offset(lx - 26, ly - 56)),
      t.face.ink,
      1.6,
    );
    t.line(
      svg('M33 30Q39 14 56 15').shift(Offset(mx - 50, my - 38)),
      t.face.ink,
      1.6,
    );
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [Pose(y: 3), Pose(y: -4), Pose.rest],
        const [0, .55, 1],
        curve: Curves.easeInOut,
      );
}

/* ---------- 27 dewdrop ---------- */

class _Dewdrop extends TileStyle {
  const _Dewdrop();

  /// The drop, its tip drawn over to one side and its belly fuller or
  /// flatter.
  static Path _shape(double Function() r) {
    final tip = _about(r, 4), left = _about(r, 1.8), right = _about(r, 1.8);
    return Path()
      ..moveTo(50 + tip, 2)
      ..cubicTo(58 + tip, 2, 60 + tip * .6, 8, 66 + tip * .4, 14)
      ..cubicTo(80, 27, 92 + right, 42, 92 + right, 58)
      ..cubicTo(92 + right, 82, 74, 93, 50, 93)
      ..cubicTo(26, 93, 8 + left, 82, 8 + left, 58)
      ..cubicTo(8 + left, 42, 20, 27, 34 + tip * .4, 14)
      ..cubicTo(40 + tip * .6, 8, 42 + tip, 2, 50 + tip, 2)
      ..close();
  }

  /// One or two beads of water caught on the drop, clear of the letter.
  static void _beads(TileCanvas t, double Function() r, Color c) {
    final n = 1 + (r() * 2).floor();
    var at = (r() * 3).floor();
    for (var k = 0; k < n; k++, at++) {
      final (x, y) = const [(79.0, 60.0), (22.0, 72.0), (50.0, 15.0)][at % 3];
      t.line(
        oval(x + _about(r, 2.5), y + _about(r, 3), 1 + r() * 1.3),
        c,
        1.6 + r(),
        shine: true,
      );
    }
  }

  @override
  int get number => 27;
  @override
  String? get material => 'glass';

  @override
  TileLetter letter(TileFace f) => const TileLetter(y: 52, size: 44, markY: 76);

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    final r = _own(face);
    final shape = _shape(r);
    final high = Offset(_about(r, 2), _about(r, 2.5));
    final low = Offset(_about(r, 2.5), _about(r, 1));
    final long = .7 + r() * .3, short = .6 + r() * .4;
    _plump(t, (c) => t.fill(shape, c));
    _shine(t, 'M18 56Q18 45 28 33', 6, null, high, long);
    _seam(
      t,
      svg(
        'M50 11C58 18 83 39 83 58C83 76 68 84 50 84C32 84 17 76 17 58'
        'C17 39 42 18 50 11Z',
      ),
      const Offset(50, 47.5),
    );
    if (face.y) {
      t.circle(62 + low.dx, 23 + low.dx, 3.6, away(face.f, face.i, .55));
    }
    _gleam(t, 'M36 87Q58 91 76 80', 3.5, .7, drawn: short);
    _beads(
      t,
      r,
      lit(
        face.f,
        face.x && face.palette.dark ? .12 : .6,
      ).withValues(alpha: face.x ? .5 : .85),
    );
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    final r = _own(t.face);
    t.sheet(_shape(r));
    final water = lit(p.blank, p.dark ? .16 : .85);
    t.line(
      svg('M18 56Q18 45 28 33').shift(Offset(_about(r, 2), _about(r, 2.5))),
      water,
      4.5,
      shine: true,
      drawn: .7 + r() * .3,
    );
    t.line(svg('M36 86Q58 90 76 79'), t.face.ink, 2, drawn: .6 + r() * .4);
    _beads(t, r, t.face.ink);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [
          Pose(sx: .82, sy: 1.2, y: -9),
          Pose(sx: 1.19, sy: .8, y: 1),
          Pose(sx: .95, sy: 1.06),
          Pose.rest,
        ],
        const [0, .4, .72, 1],
        origin: Alignment.bottomCenter,
        curve: Curves.easeIn,
      );
}

/* ---------- 28 plump star ---------- */

class _PlumpStar extends TileStyle {
  const _PlumpStar();

  @override
  int get number => 28;
  @override
  String? get material => 'brushed';

  @override
  TileLetter letter(TileFace f) => const TileLetter(y: 51, size: 40, markY: 73);

  /// How much longer or shorter each of the five arms was stuffed.
  static List<double> _arms(double Function() r) => [
    for (var k = 0; k < 5; k++) _about(r, 1.8),
  ];

  /// [_star] with each tip of its own length.
  static List<Offset> _points(double r1, double r2, List<double> arms) => [
    for (final (k, p) in _star(r1, r2).indexed)
      k.isOdd
          ? p
          : p + Offset.fromDirection(-pi / 2 + k * pi / 5, arms[k ~/ 2]),
  ];

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    _turned(t, _about(_own(face, 3), 6), () => _sewn(t), 52);
  }

  void _sewn(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final arms = _arms(r);
    final high = Offset(_about(r, 1), _about(r, 1));
    final low = Offset(_about(r, 1.2), _about(r, 1.2));
    final shape = _grown(_points(45, 30, arms), 6.5);
    _plump(t, (c) => t.fill(shape, c));
    _shine(t, 'M27 43Q34 41 37 34', 5, null, high, .75 + r() * .25);
    _seam(t, poly(_points(43, 29.5, arms)), const Offset(50, 48));
    if (face.y) {
      t.circle(50 + low.dx, 17 - arms[0] + low.dy, 3.6, mix(f, face.i, .6));
    }
    _gleam(t, 'M88 43L75 53', 3.5, .75, by: low, drawn: .7 + r() * .3);
    _rays(t, 52, 5, 30, 43, shade(f, .28), r);
    if (face.after >= 1) return;
    // sparkles while it lands, only one by hand
    const sparks = [(10.0, 16.0), (90.0, 20.0), (86.0, 86.0)];
    for (var j = 0; j < (face.quick ? 1 : sparks.length); j++) {
      final (x, y) = sparks[j];
      final pose = Pose.at(face.part(.2 + j * .1, .6), const [
        Pose(s: 0),
        Pose(s: 1.2, r: 45),
        Pose(s: 0, r: 90),
      ]);
      if (pose.sx <= 0) continue;
      t.piece(x, y, pose, () {
        t.fill(
          svg(
            'M$x ${y - 9}l2.5 6.5l6.5 2.5l-6.5 2.5l-2.5 6.5'
            'l-2.5-6.5l-6.5-2.5l6.5-2.5z',
          ),
          face.palette.pk,
        );
      });
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    final arms = _arms(r);
    _turned(t, _about(_own(t.face, 3), 6), () {
      _union(
        t,
        (grow, c, raw) =>
            t.fill(_grown(_points(45, 30, arms), 6.5 + grow), c, raw: raw),
      );
      _rays(t, 52, 5, 34, 45, t.face.ink, r);
    }, 52);
  }

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _body(
        t,
        const [Pose(s: .8, r: -70), Pose(s: 1.08, r: 9), Pose.rest],
        const [0, .65, 1],
        origin: const Alignment(0, .04),
      );
}
