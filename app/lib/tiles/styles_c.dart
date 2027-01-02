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
  // (the place, not the seed: a tile keeps its shape when it is coloured)
  final r = rnd((f.place + salt * 7919) * 48271 % 2147483646 + 1);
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

/// Cross stitches along [path], each a little off the last.
Path _crosses(Path path, double Function() r, {double every = 8.5}) {
  final out = Path();
  for (final m in path.computeMetrics()) {
    for (var at = r() * 4 + 2; at < m.length - 2; at += every) {
      final p = m.getTangentForOffset(at)!.position;
      final a = 2.3 + _about(r, .5), b = 2.3 + _about(r, .5);
      out
        ..moveTo(p.dx - a, p.dy - b)
        ..lineTo(p.dx + a, p.dy + b)
        ..moveTo(p.dx + a, p.dy - b)
        ..lineTo(p.dx - a, p.dy + b);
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

/// The stitched line of a right-place shape, in running stitch, crosses, two
/// fine rows or long stitches tied with knots; with the colour-blind bar it
/// stands a little further out. [centre] is where [pose] scales about.
void _seam(TileCanvas t, Path path, Offset centre, {Pose pose = Pose.rest}) {
  final f = t.face;
  if (!f.g) return;
  final r = _own(f, 1);
  final way = f.pick(4, 11);
  final sewn = switch (way) {
    1 => _crosses(path, r),
    2 => _stitches(path, r, on: 2.2, off: 3.4),
    3 => _stitches(path, r, on: 8, off: 6),
    _ => _stitches(path, r),
  };
  void stitch() {
    final c = mix(f.f, f.i, .6);
    t.line(sewn, c, way == 1 ? 1.7 : (way == 3 ? 2 : 2.4));
    if (way == 3) {
      // a knot between each two
      for (final m in sewn.computeMetrics()) {
        final p = m.getTangentForOffset(0)!.position;
        t.circle(p.dx, p.dy, 1.7, c);
      }
    }
  }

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
  bool get loose => true;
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

  /// The 16 places round the edge, as (row, column), going round.
  static const _places = <(int, int)>[
    (0, 0), (0, 1), (0, 2), (0, 3), (0, 4), (1, 4), (2, 4), (3, 4), //
    (4, 4), (4, 3), (4, 2), (4, 1), (4, 0), (3, 0), (2, 0), (1, 0),
  ];

  static Path _cut(List<double> xy, double Function() j) => poly([
    for (var n = 0; n < xy.length; n += 2) Offset(xy[n] + j(), xy[n + 1] + j()),
  ]);

  /// The stones round the edge, going round, as this tile was laid: squares,
  /// squares halved, pebbles or long stones breaking joint. [a] is where the
  /// first starts, [step] the square's room and [side] the square.
  static List<Path> _laid(
    int way,
    double a,
    double step,
    double side,
    double Function() j,
  ) {
    if (way == 3) {
      // long and short: the courses at head and foot, then the sides
      final end = a + 4 * step + side;
      final w = end - a;
      List<double> course(double y, List<double> at) => [...at, y];
      final head = course(a, [0, .36, .62, 1]);
      final foot = course(end - side, [0, .24, .66, 1]);
      Path stone(double x0, double y0, double x1, double y1) =>
          _cut([x0, y0, x1, y0, x1, y1, x0, y1], j);
      final gap = step - side;
      final in0 = a + step, in1 = end - step;
      final mid = in0 + (in1 - in0) * .58;
      final mid2 = in0 + (in1 - in0) * .42;
      return [
        for (var k = 0; k < 3; k++)
          stone(a + head[k] * w, a, a + head[k + 1] * w - gap, a + side),
        stone(end - side, in0, end, mid - gap),
        stone(end - side, mid, end, in1),
        for (var k = 2; k >= 0; k--)
          stone(a + foot[k] * w, end - side, a + foot[k + 1] * w - gap, end),
        stone(a, mid2, a + side, in1),
        stone(a, in0, a + side, mid2 - gap),
      ];
    }
    final out = <Path>[];
    for (final (row, col) in _places) {
      final x = col * step + a, y = row * step + a;
      switch (way) {
        case 1:
          // halved, corner to corner, the cuts turning as they go
          final s = side;
          if ((row + col).isEven) {
            out
              ..add(_cut([x, y, x + s - 1.6, y, x, y + s - 1.6], j))
              ..add(_cut([x + s, y + 1.6, x + s, y + s, x + 1.6, y + s], j));
          } else {
            out
              ..add(_cut([x + 1.6, y, x + s, y, x + s, y + s - 1.6], j))
              ..add(_cut([x, y + 1.6, x + s - 1.6, y + s, x, y + s], j));
          }
        case 2:
          // river pebbles
          final c = Offset(x + side / 2, y + side / 2);
          final turn = j();
          final pts = [
            for (final p in ngon(0, 0, side * .53, 8, turn))
              c + p * (1 + j() / 14),
          ];
          final path = Path()
            ..moveTo((pts[7].dx + pts[0].dx) / 2, (pts[7].dy + pts[0].dy) / 2);
          for (var k = 0; k < 8; k++) {
            final p = pts[k], q = pts[(k + 1) % 8];
            path.quadraticBezierTo(
              p.dx,
              p.dy,
              (p.dx + q.dx) / 2,
              (p.dy + q.dy) / 2,
            );
          }
          out.add(path..close());
        default:
          out.add(
            _cut([x, y, x + side, y, x + side, y + side, x, y + side], j),
          );
      }
    }
    return out;
  }

  /// The middle stone, its corners kept, clipped or rounded.
  static Path _middle(int way, double at, double side) => switch (way) {
    1 => poly(ngon(50, 50, side * .56, 8, pi / 8)),
    2 => rrect(at, at, side, side, side * .3),
    _ => rrect(at, at, side, side, 5),
  };

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, bg = face.palette.bg;
    final r = _own(face);
    double j() => (r() - .5) * 3.6;
    final way = face.pick(4);
    final stones = _laid(way, 1.5, 20, 17, j);
    final n = stones.length;
    // how the lighter and darker stones fall, and how they are set
    final tones = face.pick(3, 1), sets = face.pick(3, 2);
    for (var k = 0; k < n; k++) {
      final q = stones[k];
      final dark = switch (tones) {
        1 => k % 3 == 0,
        2 => k < n / 4 || (k >= n / 2 && k < 3 * n / 4),
        _ => k.isOdd,
      };
      final Color c;
      if (face.g) {
        c = [
          f,
          lit(f, .22),
          shade(f, .18),
        ][tones == 0 ? (r() * 3).floor() : (dark ? 2 : (r() * 2).floor())];
      } else if (face.y) {
        c = !dark
            ? [f, lit(f, .2), shade(f, .12)][(r() * 3).floor()]
            : mix(f, bg, .62);
      } else {
        // some are gone from a grey tile
        if (r() <= .3) continue;
        c = mix(f, bg, r() * .3);
      }
      final at = q.getBounds().center;
      final (dx, dy, turn) = _from[k % 8];
      final pose = switch (sets) {
        // dropped in from above
        1 => Pose.at(
          face.part((k % 5) * .06, .7),
          [Pose(y: -26, r: turn / 3, o: 0).boosted(), Pose.rest],
          null,
          const Cubic(.3, 1.4, .6, 1),
        ),
        // laid one after another round the edge
        2 => Pose.at(face.part(0, .7, i: k, n: n, step: .3 / n), [
          const Pose(s: 1.7, o: 0).boosted(),
          Pose.rest,
        ]),
        // flown in from all round
        _ => Pose.at(
          face.part((k % 8) * .02, .8),
          [Pose(x: dx, y: dy, r: turn, o: 0).boosted(), Pose.rest],
          null,
          const Cubic(.3, 1.4, .6, 1),
        ),
      };
      t.piece(at.dx, at.dy, pose, () => t.fill(q, c));
    }
    t.still(() {
      t.fill(_middle(face.pick(3, 3), 19.5, 61), f);
      if (!face.x) {
        // five catch the light, not the same five on every tile
        final g = _own(face, 2);
        for (var k = 0; k < 5; k++) {
          final at = (k * n / 5 + g() * n / 5).floor() % n;
          final b = stones[at].getBounds();
          final x = b.left + min(3.5, b.width / 4), y = b.top + 3.5;
          final d = way == 2
              ? 'M$x ${y + 6}Q$x $y ${x + 6} $y'
              : (way == 1
                    ? 'M${b.center.dx - 3} ${b.center.dy}l6 0'
                    : 'M$x ${y + 7}V${y}H${x + 7}');
          _gleam(t, d, 2.4, 1);
        }
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    double j() => (r() - .5) * 2.4;
    t.sheet(rrect(1, 1, 98, 98, 7));
    for (final q in _laid(t.face.pick(4), 4, 19, 15, j)) {
      t.fill(q, t.face.palette.blank);
      t.line(q, t.face.ink, 1.5);
    }
    t.fill(_middle(t.face.pick(3, 3), 21.5, 57), t.face.palette.blank);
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

  /// The creases round the buttonholes: pulled out to both sides, in three
  /// long folds or gathered in a fan below. No two buttons pulled alike.
  static Path _creases(int way, double Function() r) {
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

    switch (way) {
      case 1:
        crease(36, 14, -8, -1, -15, 6);
        crease(64, 14, 8, -1, 15, 6);
        crease(50, 21, 1, 3, 0, 6);
      case 2:
        crease(39, 19, -6, 2, -12, 9);
        crease(44, 21, -3, 3, -5, 8);
        crease(50, 21, 0, 3, 0, 7);
        crease(56, 21, 3, 3, 5, 8);
        crease(61, 19, 6, 2, 12, 9);
      default:
        crease(37, 12, -5, -2, -9, 1);
        crease(63, 12, 5, -2, 9, 1);
        crease(43, 18, -3, 4, -8, 5);
        crease(57, 18, 3, 4, 8, 5);
    }
    return path;
  }

  /// The holes of this tile's button: two, four or three.
  static List<Offset> _holes(int way) => switch (way) {
    1 => const [Offset(45, 10), Offset(55, 10), Offset(45, 18), Offset(55, 18)],
    2 => const [Offset(50, 9), Offset(44, 17.5), Offset(56, 17.5)],
    _ => const [Offset(43, 14), Offset(57, 14)],
  };

  /// The thread through them.
  static String _thread_(int way) => switch (way) {
    1 => 'M45 10L55 18M55 10L45 18',
    2 => 'M50 9L44 17.5H56Z',
    _ => 'M43 14Q50 12.5 57 14',
  };

  /// Puckers where the cover was drawn tight round the rim: (angle, ...).
  static void _puckers(TileCanvas t, int way, double turn, Color c) {
    final at = switch (way) {
      0 => const [pi, 0.0],
      1 => const [2.55, .6, pi * 1.5 - .95, pi * 1.5 + .95],
      2 => const [2.75, 3.35, -.21, .4],
      _ => const <double>[],
    };
    for (final a0 in at) {
      final a = a0 + turn;
      for (final (off, len) in const [(-.09, 6.0), (.02, 10.0), (.12, 5.0)]) {
        final from = const Offset(50, 48) + Offset.fromDirection(a + off, 45);
        final to =
            const Offset(50, 48) + Offset.fromDirection(a + off * .4, 45 - len);
        t.line(
          Path()
            ..moveTo(from.dx, from.dy)
            ..lineTo(to.dx, to.dy),
          c,
          1.5,
          opacity: .8,
        );
      }
    }
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final turn = _about(r, 18);
    final light = Offset(_about(r, 1.5), _about(r, 1.5));
    // stuffed by hand: never quite round
    final body = oval(50, 48, 46 + _about(r, 1.6), 46 + _about(r, 1.6));
    _plump(t, (c) => t.fill(body, c));
    final other = face.pick(2, 1) == 1;
    _shine(
      t,
      other ? 'M84 36A36 36 0 0 0 64 15' : 'M16 36A36 36 0 0 1 36 15',
      6,
      null,
      light,
      .82 + r() * .18,
    );
    _seam(t, svg('M50 10.5a37.5 37.5 0 1 1-.1 0z'), const Offset(50, 48));
    _puckers(t, face.pick(4, 2), _about(r, .12), shade(f, .3));
    // the button sits as it was sewn on: a little round
    final holes = face.pick(3, 3);
    _turned(t, turn, () {
      if (face.y) {
        final c = mix(f, face.i, .6);
        for (final p in _holes(holes)) {
          t.circle(p.dx, p.dy, holes == 0 ? 3.2 : 2.6, c);
        }
        t.line(svg(_thread_(holes)), c, 1.5);
      }
      t.line(_creases(face.pick(3, 4), r), shade(f, .3), 1.6, opacity: .8);
    }, 48);
    _under(t, other ? 'M24 80Q44 94 70 84' : 'M22 77Q50 97 78 77', 3);
  }

  @override
  void paintBlank(TileCanvas t) {
    final face = t.face;
    final r = _own(face);
    final turn = _about(r, 18);
    final rx = 47 + _about(r, 1.6), ry = 47 + _about(r, 1.6);
    _union(
      t,
      (grow, c, raw) => t.fill(oval(50, 50, rx + grow, ry + grow), c, raw: raw),
    );
    t.line(_stitches(oval(50, 50, 39), r, off: 5), face.ink, 1.6);
    final holes = face.pick(3, 3);
    _turned(t, turn, () {
      t.canvas.save();
      t.canvas.translate(0, 1);
      for (final p in _holes(holes)) {
        t.circle(p.dx, p.dy, holes == 0 ? 2.8 : 2.3, face.ink);
      }
      t.line(svg(_thread_(holes)), face.ink, 1.3);
      t.canvas.restore();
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
    final top = 10 + _about(r, 4), right = 90 + _about(r, 4);
    final bottom = 86 + _about(r, 4), left = 10 + _about(r, 4);
    final a = _about(r, 2.4), b = _about(r, 2.4);
    final c = _about(r, 2.4), d = _about(r, 2.4);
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

  /// The piping: square-set, cut at the corners or rounded.
  static const _inner = [
    'M24 13Q50 17 76 13Q87 12 87 23Q83 48 87 72Q88 84 76 83Q50 79 24 83'
        'Q12 84 13 72Q17 48 13 23Q13 12 24 13Z',
    'M24 13H76L87 24V72L76 83H24L13 72V24Z',
    'M50 12C76 12 87 22 87 48C87 74 76 84 50 84C24 84 13 74 13 48'
        'C13 22 24 12 50 12Z',
  ];

  /// How the corners and sides were finished: creases at the corners, pleats
  /// down the sides or folds gathered at head and foot.
  static Path _creases(int way, double Function() r) {
    final path = Path();
    final at = switch (way) {
      1 => const [
        (5.0, 36.0, 10.0, 3.0), (5.0, 47.0, 12.0, 0.0), //
        (5.0, 58.0, 10.0, -3.0), (95.0, 36.0, -10.0, 3.0),
        (95.0, 47.0, -12.0, 0.0), (95.0, 58.0, -10.0, -3.0),
      ],
      2 => const [
        (38.0, 8.0, -3.0, 9.0), (50.0, 9.0, 0.0, 8.0), //
        (62.0, 8.0, 3.0, 9.0), (38.0, 89.0, -3.0, -7.0),
        (62.0, 89.0, 3.0, -7.0),
      ],
      _ => const [
        (6.0, 8.0, 8.0, 6.0), (9.0, 6.0, 4.0, 9.0), //
        (94.0, 8.0, -8.0, 6.0), (91.0, 6.0, -4.0, 9.0),
        (6.0, 89.0, 8.0, -6.0), (94.0, 89.0, -8.0, -6.0),
      ],
    };
    for (final (x, y, dx, dy) in at) {
      path
        ..moveTo(x, y)
        ..relativeLineTo(dx + _about(r, 2.5), dy + _about(r, 2.5));
    }
    return path;
  }

  /// What was sewn on: nothing, tassels at the corners, or a patch.
  static void _trim(
    TileCanvas t,
    int way,
    double Function() r,
    Color c,
    Color cloth,
  ) {
    switch (way) {
      case 1:
        // tassels, tied at the four corners
        for (final (x, y, dx, dy) in const [
          (10.0, 10.0, -1.0, -1.0), (90.0, 10.0, 1.0, -1.0), //
          (10.0, 86.0, -1.0, 1.0), (90.0, 86.0, 1.0, 1.0),
        ]) {
          for (var k = -1; k <= 1; k++) {
            t.line(
              Path()
                ..moveTo(x, y)
                ..relativeLineTo(
                  dx * 8 + k * 3.2 * dy + _about(r, 1),
                  dy * 8 - k * 3.2 * dx + _about(r, 1),
                ),
              cloth,
              2,
            );
          }
          t.circle(x, y, 2.6, c);
        }
      case 2 || 3:
        // a square of other cloth over a worn corner
        final right = way == 2;
        _turned(t, _about(r, 10), () {
          final x = right ? 73.0 : 11.0;
          final y = right ? 67.0 : 11.0;
          final patch = rrect(x, y, 16, 15, 2);
          t.fill(patch, mix(cloth, c, .35));
          t.line(
            _stitches(rrect(x + 2.5, y + 2.5, 11, 10, 1), r, on: 2, off: 2.6),
            c,
            1.3,
          );
        });
    }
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
    final r = _own(face);
    final shape = _shape(r);
    final inner = svg(_inner[face.pick(3, 1)]);
    _turned(t, _about(_own(face, 3), 4), () {
      _plump(t, (c) => t.fill(shape, c), matte: true);
      // (asked for only now: what is above does not move)
      final fade = Pose.at(face.part(.3, .7), const [Pose(o: 0), Pose.rest]);
      _seam(t, inner, const Offset(50, 48), pose: fade);
      if (face.y) {
        final way = face.pick(3, 2);
        t.piece(
          50,
          48,
          fade,
          () => t.line(
            svg(switch (way) {
              1 =>
                'M13 18h10M18 13v10M77 18h10M82 13v10'
                    'M13 78h10M18 73v10M77 78h10M82 73v10',
              2 => 'M14 22l8-8M14 28l14-14M86 74l-8 8M86 68l-14 14',
              _ => 'M13 13l5 5M87 13l-5 5M13 83l5-5M87 83l-5-5',
            }),
            mix(f, face.i, .55),
            way == 0 ? 3 : 2.2,
          ),
        );
      }
      t.still(() {
        if (!face.g) t.line(inner, _detail(face), 1.8);
        t.line(_creases(face.pick(3, 3), r), shade(f, .3), 1.5);
        _trim(t, face.pick(4, 4), r, mix(f, face.i, .5), f);
      });
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    final shape = _shape(r);
    _turned(t, _about(_own(t.face, 3), 4), () {
      t.sheet(shape);
      t.line(
        _stitches(svg(_inner[t.face.pick(3, 1)]), r, off: 5),
        t.face.ink,
        1.6,
      );
      t.line(_creases(t.face.pick(3, 3), r), t.face.ink, 1.6);
      final trim = t.face.pick(4, 4);
      if (trim == 1) {
        for (final (x, y) in const [
          (10.0, 10.0),
          (90.0, 10.0),
          (10.0, 86.0),
          (90.0, 86.0),
        ]) {
          t.circle(x, y, 2.4, t.face.ink);
        }
      } else if (trim > 1) {
        t.line(
          rrect(trim == 2 ? 74 : 11, trim == 2 ? 68 : 11, 14, 13, 2),
          t.face.ink,
          1.2,
          dash: const [2.5, 2],
        );
      }
    });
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

  /// What one lobe or the point carries: a button, a patch, a little heart
  /// let in, or a darned hole.
  static void _keepsake(TileCanvas t, double Function() r, Color c) {
    final face = t.face;
    final way = face.pick(5, 1);
    final x = face.pick(2, 2) == 0 ? 22.0 : 78.0;
    t.canvas.save();
    t.canvas.translate(x, 25);
    t.canvas.rotate(_about(r, .35));
    switch (way) {
      case 1:
        t.ring(0, 0, 7.5, c, 2);
        for (final dx in const [-2.4, 2.4]) {
          t.circle(dx, 0, 1.3, c);
        }
        t.line(svg('M-2.4 0H2.4'), c, 1.1);
      case 2:
        t.line(rrect(-7, -6, 14, 12, 2), c, 1.4, dash: const [3, 2]);
        t.line(svg('M-4 -2L4 3M-4 3L4 -2'), c, 1.2);
      case 3:
        t.fill(
          svg('M0 7C-4 4-8 1-8-3C-8-7-2-8 0-4C2-8 8-7 8-3C8 1 4 4 0 7Z'),
          c,
          opacity: .85,
        );
      case 4:
        for (var k = -1; k <= 1; k++) {
          t.line(svg('M-6 ${k * 3.5}H6'), c, 1.2);
          t.line(svg('M${k * 3.5} -6V6'), c, 1.2);
        }
    }
    t.canvas.restore();
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    final r = _own(face);
    // no two cut quite upright, and the metal catches the light where it will
    final turn = _about(r, 10);
    final high = Offset(_about(r, 1.8), _about(r, 1.8));
    final low = Offset(_about(r, 2), _about(r, 2));
    final long = .7 + r() * .3, short = .55 + r() * .45;
    final other = face.pick(2, 3) == 1;
    _turned(t, turn, () {
      _plump(t, (c) => t.fill(svg(_shape), c));
      _shine(
        t,
        other ? 'M87 30Q87 15 72 13' : 'M13 30Q13 15 28 13',
        6,
        null,
        high,
        long,
      );
      _seam(t, svg(_inner), const Offset(50, 47.5));
      if (face.y) {
        final c = mix(face.f, face.i, .6);
        final x = (other ? 23.0 : 77.0) + high.dx, y = 20 + high.dy;
        switch (face.pick(3, 4)) {
          case 1:
            t.circle(x - 4, y - 1.5, 2.8, c);
            t.circle(x + 3, y + 2, 2.8, c);
          case 2:
            t.ring(x, y, 4, c, 2.4);
          default:
            t.circle(x, y, 4, c);
        }
      }
      _gleam(
        t,
        other ? 'M15 56Q22 69 37 80' : 'M85 56Q78 69 63 80',
        3.5,
        .65,
        by: low,
        drawn: short,
      );
      if (!face.g) t.line(svg(_inner), _detail(face), 1.6, opacity: .7);
      if (!face.y) _keepsake(t, r, _detail(face));
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    final turn = _about(r, 10);
    _turned(t, turn, () {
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

  /// Five, six or eight petals by this tile's flower.
  static int _count(TileFace f) => const [6, 5, 8][f.pick(3)];

  /// The petals, none quite the size or the place of the next: middle and
  /// radius.
  static List<(Offset, double)> _petals(int n, double Function() r) {
    final (far, size) = switch (n) {
      5 => (27.0, 21.5),
      8 => (33.0, 14.5),
      _ => (29.0, 19.0),
    };
    return [
      for (var k = 0; k < n; k++)
        (
          const Offset(50, 48) +
              Offset.fromDirection(
                -pi / 2 + k * 2 * pi / n + _about(r, .06),
                far + _about(r, 1.4),
              ),
          size + _about(r, 1.3),
        ),
    ];
  }

  static double _turn(TileFace f) => _about(_own(f, 3), 22);

  @override
  void paint(TileCanvas t) {
    _turned(t, _turn(t.face), () => _bloom(t), 48);
  }

  void _bloom(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final n = _count(face);
    final petals = _petals(n, r);
    // the petals open one after another: round one way, the other, or in pairs
    final opens = face.pick(3, 1);
    var k = 0;
    _plump(t, (c) {
      // (the lip is drawn first, then the flower: each petal keeps its turn)
      for (final (p, size) in petals) {
        final at = k++ % n;
        final i = switch (opens) {
          1 => n - 1 - at,
          2 => at.isEven ? at ~/ 2 : n - 1 - at ~/ 2,
          _ => at,
        };
        final way = opens == 1 ? -1.0 : 1.0;
        final pose = Pose.at(
          face.part(0, .85, i: i, n: n, step: .2 / n),
          [
            Pose(r: -35 * way, s: .55).boosted(),
            Pose(r: 5 * way, s: 1.1).boosted(),
            Pose.rest,
          ],
          const [0, .7, 1],
        );
        t.piece(50, 48, pose, () => t.circle(p.dx, p.dy, size, c));
      }
      t.still(() => t.circle(50, 48, 32, c));
    });
    final late_ = face.part(.5, .5);
    final glow = late_ >= 1
        ? null
        : Pose.at(late_, const [Pose(o: 0), Pose(o: .9)]).o;
    final top = Offset(_about(r, 1.5), _about(r, 1));
    final side = Offset(_about(r, 1), _about(r, 1.5));
    final topTo = .7 + r() * .3, sideTo = .7 + r() * .3;
    // (coming up it is as strong as the light allows, whatever the colour)
    final full = glow == null ? null : 1.0;
    t.piece(50, 48, Pose(o: glow ?? 1), () {
      _shine(t, 'M41 16Q45 8 53 8', 4.5, full, top, topTo);
      _shine(t, 'M12 32Q13 24 20 22', 4.5, full, side, sideTo);
    });
    if (!face.x) {
      t.piece(50, 48, Pose.at(late_, const [Pose(o: 0), Pose.rest]), () {
        final radius = face.marked ? 38.0 : 33.0;
        final ring = oval(50, 48, radius);
        final c = mix(f, face.i, face.g ? .6 : .4);
        switch (face.pick(3, 2)) {
          case 1:
            // ringed with pollen
            for (var m = 0; m < 22; m++) {
              final a = m * pi / 11;
              final far = radius + (m.isEven ? .8 : -.8);
              t.circle(
                50 + far * cos(a),
                48 + far * sin(a),
                face.g ? 2 : 1.4,
                c,
              );
            }
          case 2:
            // a scalloped cup
            final cup = Path()..moveTo(50, 48 - radius);
            const bites = 16;
            for (var m = 0; m < bites; m++) {
              final a = -pi / 2 + (m + .5) * 2 * pi / bites;
              final b = -pi / 2 + (m + 1) * 2 * pi / bites;
              cup.quadraticBezierTo(
                50 + (radius + 3.6) * cos(a),
                48 + (radius + 3.6) * sin(a),
                50 + radius * cos(b),
                48 + radius * sin(b),
              );
            }
            t.line(cup, c, face.g ? 2.4 : 1.6);
          default:
            t.line(face.g ? _stitches(ring, _own(face, 1)) : ring, c, 2.4);
        }
      });
    }
    t.still(() => _veins(t, n, shade(f, .28), r));
  }

  /// What is drawn down each petal: a vein, a pair of them or a seed.
  void _veins(TileCanvas t, int n, Color c, double Function() r) {
    switch (t.face.pick(3, 3)) {
      case 1:
        for (var k = 0; k < n; k++) {
          final a = -pi / 2 + k * 2 * pi / n;
          for (final off in const [-.09, .09]) {
            final p =
                const Offset(50, 48) + Offset.fromDirection(a + off * .5, 37);
            final q =
                const Offset(50, 48) +
                Offset.fromDirection(a + off * 1.5, 43.5 + _about(r, 1.2));
            t.line(
              Path()
                ..moveTo(p.dx, p.dy)
                ..lineTo(q.dx, q.dy),
              c,
              1.5,
            );
          }
        }
      case 2:
        for (var k = 0; k < n; k++) {
          final a = -pi / 2 + k * 2 * pi / n;
          final p =
              const Offset(50, 48) +
              Offset.fromDirection(a + _about(r, .05), 41);
          t.circle(p.dx, p.dy, 2.2 + _about(r, .4), c);
        }
      default:
        _rays(t, 48, n, 37, 45, c, r);
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    final n = _count(t.face);
    final petals = _petals(n, r);
    _turned(t, _turn(t.face), () {
      _union(t, (grow, c, raw) {
        for (final (p, size) in petals) {
          t.circle(p.dx, p.dy, size + grow, c, raw: raw);
        }
        t.circle(50, 48, 32 + grow, c, raw: raw);
      });
      t.line(_stitches(oval(50, 48, 33), r, off: 5), t.face.ink, 1.8);
      _veins(t, n, t.face.ink, r);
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

  static double _turn(TileFace f) => _about(_own(f, 3), 9);

  @override
  void paint(TileCanvas t) {
    _turned(t, _turn(t.face), () => _cell(t), 48);
  }

  /// The wall of the cell: one, two, one braced to the rim, or pinched into
  /// its corners. [ink] draws them all.
  static void _walls(TileCanvas t, double Function() r, Color ink, double out) {
    List<Offset> wall(double size) => [
      for (final p in _hex(size)) p + Offset(_about(r, 1.3), _about(r, 1.3)),
    ];
    switch (t.face.pick(4, 1)) {
      case 1:
        t.line(poly(wall(out + 1)), ink, 1.4, opacity: .7);
        t.line(poly(wall(out - 4)), ink, 1.2, opacity: .7);
      case 2:
        final w = wall(out - 1);
        t.line(poly(w), ink, 1.6, opacity: .7);
        final rim = _hex(out + 9);
        for (var k = 0; k < 6; k++) {
          t.line(
            Path()
              ..moveTo(w[k].dx, w[k].dy)
              ..lineTo(rim[k].dx, rim[k].dy),
            ink,
            1.6,
            opacity: .7,
          );
        }
      case 3:
        final w = wall(out + 3);
        final path = Path()..moveTo(w[0].dx, w[0].dy);
        for (var k = 1; k <= 6; k++) {
          final a = w[k - 1], b = w[k % 6];
          final c =
              const Offset(50, 48) + ((a + b) / 2 - const Offset(50, 48)) * .88;
          path.quadraticBezierTo(c.dx, c.dy, b.dx, b.dy);
        }
        t.line(path, ink, 1.6, opacity: .7);
      default:
        t.line(poly(wall(out)), ink, 1.6, opacity: .7);
    }
  }

  /// The honey run over the lip: where each drop hangs, how long and how fat.
  static List<(double, double, double)> _drips(TileFace f) =>
      switch (f.pick(4, 2)) {
        1 => const [(34, 10, 4.2)],
        2 => const [(66, 8, 3.8)],
        3 => const [(30, 6, 3), (41, 10, 3.4)],
        _ => const [],
      };

  void _cell(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final shape = _grown(_hex(41), 6);
    _plump(t, (c) => t.fill(shape, c));
    // (asked for only now: what is above does not move)
    final pop = Pose.at(
      face.part(.35, .65),
      [const Pose(s: 0).boosted(), const Pose(s: 1.3).boosted(), Pose.rest],
      const [0, .65, 1],
    );
    // the drops run down as the cell fills
    for (final (x, long, fat) in _drips(face)) {
      final run = face.after >= 1
          ? 1.0
          : Curves.easeIn.transform(face.part(.25, .75));
      final end = 86 + long * run;
      t.line(
        Path()
          ..moveTo(x, 84)
          ..lineTo(x, end),
        f,
        fat * 1.3,
      );
      final low = 86 + long;
      t.piece(0, 0, Pose(y: long * (run - 1)), () {
        t.circle(x, low * 1.0, fat, f);
        t.circle(x - fat * .35, low - fat * .2, fat * .28, lit(f, .5));
      });
    }
    final light = Offset(_about(r, 1.5), _about(r, 1.5));
    final other = face.pick(2, 3) == 1;
    final lightTo = .75 + r() * .25;
    t.still(
      () => _shine(
        t,
        other ? 'M84 41L71 19Q69 15 63 15' : 'M16 41L29 19Q31 15 37 15',
        6,
        null,
        light,
        lightTo,
      ),
    );
    _seam(t, poly(_hex(37)), const Offset(50, 48), pose: pop);
    if (face.y) {
      final c = mix(f, face.i, .6);
      final x = _about(r, 2), y = _about(r, 2), size = 4 + _about(r, .8);
      final at = other ? 26.0 : 74.0;
      final next = other ? 32.0 : 68.0;
      t.piece(at, 26, pop, () {
        t.circle(at + x, 26 + y, size, c);
        t.circle(next - y, 17 + x * .5, 6.4 - size, c);
      });
    }
    t.still(() {
      // the wax of the cell is not pressed evenly
      _walls(t, r, shade(f, .25), 32);
      _bubbles(t, r);
      _under(
        t,
        other ? 'M73 78H29L18 61' : 'M27 78H71L82 61',
        4,
        drawn: .72 + r() * .28,
      );
    });
  }

  /// One to four bubbles held in the honey, clear of the letter.
  static void _bubbles(TileCanvas t, double Function() r) {
    final f = t.face;
    final n = 1 + (r() * 4).floor();
    // the lower flanks and the upper right, where nothing else is
    var at = (r() * 4).floor();
    for (var k = 0; k < n; k++, at++) {
      final angle = const [-.2, .5, 2.65, 3.45][at % 4] + _about(r, .2);
      final p =
          const Offset(50, 48) + Offset.fromDirection(angle, 27 + _about(r, 2));
      t.line(
        oval(p.dx, p.dy, 1.6 + r() * 2.6),
        lit(f.f, f.x && f.palette.dark ? .12 : .45),
        1.4,
        opacity: f.x ? .5 : .85,
        shine: true,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    _turned(t, _turn(t.face), () {
      _union(
        t,
        (grow, c, raw) => t.fill(_grown(_hex(41), 6 + grow), c, raw: raw),
      );
      _walls(t, r, t.face.ink, 34);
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

  /// The puffs this cloud was wound from: a big one in the middle, to the
  /// left or to the right, or four smaller; x, y, radius.
  static const _winds = <List<(double, double, double)>>[
    [(26, 56, 23), (50, 38, 31), (75, 55, 22)],
    [(30, 45, 29), (59, 42, 25), (77, 60, 19)],
    [(23, 60, 19), (41, 42, 25), (70, 45, 29)],
    [(21, 61, 18), (37, 40, 23), (65, 38, 24), (80, 59, 18)],
  ];

  static List<(double, double, double)> _puffs(
    TileFace f,
    double Function() r,
  ) => [
    for (final (x, y, size) in _winds[f.pick(4)])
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

  /// The ends of the yarn left out on the puffs: curls, a wound ball's swirl
  /// or a loose tail.
  static void _yarn(
    TileCanvas t,
    List<(double, double, double)> puffs,
    Color c,
  ) {
    final way = t.face.pick(4, 1);
    // the outer side of a puff, at [a], [by] in from its edge
    Offset on((double, double, double) p, double a, double by) =>
        Offset(p.$1, p.$2) + Offset.fromDirection(a, p.$3 - by);
    Path arc((double, double, double) p, double from, double to, double by) {
      final a = on(p, from, by), b = on(p, to, by);
      return Path()
        ..moveTo(a.dx, a.dy)
        ..arcToPoint(b, radius: Radius.circular(p.$3 - by));
    }

    final first = puffs.first, last = puffs.last;
    final top = puffs[1];
    switch (way) {
      case 0:
        t.line(arc(first, 3.1, 4.3, 6), c, 1.7);
        t.line(arc(top, 3.9, 5.2, 6), c, 1.7);
      case 1:
        t.line(arc(last, 5.0, 6.2, 6), c, 1.7);
        t.line(arc(last, 5.3, 6.1, 11), c, 1.4);
        t.line(arc(top, 3.9, 4.9, 6), c, 1.7);
      case 2:
        // a curl wound in on itself
        final at = on(top, 4.15, 9);
        final curl = Path()..moveTo(at.dx + 5.5, at.dy);
        for (var k = 1; k <= 22; k++) {
          final a = k * .5, r = 5.5 - k * .22;
          curl.lineTo(at.dx + r * cos(a), at.dy + r * sin(a));
        }
        t.line(curl, c, 1.6);
        t.line(arc(last, 5.4, 6.3, 6), c, 1.7);
      default:
        for (final (p, from, to) in [
          (first, 2.9, 4.4),
          (top, 4.0, 5.3),
          (last, 5.1, 6.4),
        ]) {
          t.line(arc(p, from, to, 5.5), c, 1.6, dash: const [5, 3]);
        }
    }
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
    final puffs = _puffs(face, next);
    final n = puffs.length;
    // wound on from the left, from the right or the big one first
    final winds = face.pick(3, 2);
    for (var i = 0; i < n; i++) {
      final (x, y, r) = puffs[i];
      final pose = Pose.at(
        face.part(
          0,
          .75,
          i: switch (winds) {
            1 => n - 1 - i,
            2 => i == 1 ? 0 : (i == 0 ? 1 : i),
            _ => i,
          },
          n: n,
          step: .36 / n,
        ),
        [
          const Pose(s: .45).boosted(),
          const Pose(s: 1.12).boosted(),
          Pose.rest,
        ],
        const [0, .65, 1],
      );
      t.piece(x, y, pose, () => t.circle(x, y, r, f));
    }
    t.still(() {
      t.rect(4, 50, 92, 39, 19.5, f);
      final c = mix(f, face.i, .6);
      if (face.g) {
        final way = face.pick(3, 3);
        final line = svg('M17 81H32M68 81H83');
        final sewn = switch (way) {
          1 => _crosses(line, _own(face, 1), every: 7.5),
          2 => _stitches(
            svg('M13 77q5 7 11 3t11 2M65 82q5-6 11-2t11-3'),
            _own(face, 1),
            off: 4,
          ),
          _ => _stitches(line, _own(face, 1), off: 5),
        };
        t.line(sewn, c, way == 1 ? 1.8 : 2.6);
      }
      if (face.y) t.circle(face.pick(2, 4) == 0 ? 78 : 22, 58, 3.5, c);
      _yarn(t, puffs, _detail(face));
      t.line(_fuzz(next), _detail(face), 1.8);
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final next = _own(t.face);
    final puffs = _puffs(t.face, next);
    _union(t, (grow, c, raw) {
      for (final (x, y, r) in puffs) {
        t.circle(x, y, r + grow, c, raw: raw);
      }
      final w = 92 + 2 * grow, h = 39 + 2 * grow;
      t.rect(4 - grow, 50 - grow, w, h, 19.5 + grow, c, raw: raw);
    });
    t.line(_stitches(svg('M23 82H77'), next, off: 5), t.face.ink, 2);
    _yarn(t, puffs, t.face.ink);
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

  static (double, double, double) _make(double Function() r) =>
      (_about(r, 11), _about(r, 3.5), _about(r, 3.5));

  /// The drop, its tip drawn over to one side and its belly fuller or
  /// flatter.
  static Path _shape((double, double, double) m) {
    final (tip, left, right) = m;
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

  /// One to three beads of water caught on the drop, clear of the letter.
  static void _beads(TileCanvas t, double Function() r, Color c) {
    final n = 1 + (r() * 3).floor();
    var at = (r() * 4).floor();
    for (var k = 0; k < n; k++, at++) {
      final (x, y) = const [
        (80.0, 60.0),
        (21.0, 70.0),
        (50.0, 16.0),
        (76.0, 74.0),
      ][at % 4];
      t.line(
        oval(x + _about(r, 2.5), y + _about(r, 3), 1.4 + r() * 2.4),
        c,
        1.6 + r(),
        shine: true,
      );
    }
  }

  /// Where the drop that broke from this one lies, if one did: x, y, radius.
  static (double, double, double)? _spray(TileFace f) => switch (f.pick(4, 1)) {
    1 => (91, 87, 5),
    2 => (9, 86, 4),
    3 => (86, 17, 3.6),
    _ => null,
  };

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
    final made = _make(r);
    final (tip, _, _) = made;
    final shape = _shape(made);
    final high = Offset(_about(r, 2), _about(r, 2.5));
    final low = Offset(_about(r, 2.5), _about(r, 1));
    final long = .7 + r() * .3, short = .6 + r() * .4;
    // the light falls from one side or the other
    final other = face.pick(2, 2) == 1;
    _plump(t, (c) => t.fill(shape, c));
    _shine(
      t,
      other ? 'M82 56Q82 45 72 33' : 'M18 56Q18 45 28 33',
      6,
      null,
      high,
      long,
    );
    final top = 50 + tip * .5;
    _seam(
      t,
      svg(
        'M$top 11C${58 + tip * .4} 18 83 39 83 58C83 76 68 84 50 84'
        'C32 84 17 76 17 58C17 39 ${42 + tip * .4} 18 $top 11Z',
      ),
      const Offset(50, 47.5),
    );
    if (face.y) {
      t.circle(
        (other ? 38.0 : 62.0) + low.dx,
        23 + low.dx,
        3.6,
        away(face.f, face.i, .55),
      );
    }
    _gleam(
      t,
      other ? 'M64 87Q42 91 24 80' : 'M36 87Q58 91 76 80',
      3.5,
      .7,
      drawn: short,
    );
    // the window seen in the water: a bar, a bar and a dot, or none
    final window = face.pick(3, 3);
    if (window > 0) {
      final x = other ? 30.0 : 70.0;
      final glint = lit(face.f, face.x && face.palette.dark ? .12 : .6);
      t.rect(x - 2, 27, 4, 9, 2, glint.withValues(alpha: face.x ? .5 : .85));
      if (window == 2) {
        t.circle(x, 41, 2, glint, opacity: face.x ? .5 : .85);
      }
    }
    _beads(
      t,
      r,
      lit(
        face.f,
        face.x && face.palette.dark ? .12 : .6,
      ).withValues(alpha: face.x ? .5 : .85),
    );
    final spray = _spray(face);
    if (spray != null) {
      // thrown off as it lands
      final (x, y, size) = spray;
      final pose = face.after >= 1
          ? Pose.rest
          : Pose.at(face.part(.45, .55), [
              Pose(x: (50 - x) * .5, y: (55 - y) * .5, s: .3, o: 0),
              Pose.rest,
            ]);
      t.piece(x, y, pose, () {
        t.circle(x, y, size, face.f);
        t.circle(
          x - size * .3,
          y - size * .3,
          size * .3,
          lit(face.f, .55),
          opacity: face.x ? .5 : .9,
        );
      });
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    final r = _own(t.face);
    final made = _make(r);
    final other = t.face.pick(2, 2) == 1;
    t.sheet(_shape(made));
    final water = lit(p.blank, p.dark ? .16 : .85);
    t.line(
      svg(other ? 'M82 56Q82 45 72 33' : 'M18 56Q18 45 28 33')
          .shift(Offset(_about(r, 2), _about(r, 2.5))),
      water,
      4.5,
      shine: true,
      drawn: .7 + r() * .3,
    );
    t.line(
      svg(other ? 'M64 86Q42 90 24 79' : 'M36 86Q58 90 76 79'),
      t.face.ink,
      2,
      drawn: .6 + r() * .4,
    );
    _beads(t, r, t.face.ink);
    final spray = _spray(t.face);
    if (spray != null) {
      final (x, y, size) = spray;
      t.ring(x, y, size - .6, t.face.ink, 1.4);
    }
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
    for (var k = 0; k < 5; k++) _about(r, 3.2),
  ];

  /// [_star] with each tip of its own length, the waist [r2] deep.
  static List<Offset> _points(double r1, double r2, List<double> arms) => [
    for (final (k, p) in _star(r1, r2).indexed)
      k.isOdd
          ? p
          : p + Offset.fromDirection(-pi / 2 + k * pi / 5, arms[k ~/ 2]),
  ];

  /// Slimmer or fatter.
  static double _waist(TileFace f) => const [30.0, 27.0, 33.0][f.pick(3, 4)];

  static double _turn(TileFace f) => _about(_own(f, 3), 14);

  /// The point [far] out along arm [k].
  static Offset _along(int k, double far) =>
      const Offset(50, 52) +
      Offset.fromDirection(-pi / 2 + k * 2 * pi / 5, far);

  /// A spark at ([x], [y]), [size] long: of four points, of six, a burst of
  /// strokes, a cluster of dots or a ring.
  static void _spark(
    TileCanvas t,
    int way,
    double x,
    double y,
    double size,
    Color c,
  ) {
    switch (way) {
      case 1:
        final a = ngon(x, y, size, 12, -pi / 2);
        final b = ngon(x, y, size * .26, 12, -pi / 2);
        t.fill(poly([for (var k = 0; k < 12; k++) k.isEven ? a[k] : b[k]]), c);
      case 2:
        for (var k = 0; k < 4; k++) {
          final d = Offset.fromDirection(k * pi / 2 + pi / 4);
          final a = Offset(x, y) + d * (size * .35);
          final b = Offset(x, y) + d * size;
          t.line(
            Path()
              ..moveTo(a.dx, a.dy)
              ..lineTo(b.dx, b.dy),
            c,
            size * .24,
          );
        }
        t.circle(x, y, size * .2, c);
      case 3:
        t.circle(x, y, size * .42, c);
        t.circle(x + size * .7, y - size * .45, size * .2, c);
        t.circle(x - size * .35, y + size * .7, size * .16, c);
      case 4:
        t.ring(x, y, size * .62, c, size * .2);
        t.circle(x, y, size * .18, c);
      default:
        final s = size, q = size * .28;
        t.fill(
          poly([
            Offset(x, y - s),
            Offset(x + q, y - q),
            Offset(x + s, y),
            Offset(x + q, y + q),
            Offset(x, y + s),
            Offset(x - q, y + q),
            Offset(x - s, y),
            Offset(x - q, y - q),
          ]),
          c,
        );
    }
  }

  @override
  void paint(TileCanvas t) {
    _turned(t, _turn(t.face), () => _sewn(t), 52);
    _land(t);
  }

  void _sewn(TileCanvas t) {
    final face = t.face, f = face.f;
    final r = _own(face);
    final arms = _arms(r);
    final waist = _waist(face);
    final high = Offset(_about(r, 1), _about(r, 1));
    final low = Offset(_about(r, 1.2), _about(r, 1.2));
    final shape = _grown(_points(45, waist, arms), 6.5);
    _plump(t, (c) => t.fill(shape, c));
    final other = face.pick(2, 5) == 1;
    _shine(
      t,
      other ? 'M73 43Q66 41 63 34' : 'M27 43Q34 41 37 34',
      5,
      null,
      high,
      .75 + r() * .25,
    );
    _seam(t, poly(_points(43, waist - .5, arms)), const Offset(50, 48));
    if (face.y) {
      t.circle(50 + low.dx, 17 - arms[0] + low.dy, 3.6, mix(f, face.i, .6));
    }
    _gleam(
      t,
      other ? 'M12 43L25 53' : 'M88 43L75 53',
      3.5,
      .75,
      by: low,
      drawn: .7 + r() * .3,
    );
    _quilting(t, shade(f, .28), r, 30, 43);
    if (!face.x) {
      // where it catches the light and keeps it: one or two arms
      final at = 1 + face.pick(4, 6);
      final kind = face.pick(3, 7);
      final c = lit(f, .62);
      final p = _along(at, 36 + arms[at] * .5 + _about(r, 2));
      _spark(t, kind, p.dx, p.dy, 7 + _about(r, 1.2), c);
      if (face.pick(2, 8) == 1) {
        final q = _along(1 + (at + 1) % 4, 30 + _about(r, 2));
        _spark(t, 3, q.dx, q.dy, 4.6, c);
      }
    }
  }

  /// Down the arms: seams, a button at each, or dashed quilting.
  void _quilting(
    TileCanvas t,
    Color c,
    double Function() r,
    double from,
    double to,
  ) {
    switch (t.face.pick(4, 9)) {
      case 1:
        for (var k = 0; k < 5; k++) {
          final p = _along(k, to - 6 + _about(r, 1.5));
          t.ring(p.dx, p.dy, 2.6, c, 1.5);
        }
      case 2:
        for (var k = 0; k < 5; k++) {
          final a = _along(k, from - 2), b = _along(k, to + _about(r, 1.5));
          t.line(
            Path()
              ..moveTo(a.dx, a.dy)
              ..lineTo(b.dx, b.dy),
            c,
            1.8,
            dash: const [3.5, 2.5],
          );
        }
      case 3:
        // creased from waist to waist
        for (var k = 0; k < 5; k++) {
          final a =
              const Offset(50, 52) +
              Offset.fromDirection(-pi / 2 + (k * 2 + 1) * pi / 5, 33);
          final d = a - const Offset(50, 52);
          final b = const Offset(50, 52) + d * (.76 + _about(r, .03));
          t.line(
            Path()
              ..moveTo(a.dx, a.dy)
              ..lineTo(b.dx, b.dy),
            c,
            2,
          );
        }
      default:
        _rays(t, 52, 5, from, to, c, r);
    }
  }

  /// The sparks while it lands, only one by hand: each tile's its own shape,
  /// in its own places and order.
  void _land(TileCanvas t) {
    final face = t.face;
    if (face.after >= 1) return;
    final kind = face.pick(5, 10);
    final sparks = const [
      [(10.0, 16.0), (90.0, 20.0), (86.0, 86.0)],
      [(88.0, 12.0), (8.0, 48.0), (20.0, 90.0)],
      [(12.0, 80.0), (50.0, 4.0), (94.0, 62.0)],
      [(14.0, 22.0), (92.0, 46.0), (60.0, 94.0)],
    ][face.pick(4, 12)];
    for (var j = 0; j < (face.quick ? 1 : sparks.length); j++) {
      final (x, y) = sparks[j];
      final pose = Pose.at(face.part(.2 + j * .1, .6), const [
        Pose(s: 0),
        Pose(s: 1.2, r: 45),
        Pose(s: 0, r: 90),
      ]);
      t.piece(
        x,
        y,
        pose,
        () => _spark(t, kind, x, y, j == 0 ? 10 : 8, face.palette.pk),
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = _own(t.face);
    final arms = _arms(r);
    final waist = _waist(t.face);
    _turned(t, _turn(t.face), () {
      _union(
        t,
        (grow, c, raw) =>
            t.fill(_grown(_points(45, waist, arms), 6.5 + grow), c, raw: raw),
      );
      _quilting(t, t.face.ink, r, 34, 45);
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
