/// The styles 20-28 of the approved mockup: mosaic and the plump shapes. A
/// style not in this list shows as plain; see style.dart.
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

/// What catches the light on a glazed face.
void _gleam(TileCanvas t, String d, double w, double o) {
  final f = t.face;
  t.line(
    svg(d),
    lit(f.f, f.x && f.palette.dark ? .12 : .6),
    w,
    opacity: f.x ? o * .55 : o,
    shine: true,
  );
}

/// A shaded lower edge.
void _under(TileCanvas t, String d, double w) =>
    t.line(svg(d), shade(t.face.f, .3), w, opacity: .55);

/// The plump shapes' highlight; [o] replaces its own opacity.
void _shine(TileCanvas t, String d, [double w = 6, double? o]) {
  final f = t.face;
  t.line(
    svg(d),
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
  void stitch() => t.line(path, mix(f.f, f.i, .6), 2.4, dash: const [4, 5.5]);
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
  double rot = -pi / 2,
]) {
  final m = Offset(50, y);
  for (final p in ngon(0, 0, 1, n, rot)) {
    final a = m + p * from, b = m + p * to;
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
    final r = rnd(91 + (face.g ? 103 : (face.y ? 121 : 120)));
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
      for (final (x, y) in const [
        (5, 8),
        (45, 5),
        (85, 26),
        (5, 66),
        (65, 86),
      ]) {
        _gleam(t, 'M$x ${y + 7}V${y}H${x + 7}', 2.4, 1);
      }
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final r = rnd(91 + 101);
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

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    _plump(t, (c) => t.circle(50, 48, 46, c));
    _shine(t, 'M16 36A36 36 0 0 1 36 15');
    _seam(t, svg('M50 10.5a37.5 37.5 0 1 1-.1 0z'), const Offset(50, 48));
    if (face.y) {
      final c = mix(f, face.i, .6);
      t.circle(43, 14, 3.2, c);
      t.circle(57, 14, 3.2, c);
    }
    t.line(
      svg('M37 12q-5-2-9 1M63 12q5-2 9 1M43 18q-3 4-8 5M57 18q3 4 8 5'),
      shade(f, .3),
      1.6,
      opacity: .8,
    );
    _under(t, 'M22 77Q50 97 78 77', 3);
  }

  @override
  void paintBlank(TileCanvas t) {
    final face = t.face;
    _union(t, (grow, c, raw) => t.circle(50, 50, 47 + grow, c, raw: raw));
    t.line(oval(50, 50, 39), face.ink, 1.6, dash: const [4, 5]);
    t.circle(43, 15, 2.8, face.ink);
    t.circle(57, 15, 2.8, face.ink);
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

  static const _shape =
      'M22 4Q50 9 78 4Q97 1 96 20Q91 48 96 74Q99 95 78 92Q50 87 22 92'
      'Q1 95 4 74Q9 48 4 20Q3 1 22 4Z';
  static const _inner =
      'M24 13Q50 17 76 13Q87 12 87 23Q83 48 87 72Q88 84 76 83Q50 79 24 83'
      'Q12 84 13 72Q17 48 13 23Q13 12 24 13Z';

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
    _plump(t, (c) => t.fill(svg(_shape), c), matte: true);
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
    t.line(
      svg('M6 8l8 6M9 6l4 9M94 8l-8 6M91 6l-4 9M6 89l8-6M94 89l-8-6'),
      shade(f, .3),
      1.5,
    );
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(svg(_shape));
    t.line(svg(_inner), t.face.ink, 1.6, dash: const [4, 5]);
    t.line(svg('M6 8l7 6M94 8l-7 6M6 89l7-6M94 89l-7-6'), t.face.ink, 1.6);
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
    _plump(t, (c) => t.fill(svg(_shape), c));
    _shine(t, 'M13 30Q13 15 28 13');
    _seam(t, svg(_inner), const Offset(50, 47.5));
    if (face.y) t.circle(77, 20, 4, mix(face.f, face.i, .6));
    _gleam(t, 'M85 56Q78 69 63 80', 3.5, .65);
    if (!face.g) t.line(svg(_inner), _detail(face), 1.6, opacity: .7);
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(svg(_shape));
    t.line(svg(_inner), t.face.ink, 1.8, dash: const [4, 5]);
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

  static List<Offset> get _petals => ngon(50, 48, 29, 6, -pi / 2);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    // the petals open one after another, those of the lip first
    var i = 0;
    _plump(t, (c) {
      for (final p in _petals) {
        final pose = Pose.at(
          face.part(0, .85, i: i++, n: 12, step: .03),
          [
            const Pose(r: -35, s: .55).boosted(),
            const Pose(r: 5, s: 1.1).boosted(),
            Pose.rest,
          ],
          const [0, .7, 1],
        );
        t.piece(50, 48, pose, () => t.circle(p.dx, p.dy, 19, c));
      }
      t.circle(50, 48, 32, c);
    });
    final late_ = face.part(.5, .5);
    final glow = late_ >= 1
        ? null
        : Pose.at(late_, const [Pose(o: 0), Pose(o: .9)]).o;
    _shine(t, 'M41 16Q45 8 53 8', 4.5, glow);
    _shine(t, 'M12 32Q13 24 20 22', 4.5, glow);
    if (!face.x) {
      t.piece(
        50,
        48,
        Pose.at(late_, const [Pose(o: 0), Pose.rest]),
        () => t.line(
          oval(50, 48, face.marked ? 38 : 33),
          mix(f, face.i, face.g ? .6 : .4),
          2.4,
          dash: face.g ? const [4, 5.5] : null,
        ),
      );
    }
    _rays(t, 48, 6, 37, 45, shade(f, .28));
  }

  @override
  void paintBlank(TileCanvas t) {
    _union(t, (grow, c, raw) {
      for (final p in _petals) {
        t.circle(p.dx, p.dy, 19 + grow, c, raw: raw);
      }
      t.circle(50, 48, 32 + grow, c, raw: raw);
    });
    t.line(oval(50, 48, 33), t.face.ink, 1.8, dash: const [4, 5]);
    _rays(t, 48, 6, 37, 45, t.face.ink);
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
    final face = t.face, f = face.f;
    final pop = Pose.at(
      face.part(.35, .65),
      [const Pose(s: 0).boosted(), const Pose(s: 1.3).boosted(), Pose.rest],
      const [0, .65, 1],
    );
    final shape = _grown(_hex(41), 6);
    _plump(t, (c) => t.fill(shape, c));
    _shine(t, 'M16 41L29 19Q31 15 37 15');
    _seam(t, poly(_hex(37)), const Offset(50, 48), pose: pop);
    if (face.y) {
      final c = mix(f, face.i, .6);
      t.piece(74, 26, pop, () {
        t.circle(74, 26, 4, c);
        t.circle(68, 17, 2.4, c);
      });
    }
    t.line(poly(_hex(32)), shade(f, .25), 1.6, opacity: .7);
    _under(t, 'M27 78H71L82 61', 4);
  }

  @override
  void paintBlank(TileCanvas t) {
    _union(
      t,
      (grow, c, raw) => t.fill(_grown(_hex(41), 6 + grow), c, raw: raw),
    );
    t.line(poly(_hex(34)), t.face.ink, 1.8);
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

  static const _puffs = <(double, double, double)>[
    (26, 56, 23), (50, 38, 31), (75, 55, 22), //
  ];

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
    for (var i = 0; i < _puffs.length; i++) {
      final (x, y, r) = _puffs[i];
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
      t.line(svg('M22 81H32M68 81H78'), c, 2.6, dash: const [4, 5]);
    }
    if (face.y) t.circle(78, 54, 3.5, c);
    t.line(
      svg(
        'M13 84l2-5M23 87v-5M33 87v-5M43 87v-5M57 87v-5M67 87v-5M77 87v-5'
        'M87 84l-2-5M7 74l5-2M93 74l-5-2',
      ),
      _detail(face),
      1.8,
    );
  }

  @override
  void paintBlank(TileCanvas t) {
    _union(t, (grow, c, raw) {
      for (final (x, y, r) in _puffs) {
        t.circle(x, y, r + grow, c, raw: raw);
      }
      final w = 92 + 2 * grow, h = 39 + 2 * grow;
      t.rect(4 - grow, 50 - grow, w, h, 19.5 + grow, c, raw: raw);
    });
    t.line(svg('M23 82H77'), t.face.ink, 2, dash: const [4, 5]);
    t.line(svg('M14 56Q14 43 25 40M33 30Q39 14 56 15'), t.face.ink, 1.6);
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

  static const _shape =
      'M50 2C58 2 60 8 66 14C80 27 92 42 92 58C92 82 74 93 50 93'
      'C26 93 8 82 8 58C8 42 20 27 34 14C40 8 42 2 50 2Z';

  @override
  int get number => 27;
  @override
  String? get material => 'glass';

  @override
  TileLetter letter(TileFace f) => const TileLetter(y: 52, size: 44, markY: 76);

  @override
  void paint(TileCanvas t) {
    final face = t.face;
    _plump(t, (c) => t.fill(svg(_shape), c));
    _shine(t, 'M18 56Q18 45 28 33');
    _seam(
      t,
      svg(
        'M50 11C58 18 83 39 83 58C83 76 68 84 50 84C32 84 17 76 17 58'
        'C17 39 42 18 50 11Z',
      ),
      const Offset(50, 47.5),
    );
    if (face.y) t.circle(62, 23, 3.6, away(face.f, face.i, .55));
    _gleam(t, 'M36 87Q58 91 76 80', 3.5, .7);
  }

  @override
  void paintBlank(TileCanvas t) {
    final p = t.face.palette;
    t.sheet(svg(_shape));
    t.line(
      svg('M18 56Q18 45 28 33'),
      lit(p.blank, p.dark ? .16 : .85),
      4.5,
      shine: true,
    );
    t.line(svg('M36 86Q58 90 76 79'), t.face.ink, 2);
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

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final shape = _grown(_star(45, 30), 6.5);
    _plump(t, (c) => t.fill(shape, c));
    _shine(t, 'M27 43Q34 41 37 34', 5);
    _seam(t, poly(_star(43, 29.5)), const Offset(50, 48));
    if (face.y) t.circle(50, 17, 3.6, mix(f, face.i, .6));
    _gleam(t, 'M88 43L75 53', 3.5, .75);
    _rays(t, 52, 5, 30, 43, shade(f, .28));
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
    _union(
      t,
      (grow, c, raw) => t.fill(_grown(_star(45, 30), 6.5 + grow), c, raw: raw),
    );
    _rays(t, 52, 5, 34, 45, t.face.ink);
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
