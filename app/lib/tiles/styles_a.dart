/// The styles 01-10 of the approved mockup: bandhani, kantha stitch,
/// athangudi, kolam, shisha, jali screen, block print, riso halftone, wax seal
/// and cut gems. Paths and numbers are the mockup's, in its 100 unit box.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../tonal.dart' show tileLight;
import 'style.dart';

const stylesA = <TileStyle>[
  _Bandhani(),
  _Kantha(),
  _Athangudi(),
  _Kolam(),
  _Shisha(),
  _Jali(),
  _BlockPrint(),
  _Riso(),
  _WaxSeal(),
  _CutGems(),
];

/// The four corners with the directions that point into the tile.
const _corners = [
  (0.0, 0.0, 1.0, 1.0),
  (100.0, 0.0, -1.0, 1.0),
  (100.0, 100.0, -1.0, -1.0),
  (0.0, 100.0, 1.0, -1.0),
];

/// The corners [m] in from the edges, with their inward directions.
List<(double, double, double, double)> _inset(double m) => [
  for (final (x, y, a, b) in _corners) (x + a * m, y + b * m, a, b),
];

/// One element of a face: [at] (its own centre) set when it is a piece that
/// moves in the gesture, [clip] staying put round it.
typedef _Op = ({Offset? at, Path? clip, VoidCallback draw});

/// The elements of a face in drawing order, so that the moving ones can be
/// numbered and counted before any is drawn.
class _Ops {
  final _list = <_Op>[];

  void piece(double x, double y, VoidCallback draw, {Path? clip}) =>
      _list.add((at: Offset(x, y), clip: clip, draw: draw));

  void still(VoidCallback draw) =>
      _list.add((at: null, clip: null, draw: draw));

  /// Draws all, piece i of n posed by [pose].
  void paint(TileCanvas t, Pose Function(int i, int n) pose) {
    final n = _list.where((o) => o.at != null).length;
    var i = 0;
    for (final op in _list) {
      final at = op.at;
      if (at == null) {
        op.draw();
        continue;
      }
      final p = t.face.after >= 1 ? Pose.rest : pose(i, n);
      i++;
      final clip = op.clip;
      clip == null
          ? t.piece(at.dx, at.dy, p, op.draw)
          : t.clip(clip, () => t.piece(at.dx, at.dy, p, op.draw));
    }
  }
}

/// The mockup's `run`: piece [i] of [n] going through [frames].
Pose _run(
  TileFace f,
  List<Pose> frames,
  double at,
  double d, {
  int i = 0,
  int n = 1,
  double step = 0,
  List<double>? offsets,
  Curve curve = Curves.easeOut,
}) => f.after >= 1
    ? Pose.rest
    : Pose.at(
        f.part(at, d, i: i, n: n, step: step),
        [for (final p in frames) p.boosted()],
        offsets,
        curve,
      );

const _pop = [Pose(s: 0), Pose(s: 1.3), Pose(s: 1)];
const _popAt = [0.0, .65, 1.0];
const _appear = [Pose(o: 0), Pose.rest];

/// The mockup's WHOLE: the whole tile through [a] and [b].
TileGesture _whole(double t, Pose a, Pose b) => TileGesture.body(
  t,
  [Pose.rest, a, b, Pose.rest],
  offsets: const [0, .33, .67, 1],
  curve: Curves.easeInOut,
  boost: 1,
);

/// The detail colour of a coloured face.
Color _c(TileFace f) => f.x ? mix(f.f, f.palette.faint, .7) : mix(f.f, f.i, .6);

/// This tile's own small numbers, each -1 to 1, in the order asked: the same
/// every time it is painted. Ask for them outside a piece's closure, which is
/// not run while the piece is unseen.
double Function() _own(TileFace f, [int salt = 0]) {
  final r = rnd((f.seed + 1 + salt * 7717) * 2654435761 % 2147483647);
  r();
  r();
  return () => r() * 2 - 1;
}

/// A point moved by up to [by] each way.
Offset _nudge(double Function() v, double x, double y, double by) =>
    Offset(x + v() * by, y + v() * by);

/// The light a glazed surface catches.
void _gleam(
  TileCanvas t,
  String d, [
  double w = 4.5,
  double o = .85,
  Offset by = Offset.zero,
]) {
  final f = t.face;
  t.line(
    svg(d).shift(by),
    lit(f.f, f.x && f.palette.dark ? .12 : .6),
    w,
    opacity: f.x ? o * .55 : o,
    shine: true,
  );
}

/// The shaded lower edge.
void _under(TileCanvas t, String d, [double w = 4]) =>
    t.line(svg(d), shade(t.face.f, .3), w, opacity: .55);

/// Construction on an unassigned face.
void _thread(TileCanvas t, String d, [double w = 2.2, List<double>? dash]) =>
    t.line(svg(d), t.face.ink, w, dash: dash);

void _sheen(
  TileCanvas t,
  String d, [
  double w = 3.5,
  Offset by = Offset.zero,
]) => t.line(
  svg(d).shift(by),
  lit(t.face.palette.blank, t.face.palette.dark ? .16 : .85),
  w,
  shine: true,
);

/// An unassigned square card, [m] in from the edge.
void _card(TileCanvas t, double m, double r) =>
    t.sheet(rrect(m, m, 100 - 2 * m, 100 - 2 * m, r));

class _Bandhani extends TileStyle {
  const _Bandhani();
  @override
  int get number => 1;
  @override
  String? get material => 'cotton';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter()
      : TileLetter(markY: f.marked && f.g ? 77 : (f.y ? 76 : 82));

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(s: .8), const Pose(s: 1.13));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final d = face.x
        ? mix(f, face.palette.faint, .7)
        : away(f, face.i, face.g ? .7 : .65);
    final ops = _Ops();
    ops.still(() => t.rect(0, 0, 100, 100, 8, f));
    final v = _own(face);
    void tie(double x, double y, [double r = 4.2]) {
      final at = _nudge(v, x, y, 1.3);
      final size = r * (1 + v() * .16);
      final eye = _nudge(v, at.dx, at.dy, size * .24);
      ops.piece(at.dx, at.dy, () {
        t.circle(at.dx, at.dy, size, d);
        t.circle(eye.dx, eye.dy, size * .42, f);
      });
    }

    if (face.g) {
      for (var i = 0; i < 8; i++) {
        final k = i / 8;
        tie(50 + 42 * k, 8 + 42 * k);
        tie(92 - 42 * k, 50 + 42 * k);
        tie(50 - 42 * k, 92 - 42 * k);
        tie(8 + 42 * k, 50 - 42 * k);
      }
      for (final (x, y, _, _) in _inset(11)) {
        tie(x, y, 7);
      }
    }
    if (face.y) {
      for (final p in ngon(50, 50, 41, 18)) {
        tie(p.dx, p.dy);
      }
    }
    if (face.x) {
      for (final (x, y, _, _) in _inset(12)) {
        tie(x, y);
      }
    }
    ops.paint(
      t,
      (i, n) =>
          _run(face, _pop, 0, .75, i: i, n: n, step: .02, offsets: _popAt),
    );
    for (final (x, y, a, b) in _corners) {
      // each fold of cloth creased its own way
      final j = v() * 2.5, k = v() * 2.5;
      t.line(
        Path()
          ..moveTo(x + a * (19 + j), y + b * 3)
          ..relativeQuadraticBezierTo(a * -2, b * 7, a * (-7 - j), b * (9 + k))
          ..moveTo(x + a * 3, y + b * (19 + k))
          ..relativeQuadraticBezierTo(a * 7, b * -2, a * (9 + j), b * (-7 - k)),
        _c(face),
        1.6,
        opacity: .7,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final ink = t.face.ink;
    _card(t, 1, 9);
    final v = _own(t.face);
    for (final (cx, cy, a, b) in _inset(13)) {
      final Offset(dx: x, dy: y) = _nudge(v, cx, cy, 1.2);
      t.ring(x, y, 3.6 + v() * .4, ink, 1.8);
      t.circle(x + v() * .7, y + v() * .7, 1.1, ink);
      _thread(
        t,
        'M${x + a * 8} ${y - b * 5}q${a * -2} ${b * 3} ${a * -4} ${b * 3}'
        'M${x - a * 5} ${y + b * 8}q${a * 3} ${b * -2} ${a * 3} ${b * -4}',
        1.4,
      );
    }
  }
}

class _Kantha extends TileStyle {
  const _Kantha();
  @override
  int get number => 2;
  @override
  String? get material => 'cotton';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 46)
      : TileLetter(size: 46, markY: f.y ? 79 : 74);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(skewX: -15), const Pose(skewX: 9));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final c = face.x ? mix(f, face.palette.faint, .75) : mix(f, face.i, .72);
    final ops = _Ops();
    ops.still(() {
      t.rect(0, 0, 100, 100, 20, f);
      t.line(rrect(3.5, 3.5, 93, 93, 17), away(f, face.i, .3), 3, opacity: .8);
    });
    final v = _own(face);
    void st(double x1, double y1, double x2, double y2) {
      // where the needle went in and came out
      final a = _nudge(v, x1, y1, 1.1), b = _nudge(v, x2, y2, 1.1);
      ops.piece(
        (a.dx + b.dx) / 2,
        (a.dy + b.dy) / 2,
        () => t.line(_segment(a, b), c, 3.4),
      );
    }

    // a running stitch round a square of inset m
    void run(double m, int n) {
      final a = m + 9, u = (100 - m - 9 - a) / n;
      for (var j = 0; j < n; j++) {
        st(a + u * j + 1.5, m, a + u * (j + 1) - 1.5, m);
      }
      for (var j = 0; j < n; j++) {
        st(100 - m, a + u * j + 1.5, 100 - m, a + u * (j + 1) - 1.5);
      }
      for (var j = n - 1; j >= 0; j--) {
        st(a + u * (j + 1) - 1.5, 100 - m, a + u * j + 1.5, 100 - m);
      }
      for (var j = n - 1; j >= 0; j--) {
        st(m, a + u * (j + 1) - 1.5, m, a + u * j + 1.5);
      }
    }

    void cross(double x, double y, double r) {
      st(x - r, y - r, x + r, y + r);
      st(x + r, y - r, x - r, y + r);
    }

    if (face.g) {
      run(10, 6);
      run(18, 5);
      for (final (x, y, _, _) in _inset(12)) {
        cross(x, y, 3.6);
      }
    }
    if (face.y) {
      run(10, 6);
      cross(50, 19, 4);
      cross(81, 50, 4);
      cross(19, 50, 4);
      for (final (x, y, _, _) in _inset(20)) {
        final at = _nudge(v, x, y, 1.2);
        final r = 2.6 + v() * .4;
        ops.piece(at.dx, at.dy, () => t.circle(at.dx, at.dy, r, c));
      }
    }
    if (face.x) run(11, 4);
    ops.paint(
      t,
      (i, n) => _run(
        face,
        const [Pose(s: 1.8, o: 0), Pose.rest],
        0,
        .3,
        i: i,
        n: n,
        step: .03,
      ),
    );
    // the loose threads of the hem, somewhere else on every patch
    final tails = Path();
    for (final (x, y, across, bend) in const [
      (14.0, 1.5, true, 2.0),
      (40.0, 1.5, true, 2.0),
      (70.0, 98.5, true, -2.0),
      (1.5, 30.0, false, 2.0),
      (98.5, 62.0, false, -2.0),
    ]) {
      final at = v() * 8, len = 8 + v() * 2;
      across
          ? (tails
              ..moveTo(x + at, y)
              ..relativeQuadraticBezierTo(len / 2, bend, len, 0))
          : (tails
              ..moveTo(x, y + at)
              ..relativeQuadraticBezierTo(bend, len / 2, 0, len));
    }
    t.line(tails, _c(face), 1.8);
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 20);
    final v = _own(t.face);
    final dashes = Path();
    for (final (a, b) in const [(22, 30), (40, 48), (56, 64), (72, 78)]) {
      for (var side = 0; side < 4; side++) {
        final from = a + v() * 1.2, to = b + v() * 1.2;
        final m = 9 + v() * .8, n = 9 + v() * .8;
        final (p, q) = switch (side) {
          0 => (Offset(from, m), Offset(to, n)),
          1 => (Offset(100 - m, from), Offset(100 - n, to)),
          2 => (Offset(100 - from, 100 - m), Offset(100 - to, 100 - n)),
          _ => (Offset(m, 100 - from), Offset(n, 100 - to)),
        };
        dashes.addPath(_segment(p, q), Offset.zero);
      }
    }
    t.line(dashes, t.face.ink, 3);
  }
}

class _Athangudi extends TileStyle {
  const _Athangudi();
  @override
  int get number => 3;
  @override
  String? get material => 'marble';
  @override
  bool get busy => true;

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(r: -16, s: .9), const Pose(r: 7, s: 1.08));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final ops = _Ops();
    final inside = rrect(0, 0, 100, 100, 6);
    ops.still(() => t.fill(inside, f));
    final k = face.marked ? .84 : 1.0;
    final v = _own(face);
    // the stencil never sits quite square in the mould
    final slip = Offset(v() * 1.6, v() * 1.6);
    void quarter((double, double, double, double) c) {
      final (x, y, sx, sy) = c;
      final grow = k * (1 + v() * .08);
      ops.piece(x, y, () {
        t.canvas
          ..save()
          ..translate(x + slip.dx, y + slip.dy)
          ..scale(sx * grow, sy * grow);
        t.fill(svg('M0 0H34A34 34 0 0 1 0 34Z'), away(f, i, .28));
        t.line(svg('M25 0A25 25 0 0 1 0 25'), mix(f, i, .7), 3.5);
        t.fill(svg('M0 0H13A13 13 0 0 1 0 13Z'), away(f, i, .7));
        t.canvas.restore();
      }, clip: inside);
    }

    if (face.g) {
      _corners.forEach(quarter);
      ops.still(() {
        t.fill(
          svg('M50 2l5 8l-5 8l-5-8zM2 50l8-5l8 5l-8 5zM98 50l-8-5l-8 5l8 5z')
              .shift(slip),
          mix(f, i, .7),
        );
        if (!face.marked) {
          t.fill(svg('M50 98l5-8l-5-8l-5 8z').shift(slip), mix(f, i, .7));
        }
      });
    }
    if (face.y) {
      quarter(_corners[0]);
      quarter(_corners[2]);
    }
    if (face.x) {
      ops.piece(
        50,
        50,
        () => t.line(
          rrect(7, 7, 86, 86, 3).shift(slip),
          mix(f, face.palette.faint, .7),
          2.4,
        ),
      );
    }
    // the pits and flecks of the cement, clear of the letter
    ops.still(() {
      final w = _own(face, 1);
      for (var n = 0; n < 9; n++) {
        final a = w() * pi, far = 34 + w() * 8;
        final x = 50 + far * cos(a), y = 50 + far * sin(a);
        final size = 1.1 + w() * .5;
        // none under the colour-blind mark
        if (face.marked && y > 70 && x > 24 && x < 76) continue;
        t.circle(
          x,
          y,
          size,
          n.isOdd ? lit(f, .3) : shade(f, .3),
          opacity: .7,
          raw: true,
        );
      }
    });
    ops.paint(
      t,
      (_, _) => _run(
        face,
        const [Pose(s: .4, r: -60), Pose.rest],
        0,
        1,
        curve: const Cubic(.3, 1.5, .5, 1),
      ),
    );
    t.line(rrect(1.5, 1.5, 97, 97, 5), shade(f, .32), 3);
    _gleam(t, 'M6 40V11Q6 6 11 6H46', 4, .85, Offset(v().abs(), v().abs()));
    _under(t, 'M54 94H89Q94 94 94 89V60');
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 6);
    final v = _own(t.face);
    t.line(rrect(5, 5, 90, 90, 3), t.face.ink, 1.6);
    final arcs = Path();
    for (final (x, y, sx, sy) in _inset(5)) {
      final r = 25 + v() * 2.5;
      arcs
        ..moveTo(x, y + sy * r)
        ..arcToPoint(
          Offset(x + sx * r, y),
          radius: Radius.circular(r),
          clockwise: sx * sy < 0,
        );
    }
    t.line(arcs, t.face.ink, 2.2);
    _sheen(t, 'M8 22V11Q8 8 11 8H24', 3, Offset(v().abs(), v().abs()));
  }
}

class _Kolam extends TileStyle {
  const _Kolam();
  @override
  int get number => 4;
  @override
  String? get material => 'concrete';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 48)
      : TileLetter(size: 48, markY: f.marked ? 86 : 82);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(s: .76), const Pose(s: 1.15));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final c = face.x ? mix(f, face.palette.faint, .9) : mix(f, face.i, .85);
    final ops = _Ops();
    ops.still(() => t.rect(1, 1, 98, 98, 24, f));
    final v = _own(face);
    for (final (x, y) in [
      (50.0, 13.0),
      (87.0, 50.0),
      (50.0, 87.0),
      (13.0, 50.0),
    ]) {
      if (face.marked && y == 87) continue;
      final at = _nudge(v, x, y, 1.5);
      final r = (face.x ? 2.8 : 3.4) * (1 + v() * .18);
      ops.piece(at.dx, at.dy, () => t.circle(at.dx, at.dy, r, c));
    }
    final turns = face.g
        ? (face.marked ? [0, 90, 270] : [0, 90, 180, 270])
        : face.y
        ? (face.marked ? [90, 270] : [0, 180])
        : <int>[];
    // no hand draws the same loop twice
    final loops = [
      for (final turn in turns)
        (Path()
              ..moveTo(36 + v(), 22 + v())
              ..cubicTo(
                34 + v() * 3,
                2 + v() * 2.2,
                66 + v() * 3,
                2 + v() * 2.2,
                64 + v(),
                22 + v(),
              )
              ..cubicTo(
                70 + v(),
                24 + v(),
                76 + v(),
                30 + v(),
                78 + v() * 2.5,
                36 + v() * 2.5,
              ))
            .transform(
              Pose(r: turn + v() * 3).matrix(const Offset(50, 50)).storage,
            ),
    ];
    // the loops are drawn on, one after another
    ops.still(() {
      for (var j = 0; j < turns.length; j++) {
        final p = face.after >= 1
            ? 1.0
            : Curves.easeInOut.transform(
                face.part(0, .9, i: j, n: turns.length, step: .04),
              );
        if (p <= 0) continue;
        t.line(loops[j], c, 3.2, drawn: p);
      }
    });
    ops.paint(t, (_, _) => _run(face, _pop, .4, .6, offsets: _popAt));
    for (final (x, y, a, b) in _inset(9)) {
      final d = _c(face);
      for (final (px, py) in [(x, y), (x + a * 8, y), (x, y + b * 8)]) {
        t.circle(px + v(), py + v(), 1.8 + v() * .35, d);
      }
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 24);
    const dots = [
      (50.0, 13.0), (87.0, 50.0), (50.0, 87.0), (13.0, 50.0), //
      (20.0, 20.0), (80.0, 20.0), (80.0, 80.0), (20.0, 80.0),
    ];
    final v = _own(t.face);
    for (var n = 0; n < dots.length; n++) {
      final at = _nudge(v, dots[n].$1, dots[n].$2, 1.4);
      final r = (n < 4 ? 3.2 : 2.2) * (1 + v() * .18);
      t.circle(at.dx, at.dy, r, t.face.ink);
    }
  }
}

/// A point of an oval of [rx] by [ry], the [j]th of [n].
Offset _onOval(double rx, double ry, num j, int n) =>
    Offset(50 + rx * cos(j * 2 * pi / n), 50 + ry * sin(j * 2 * pi / n));

Path _segment(Offset a, Offset b) => Path()
  ..moveTo(a.dx, a.dy)
  ..lineTo(b.dx, b.dy);

class _Shisha extends TileStyle {
  const _Shisha();
  @override
  int get number => 5;
  @override
  String? get material => 'canvas';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 46)
      : const TileLetter(size: 46, markY: 74);

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final c = face.x ? mix(f, face.palette.faint, .65) : mix(f, face.i, .6);
    t.fill(oval(50, 50, 45, 50), f);
    final v = _own(face);
    if (face.g) {
      final outer = [
        for (var j = 0; j < 30; j++)
          _onOval(43.5 + v() * .9, 48.5 + v() * .9, j + v() * .18, 30),
      ];
      final inner = [
        for (var j = 0; j < 30; j++)
          _onOval(36 + v() * .9, 43 + v() * .9, j + v() * .18, 30),
      ];
      for (var j = 0; j < 30; j++) {
        t.line(
          _segment(outer[j], inner[(j + 1) % 30])
            ..addPath(_segment(outer[j], inner[(j + 29) % 30]), Offset.zero),
          c,
          1.8,
        );
      }
    }
    if (face.y) {
      for (var j = 0; j < 26; j++) {
        final a = j + v() * .16;
        t.line(
          _segment(
            _onOval(43.5 + v() * 1.3, 48.5 + v() * 1.3, a, 26),
            _onOval(36.5 + v(), 43 + v(), a + v() * .2, 26),
          ),
          c,
          3,
        );
      }
    }
    if (face.x) {
      t.line(oval(50, 50, 40, 45.5), c, 2, dash: [4 + v(), 4 + v()]);
    }
    // the mirror in its stitched rim
    final glass = away(f, face.i, .08);
    t.fill(
      oval(50, 50, 34, 41),
      contrast(glass, face.palette.bg) >= 3.05 || face.x ? glass : f,
      mat: 'glass',
    );
    t.line(oval(50, 50, 34, 41), c, 2.6);
    t.line(oval(50, 50, 30.5, 37.5), away(f, face.i, .35), 1.2);
    // each mirror catches the light a little elsewhere
    final shine = Offset(v() * 2.5, v() * 2.5);
    _gleam(t, 'M22 42Q25 22 42 14', 4.5, .85, shine);
    if (!face.marked) _gleam(t, 'M76 63Q72 74 65 79', 3, .85, -shine);
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(oval(50, 50, 45, 50 - t.face.edgeWidth / 2));
    final ticks = Path();
    final v = _own(t.face);
    for (var j = 0; j < 22; j++) {
      final a = j + v() * .16;
      ticks.addPath(
        _segment(
          _onOval(43 + v(), 47 + v(), a, 22),
          _onOval(36 + v(), 42 + v(), a + v() * .16, 22),
        ),
        Offset.zero,
      );
    }
    t.line(ticks, t.face.ink, 1.8);
    t.fill(oval(50, 50, 34, 41), t.face.palette.blank, mat: 'glass');
    t.line(oval(50, 50, 34, 41), t.face.ink, 2.4);
    _sheen(t, 'M22 42Q25 22 42 14', 4, Offset(v() * 2, v() * 2));
  }

  /// A band of light crosses the mirror and leaves the new face behind it.
  @override
  Widget change(TileChange c) {
    final p = const Cubic(.35, 0, .65, 1).transform(c.t.clamp(0.0, 1.0));
    final edge = -8 + 168 * p;
    return SizedBox.square(
      dimension: c.to.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          ClipPath(clipper: _Slant(edge, after: true), child: c.face(c.from)),
          ClipPath(clipper: _Slant(edge, after: false), child: c.face(c.to)),
          Positioned.fill(child: CustomPaint(painter: _Band(-45 + 195 * p))),
        ],
      ),
    );
  }
}

/// One side of the slanted edge at [a] (percent of the tile): [after] is the
/// side the light has not reached.
class _Slant extends CustomClipper<Path> {
  const _Slant(this.a, {required this.after});
  final double a;
  final bool after;

  @override
  Path getClip(Size size) {
    final k = size.width / 100;
    final far = after ? 170.0 : -60.0;
    return poly([
      Offset(far, -10) * k,
      Offset(a + 5, -10) * k,
      Offset(a - 55, 110) * k,
      Offset(far, 110) * k,
    ]);
  }

  @override
  bool shouldReclip(_Slant old) => old.a != a;
}

class _Band extends CustomPainter {
  const _Band(this.x);
  final double x;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100)
      ..clipPath(oval(50, 50, 45, 50))
      ..translate(x, 0)
      ..drawPath(
        svg('M-6 -10H20L-40 110H-66Z'),
        Paint()..color = tileLight.withAlpha(0xBF),
      )
      ..drawPath(
        svg('M27 -10H33L-27 110H-33Z'),
        Paint()..color = tileLight.withAlpha(0x66),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Band old) => old.x != x;
}

class _Jali extends TileStyle {
  const _Jali();
  @override
  int get number => 6;
  @override
  String? get material => 'sandstone';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 44)
      : const TileLetter(size: 44, markY: 72);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(r: 18, s: .86), const Pose(r: -6, s: 1.08));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, hole = face.palette.bg;
    final ops = _Ops();
    ops.still(() => t.rect(0, 0, 100, 100, 8, f));
    final v = _own(face);
    void star(double x, double y, double r) {
      final at = _nudge(v, x, y, 1);
      final size = r * (1 + v() * .07), turn = v() * .14;
      final waist = .6 + v() * .05;
      ops.piece(at.dx, at.dy, () {
        final out = ngon(at.dx, at.dy, size, 16, turn);
        final inn = ngon(at.dx, at.dy, size * waist, 16, turn);
        t.fill(
          poly([for (var n = 0; n < 16; n++) n.isOdd ? inn[n] : out[n]]),
          hole,
        );
      });
    }

    void hex(double x, double y, double r, [int n = 6]) {
      final at = _nudge(v, x, y, .9);
      final size = r * (1 + v() * .1);
      final turn = (n == 6 ? pi / 2 : 0.0) + v() * .13;
      ops.piece(
        at.dx,
        at.dy,
        () => t.fill(poly(ngon(at.dx, at.dy, size, n, turn)), hole),
      );
    }

    if (face.g) {
      for (final (x, y, _, _) in _inset(14)) {
        star(x, y, 11);
      }
      hex(50, 8, 6, 4);
      hex(92, 50, 6, 4);
      hex(8, 50, 6, 4);
      if (!face.marked) hex(50, 92, 6, 4);
    }
    if (face.y) {
      for (final x in [12.0, 31.0, 50.0, 69.0, 88.0]) {
        hex(x, 10, 6.5);
      }
      for (final y in [30.0, 50.0, 70.0]) {
        hex(90, y, 6.5);
        hex(10, y, 6.5);
      }
      for (final x in [12.0, 31.0, 50.0, 69.0, 88.0]) {
        hex(x, 90, 6.5);
      }
    }
    if (face.x) {
      for (final (x, y, _, _) in _inset(14)) {
        final at = _nudge(v, x, y, 1.4);
        final r = 6 + v() * .8;
        ops.piece(
          at.dx,
          at.dy,
          () => t.ring(at.dx, at.dy, r, mix(f, face.palette.faint, .7), 2),
        );
      }
    }
    ops.paint(
      t,
      (i, n) => _run(
        face,
        const [Pose(s: 0, r: -90), Pose.rest],
        0,
        .8,
        i: i,
        n: n,
        step: .02,
      ),
    );
    t.circle(50, 50, 34, f);
    t.ring(50, 50, 34, mix(f, face.i, .3), 2.4);
    t.line(rrect(2, 2, 96, 96, 7), shade(f, .3), 2.6);
    t.line(rrect(4.6, 4.6, 90.8, 90.8, 5), lit(f, .3), 1.2);
    // a nick or two of the chisel in the rim
    for (var n = 0; n < 2; n++) {
      final at = 30 + v() * 14, deep = 3.5 + v();
      final turn = ((v() + 1) * 2).floor() * pi / 2 + n * pi / 2;
      t.fill(
        poly([Offset(at - 3, 0), Offset(at + 3, 0), Offset(at + v(), deep)])
            .transform(
              (Matrix4.identity()
                    ..translateByDouble(50, 50, 0, 1)
                    ..rotateZ(turn)
                    ..translateByDouble(-50, -50, 0, 1))
                  .storage,
            ),
        shade(f, .35),
        raw: true,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 8);
    t.line(rrect(5, 5, 90, 90, 5), t.face.ink, 1.6);
    final v = _own(t.face);
    for (final (x, y, _, _) in _inset(15)) {
      final at = _nudge(v, x, y, 1);
      t.line(
        poly(ngon(at.dx, at.dy, 8 + v() * .7, 6, pi / 2 + v() * .15)),
        t.face.ink,
        1.8,
      );
    }
    t.ring(50, 50, 35, t.face.ink, 2);
  }
}

/// The scalloped edge of a printed block, [m] in, scallops [r] deep.
String _scallop(double m, double r) {
  const n = 7;
  final w = (100 - 2 * m) / n;
  final d = StringBuffer('M$m $m');
  for (final side in [
    'a${w / 2} $r 0 0 1 $w 0',
    'a$r ${w / 2} 0 0 1 0 $w',
    'a${w / 2} $r 0 0 1 ${-w} 0',
    'a$r ${w / 2} 0 0 1 0 ${-w}',
  ]) {
    d.write(side * n);
  }
  d.write('Z');
  return d.toString();
}

class _BlockPrint extends TileStyle {
  const _BlockPrint();
  @override
  int get number => 7;
  @override
  String? get material => 'cotton';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 48)
      : const TileLetter(size: 48, markY: 74);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      // the body moves only once the colour is on (no first frame before)
      t < .35
      ? null
      : TileGesture.body(
          t,
          const [Pose(s: 1.18), Pose(s: .91), Pose(s: 1.03), Pose.rest],
          offsets: const [0, .4, .72, 1],
        );

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final v = _own(face);
    // the block is never set down quite straight
    final shape = svg(_scallop(8, 6))
        .transform(Pose(r: v() * 1.8).matrix(const Offset(50, 50)).storage);
    final off = Offset(3 + v() * 1.3, 3 + v() * 1.3);
    final ops = _Ops();
    // the second colour, printed a little off
    if (!face.x) {
      ops.piece(
        53,
        53,
        () => t.line(shape.shift(off), face.palette.pk, 1.8, opacity: .75),
      );
    }
    ops.still(() => t.fill(shape, f));
    ops.paint(
      t,
      (_, _) => _run(face, const [Pose(x: -4, y: -4, o: 0), Pose.rest], .4, .6),
    );
    if (face.g) {
      t.line(rrect(16, 16, 68, 68, 3), mix(f, i, .6), 2.4);
      for (final (x, y, _, _) in _inset(16)) {
        t.circle(x + v(), y + v(), 5 + v() * .6, mix(f, i, .75));
      }
    }
    if (face.y) {
      // where the ring of dots starts
      t.line(
        oval(
          50,
          50,
          37,
        ).transform(Pose(r: v() * 14).matrix(const Offset(50, 50)).storage),
        mix(f, i, .55),
        4,
        dash: const [.1, 9.7],
      );
    }
    // where the block did not ink
    final r = rnd((v().abs() * 1000000).floor() + 31);
    for (var n = 0; n < (face.x ? 22 : 26); n++) {
      final x = 10 + r() * 80, y = 10 + r() * 80;
      if (sqrt(pow(x - 50, 2) + pow(y - 50, 2)) > 33) {
        t.circle(x, y, .7 + r() * 1.5, face.palette.bg, opacity: .7);
      }
    }
    for (var n = 0; n < 9; n++) {
      final x = 16 + n * 8.5 + v();
      t.line(
        _segment(
          Offset(x, 92.5),
          Offset(x + (n.isOdd ? 1.5 : -1) + v(), 98 + v()),
        ),
        f,
        1.8,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final v = _own(t.face);
    t.sheet(
      svg(_scallop(8, 6))
          .transform(Pose(r: v() * 1.4).matrix(const Offset(50, 50)).storage),
    );
    t.line(
      rrect(15, 15, 70, 70, 3),
      t.face.ink,
      1.6,
      dash: [5 + v(), 4 + v() * .7],
    );
  }
}

/// A printer's registration mark.
void _register(TileCanvas t, double x, double y, Color c) {
  t.ring(x, y, 4, c, 1.4);
  t.line(svg('M${x - 7} ${y}h14M$x ${y - 7}v14'), c, 1.2);
}

class _Riso extends TileStyle {
  const _Riso();
  @override
  int get number => 8;
  @override
  String? get material => 'paper-photo';
  @override
  bool get busy => true;

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 52)
      : const TileLetter(size: 52, markY: 77, patch: true);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(x: -10), const Pose(x: 7));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    // the two inks slide into register
    final first = _run(
      face,
      const [Pose(x: 14, y: 5, o: 0), Pose.rest],
      .1,
      .9,
    );
    final second = _run(face, const [Pose(x: -14, o: 0), Pose.rest], 0, .9);
    final v = _own(face);
    final under = Offset(5 + v() * 1.8, 5 + v() * 1.8);
    final ringAt = Offset(52.5 + v() * 1.6, 51.5 + v() * 1.6);
    final screen = Offset(v() * 2.5, v() * 2.5);
    final dots = rnd((v().abs() * 1000000).floor() + 7);
    if (!face.x) {
      t.piece(
        55,
        55,
        first,
        () => t.rect(under.dx, under.dy, 100, 100, 4, face.palette.pk),
      );
    }
    t.rect(0, 0, 100, 100, 4, f);
    final d = face.x ? mix(f, face.palette.faint, .6) : mix(f, i, .5);
    t.piece(50, 50, second, () {
      for (var r = 0; r < 13; r++) {
        for (var c = 0; c < 13; c++) {
          final x = 4.0 + c * 8 + (r % 2) * 4 + screen.dx;
          final y = 4.0 + r * 8 + screen.dy;
          // how much ink this dot of the screen took
          final took = .85 + dots() * .3;
          if (x > 97) continue;
          final h = sqrt(pow(x - 50, 2) + pow(y - 50, 2));
          var k = 0.0;
          if (face.g) k = max(0, (h - 36) / 32);
          if (face.y && h > 36) {
            k = max(0, (x + y - 118) / 66) + max(0, (82 - x - y) / 66);
          }
          if (face.x) k = r % 3 == 0 && c % 3 == 0 && h > 34 ? .4 : 0;
          if (face.marked && y > 72 && x > 24 && x < 76) k = 0;
          if (k > .08) t.circle(x, y, min(4.4, k * 4.6) * took, d);
        }
      }
    });
    if (!face.x) {
      t.piece(ringAt.dx, ringAt.dy, first, () {
        t.ring(ringAt.dx, ringAt.dy, 38, away(f, i, .5), 2.6);
      });
    }
    _register(t, 11 + v(), 11 + v(), _c(face));
    _register(t, 89 + v(), 11 + v(), _c(face));
  }

  @override
  void paintBlank(TileCanvas t) {
    final ink = t.face.ink;
    _card(t, 1, 4);
    final v = _own(t.face);
    _register(t, 11 + v(), 11 + v(), ink);
    _register(t, 89 + v(), 11 + v(), ink);
    for (var j = 0; j < 10; j++) {
      final r = (j.isOdd ? 1.6 : 2.4) * (1 + v() * .22);
      t.circle(10 + j * 8.9, 90 + v() * .6, r, ink);
      if (j < 9) t.circle(14.5 + j * 8.9, 83 + v() * .6, 1 + v() * .25, ink);
    }
  }
}

/// The seed of this tile's own pour of wax.
int _pour(TileFace f) => (f.seed + 1) * 2654435761 % 2147483647;

/// A crack in the rim of a seal at [a], wandering in by [v]; it stops short of
/// the letter.
void _crack(TileCanvas t, double a, double Function() v) {
  Offset at(double r, double turn) =>
      Offset(50 + r * cos(a + turn), 50 + r * sin(a + turn));
  final path = Path()..moveTo(at(47, 0).dx, at(47, 0).dy);
  for (final r in [43.0, 39.5, 35.0]) {
    final p = at(r, v() * .09);
    path.lineTo(p.dx, p.dy);
  }
  t.line(path, shade(t.face.f, .35), 1.4, opacity: .8);
}

/// The edge of a pressed seal: a wobbly round of radius [r].
Path _blob(int seed, double r, double wobble) {
  final next = rnd(seed);
  final p = [
    for (final o in ngon(50, 50, r, 14))
      const Offset(50, 50) +
          (o - const Offset(50, 50)) * (1 + (next() - .5) * wobble),
  ];
  Offset mid(Offset a, Offset b) => (a + b) / 2;
  final start = mid(p[0], p[1]);
  final path = Path()..moveTo(start.dx, start.dy);
  for (var n = 0; n < 14; n++) {
    final a = p[(n + 1) % 14], m = mid(a, p[(n + 2) % 14]);
    path.quadraticBezierTo(a.dx, a.dy, m.dx, m.dy);
  }
  return path..close();
}

class _WaxSeal extends TileStyle {
  const _WaxSeal();
  @override
  int get number => 9;
  @override
  String? get material => 'rubber-flat';

  @override
  TileLetter letter(TileFace f) =>
      TileLetter(size: 46, markY: f.blank || f.x ? 82 : 74);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      t < .35
      ? null
      : TileGesture.body(
          t,
          const [
            Pose(sx: 1.18, sy: .8),
            Pose(sx: .94, sy: 1.07),
            Pose(sx: 1.03, sy: .97),
            Pose.rest,
          ],
          offsets: const [0, .45, .75, 1],
          origin: Alignment.bottomCenter,
        );

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final ops = _Ops();
    final v = _own(face);
    Path? poured;
    // the die is pressed a little off the middle of the wax
    final die = _nudge(v, 50, 50, 1.6);
    void ring(double r, Color c, double w) =>
        ops.piece(die.dx, die.dy, () => t.ring(die.dx, die.dy, r, c, w));
    if (face.x) {
      final round = _blob(_pour(face), 44, .05);
      ops.still(() => t.fill(round, f));
      ring(36, away(f, i, .3), 4);
    } else {
      final blob = face.g
          ? _blob(_pour(face), 47, .13)
          : _blob(_pour(face), 47, .2);
      poured = blob;
      ops.still(() {
        t.fill(blob.shift(const Offset(1.5, 2.5)), shade(f, .28));
        t.fill(blob, f);
      });
      ring(39, away(f, i, .3), 3.5);
      ring(36, mix(f, i, .3), 1.6);
      if (face.g) {
        for (final p in ngon(die.dx, die.dy, 43, 16, v() * .2)) {
          ops.piece(
            p.dx,
            p.dy,
            () => t.circle(p.dx, p.dy, 2.2, away(f, i, .4)),
          );
        }
      }
    }
    ops.paint(t, (_, _) => _run(face, _appear, .3, .6));
    final shine = Offset(v() * 1.8, v() * 1.8);
    if (face.x) {
      _gleam(t, 'M17 33Q24 17 40 12', 4, .85, shine);
    } else {
      _gleam(t, 'M14 38Q18 17 40 11', 5, .85, shine);
      _under(t, 'M82 68Q70 87 49 89', 4.5);
      // the spatter off the spoon, and a crack where the wax cooled
      final a = -.85 + v() * .22;
      t.circle(50 + 45 * cos(a), 50 + 45 * sin(a), 2.6 + v() * .7, f);
      final b = a + .2 + v() * .07;
      t.circle(50 + 44 * cos(b), 50 + 44 * sin(b), 1.6 + v() * .5, f);
      final at = pi * (.55 + v() * .45);
      t.clip(poured!, () => _crack(t, at, v));
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final v = _own(t.face);
    t.sheet(_blob(_pour(t.face), 47, .13));
    t.ring(50 + v() * 1.4, 50 + v() * 1.4, 38, t.face.ink, 2.6);
    _sheen(t, 'M17 36Q22 20 40 13', 3.5, Offset(v(), v()));
  }
}

/// The eight corners of a square cut off at its corners.
List<Offset> _oct(double a, double c) => [
  Offset(a + c, a),
  Offset(100 - a - c, a),
  Offset(100 - a, a + c),
  Offset(100 - a, 100 - a - c),
  Offset(100 - a - c, 100 - a),
  Offset(a + c, 100 - a),
  Offset(a, 100 - a - c),
  Offset(a, a + c),
];

Color _bright(Color c, double b) => b == 1
    ? c
    : Color.from(
        alpha: c.a,
        red: min(1.0, c.r * b),
        green: min(1.0, c.g * b),
        blue: min(1.0, c.b * b),
      );

class _CutGems extends TileStyle {
  const _CutGems();
  @override
  int get number => 10;
  @override
  String? get material => 'glass';

  @override
  TileLetter letter(TileFace f) => f.blank
      ? const TileLetter(size: 46)
      : TileLetter(size: 46, markY: f.y ? 76 : 75);

  @override
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      _whole(t, const Pose(s: 1.22, r: -8), const Pose(s: .94, r: 3));

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final v = _own(face);
    // the table is never cut dead centre
    final skew = Offset(v() * 2, v() * 2);
    // the facets flash one after another
    void gem(List<Offset> out, List<Offset> table) {
      final inn = [for (final p in table) p + skew];
      final n = out.length;
      for (var j = 0; j < n; j++) {
        final a = out[j], b = out[(j + 1) % n];
        final facet = poly([a, b, inn[(j + 1) % n], inn[j]]);
        final l =
            (100 - (a.dx + b.dx) / 2 - (a.dy + b.dy) / 2) / 70 + v() * .22;
        final flash = face.after >= 1
            ? 1.0
            : 1.9 -
                  .9 *
                      Curves.easeOut.transform(
                        face.part(0, .6, i: j, n: n, step: .05),
                      );
        final tone = l > 0
            ? lit(f, min(.5, l * .6))
            : shade(f, min(.4, -l * .45));
        t.fill(facet, _bright(tone, flash));
        t.line(facet, _bright(shade(f, .2), flash), .8);
      }
      t.fill(poly(inn), f);
      t.line(
        Path()..addPolygon([inn[n - 1], inn[0], inn[1]], false),
        lit(f, .55),
        1.6,
      );
    }

    if (face.g) gem(_oct(1, 22), _oct(14, 16));
    if (face.y) gem(ngon(50, 50, 54, 6), ngon(50, 50, 41, 6));
    if (face.x) {
      // a rough stone, each broken its own way
      final p = [
        for (final (x, y) in const [
          (22.0, 9.0),
          (68.0, 5.0),
          (93.0, 29.0),
          (95.0, 68.0),
          (73.0, 93.0),
          (29.0, 95.0),
          (6.0, 70.0),
          (8.0, 32.0),
        ])
          _nudge(v, x, y, 3.5),
      ];
      t.fill(poly(p), f);
      t.line(
        Path()
          ..addPolygon([p[1], Offset(74 + v() * 3, 20 + v() * 3), p[2]], false)
          ..addPolygon([p[6], Offset(22 + v() * 3, 72 + v() * 3), p[5]], false),
        mix(f, face.palette.faint, .6),
        1.5,
      );
      _gleam(t, 'M28 13L62 10', 2.5, .85, Offset(v() * 2, v()));
    } else {
      _gleam(
        t,
        face.g ? 'M19 33V24L28 17' : 'M13 40L24 20',
        3.5,
        1,
        Offset(v() * 1.3, v() * 1.3),
      );
      for (final (x, y, _, _) in _inset(20)) {
        final at = _nudge(v, x, y, .9) + skew / 2;
        final r = 3.2 + v() * .6;
        t.circle(at.dx, at.dy, r, lit(f, .5), raw: true);
        t.ring(at.dx, at.dy, r, shade(f, .3), 1);
      }
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    final o = _oct(1.5, 21), n = _oct(14, 16);
    t.sheet(poly(o));
    t.line(poly(n), t.face.ink, 1.6);
    for (var j = 0; j < 8; j++) {
      t.line(_segment(o[j], n[j]), t.face.ink, 1.6);
    }
    _sheen(t, 'M19 33V24L28 17', 3);
  }

  /// A glint crosses the stone, over the letter too, once the colour is on.
  @override
  Widget change(TileChange c) {
    if (c.t < .5) return c.face(c.from);
    if (c.removing) return c.face(c.to);
    return SizedBox.square(
      dimension: c.to.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          c.face(c.to),
          Positioned.fill(
            child: CustomPaint(painter: _Glint(140 * span(c.to.after, .05, 1))),
          ),
        ],
      ),
    );
  }
}

class _Glint extends CustomPainter {
  const _Glint(this.x);
  final double x;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100)
      ..clipPath(rrect(8, 8, 84, 84, 28))
      ..translate(x, 0)
      ..drawPath(
        svg('M-30 110L10 -10H28L-12 110Z'),
        Paint()..color = tileLight.withAlpha(0x8C),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_Glint old) => old.x != x;
}
