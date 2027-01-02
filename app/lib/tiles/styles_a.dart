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

  /// Draws all, piece i of n posed by [pose]. With [order] the pieces take
  /// their turns from the least of it to the most, not as they are listed.
  void paint(
    TileCanvas t,
    Pose Function(int i, int n) pose, {
    num Function(Offset at)? order,
  }) {
    final at = [for (final o in _list) ?o.at];
    final n = at.length;
    final turn = [for (var i = 0; i < n; i++) i];
    if (order != null) {
      final by = [for (var i = 0; i < n; i++) i]
        ..sort((a, b) => order(at[a]).compareTo(order(at[b])));
      for (var k = 0; k < n; k++) {
        turn[by[k]] = k;
      }
    }
    // (pieces one after another within the same clip take it once)
    Path? within;
    void clipped(Path? clip) {
      if (identical(clip, within)) return;
      if (within != null) t.canvas.restore();
      if (clip != null) {
        t.canvas
          ..save()
          ..clipPath(clip);
      }
      within = clip;
    }

    var i = 0;
    for (final op in _list) {
      final at = op.at;
      if (at == null) {
        clipped(null);
        t.still(op.draw);
        continue;
      }
      final p = t.face.after >= 1 ? Pose.rest : pose(turn[i], n);
      i++;
      clipped(op.clip);
      t.piece(at.dx, at.dy, p, op.draw);
    }
    clipped(null);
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

/// Turns taken round the middle of the tile from angle [from], one way ([way]
/// 1) or the other (-1).
num Function(Offset) _round(double from, double way) =>
    (p) => (way * (atan2(p.dy - 50, p.dx - 50) - from)) % (2 * pi);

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
      // none under the colour-blind mark
      if (face.marked && y > 68 && y < 88 && x > 27 && x < 73) return;
      final at = _nudge(v, x, y, 1.3);
      final size = r * (1 + v() * .16);
      final eye = _nudge(v, at.dx, at.dy, size * .24);
      ops.piece(at.dx, at.dy, () {
        t.circle(at.dx, at.dy, size, d);
        t.circle(eye.dx, eye.dy, size * .42, f);
      });
    }

    // three ties bound close together
    void trio(double x, double y, double turn, [double r = 3.4]) {
      for (final p in ngon(x, y, r * 1.35, 3, turn)) {
        tie(p.dx, p.dy, r);
      }
    }

    // the motif this piece of cloth was tied to
    final way = face.pick(4);
    if (face.g) {
      switch (way) {
        case 0:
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
        case 1:
          // a square within a square
          for (var i = 0; i < 9; i++) {
            final a = 9 + i * 10.25;
            tie(a, 9, 4.6);
            tie(a, 91, 4.6);
            if (i > 0 && i < 8) {
              tie(9, a, 4.6);
              tie(91, a, 4.6);
            }
          }
          for (var i = 0; i < 5; i++) {
            final a = 22 + i * 14.0;
            tie(a, 20, 2.6);
            tie(a, 80, 2.6);
            if (i > 0 && i < 4) {
              tie(20, a, 2.6);
              tie(80, a, 2.6);
            }
          }
        case 2:
          // a wheel, with a knot in each corner
          for (final p in ngon(50, 50, 40, 20, v() * .15)) {
            tie(p.dx, p.dy, 4.4);
          }
          for (final (x, y, a, b) in _inset(12)) {
            trio(x, y, atan2(-b, -a), 3.8);
          }
        default:
          // a flower in each corner, a diamond on each side
          for (final (x, y, _, _) in _inset(18)) {
            tie(x, y, 4.6);
            for (final p in ngon(x, y, 11, 7, v())) {
              tie(p.dx, p.dy, 3);
            }
          }
          for (final (x, y) in const [(50.0, 9.0), (91.0, 50.0), (9.0, 50.0)]) {
            tie(x, y, 5.6);
          }
          tie(50, 92, 5.6);
      }
    }
    if (face.y) {
      switch (way) {
        case 0:
          for (final p in ngon(50, 50, 41, 18)) {
            tie(p.dx, p.dy);
          }
        case 1:
          for (var i = 0; i < 5; i++) {
            final a = 11 + i * 19.5;
            tie(a, 11);
            tie(a, 89);
            if (i > 0 && i < 4) {
              tie(11, a);
              tie(89, a);
            }
          }
        case 2:
          for (final (k, p) in ngon(50, 50, 40, 16, v() * .2).indexed) {
            tie(p.dx, p.dy, k.isEven ? 6 : 2.6);
          }
        default:
          for (final (k, p) in ngon(50, 50, 40, 8).indexed) {
            trio(p.dx, p.dy, k * pi / 4, 3);
          }
      }
    }
    if (face.x) {
      switch (way) {
        case 0:
          for (final (x, y, _, _) in _inset(12)) {
            tie(x, y);
          }
        case 1:
          for (final (x, y, a, b) in _inset(14)) {
            trio(x, y, atan2(-b, -a), 3);
          }
        case 2:
          for (final (x, y) in const [
            (50.0, 10.0), (90.0, 50.0), (50.0, 90.0), (10.0, 50.0), //
          ]) {
            tie(x, y, 4.8);
          }
        default:
          for (final (k, (x, y, a, b)) in _inset(13).indexed) {
            k.isEven ? trio(x, y, atan2(-b, -a), 3.4) : tie(x, y, 3.2);
          }
      }
    }
    // the knots open round the cloth, from where the dyer began
    final start = face.pick(8, 1) * pi / 4 - pi;
    final spin = face.pick(2, 2) == 0 ? 1.0 : -1.0;
    ops.paint(
      t,
      (i, n) =>
          _run(face, _pop, 0, .75, i: i, n: n, step: .02, offsets: _popAt),
      order: _round(start, spin),
    );
    final creased = face.pick(3, 3);
    t.still(() {
      for (final (k, (x, y, a, b)) in _corners.indexed) {
        if (creased > 0 && k % 2 == creased - 1) continue;
        // each fold of cloth creased its own way
        final j = v() * 4, m = v() * 4;
        t.line(
          Path()
            ..moveTo(x + a * (19 + j), y + b * 3)
            ..relativeQuadraticBezierTo(
              a * -2,
              b * 7,
              a * (-7 - j),
              b * (9 + m),
            )
            ..moveTo(x + a * 3, y + b * (19 + m))
            ..relativeQuadraticBezierTo(
              a * 7,
              b * -2,
              a * (9 + j),
              b * (-7 - m),
            ),
          _c(face),
          1.6,
          opacity: .7,
        );
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final ink = t.face.ink;
    _card(t, 1, 9);
    final v = _own(t.face);
    void knot(double x, double y, [double r = 3.6]) {
      t.ring(x, y, r + v() * .4, ink, 1.8);
      t.circle(x + v() * .7, y + v() * .7, r * .3, ink);
    }

    final way = t.face.pick(4);
    for (final (k, (cx, cy, a, b)) in _inset(13).indexed) {
      final Offset(dx: x, dy: y) = _nudge(v, cx, cy, 1.2);
      if (way == 1 || (way == 3 && k.isEven)) {
        for (final p in ngon(x, y, 4.4, 3, atan2(-b, -a))) {
          knot(p.dx, p.dy, 2.4);
        }
      } else if (way != 2) {
        knot(x, y);
      }
      _thread(
        t,
        'M${x + a * 8} ${y - b * 5}q${a * -2} ${b * 3} ${a * -4} ${b * 3}'
        'M${x - a * 5} ${y + b * 8}q${a * 3} ${b * -2} ${a * 3} ${b * -4}',
        1.4,
      );
    }
    if (way == 2) {
      for (final (x, y) in const [
        (50.0, 10.0), (90.0, 50.0), (50.0, 90.0), (10.0, 50.0), //
      ]) {
        knot(x + v(), y + v());
      }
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

  /// The point [at] (9 to 91) along side [side] of a square [m] in, out of line
  /// by [wave] as it goes.
  static Offset _seamAt(int side, double m, double at, double wave) {
    final d = m + wave * sin(at * pi / 14);
    return switch (side) {
      0 => Offset(at, d),
      1 => Offset(100 - d, at),
      2 => Offset(100 - at, 100 - d),
      _ => Offset(d, 100 - at),
    };
  }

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
    void st(Offset p, Offset q) {
      // where the needle went in and came out
      final a = _nudge(v, p.dx, p.dy, 1.1), b = _nudge(v, q.dx, q.dy, 1.1);
      ops.piece(
        (a.dx + b.dx) / 2,
        (a.dy + b.dy) / 2,
        () => t.line(_segment(a, b), c, 3.4),
      );
    }

    // a running stitch round a square of inset m
    void run(double m, int n, [double wave = 0]) {
      final a = m + 9, u = (100 - m - 9 - a) / n;
      for (var side = 0; side < 4; side++) {
        for (var j = 0; j < n; j++) {
          st(
            _seamAt(side, m, a + u * j + 1.5, wave),
            _seamAt(side, m, a + u * (j + 1) - 1.5, wave),
          );
        }
      }
    }

    void cross(double x, double y, double r) {
      st(Offset(x - r, y - r), Offset(x + r, y + r));
      st(Offset(x + r, y - r), Offset(x - r, y + r));
    }

    void knot(double x, double y, [double size = 2.6]) {
      final at = _nudge(v, x, y, 1.2);
      final r = size + v() * .4;
      ops.piece(at.dx, at.dy, () => t.circle(at.dx, at.dy, r, c));
    }

    // [n] angles of stitch, one inside the other, in each corner
    void angles(double m, int n) {
      for (final (x, y, a, b) in _inset(m)) {
        for (var k = 0; k < n; k++) {
          final p = Offset(x + a * k * 6, y + b * k * 6);
          final long = 13.0 - k * 3;
          st(p, p + Offset(a * long, 0));
          st(p, p + Offset(0, b * long));
        }
      }
    }

    // the pattern this patch was marked out with
    final way = face.pick(4);
    if (face.g) {
      switch (way) {
        case 0:
          run(10, 6);
          run(18, 5);
          for (final (x, y, _, _) in _inset(12)) {
            cross(x, y, 3.6);
          }
        case 1:
          run(9.5, 6);
          run(18.5, 9, 2.6);
          for (final (x, y, a, b) in _inset(12)) {
            knot(x, y, 3);
            knot(x + a * 6, y, 2.2);
            knot(x, y + b * 6, 2.2);
          }
        case 2:
          run(9.5, 8);
          angles(17, 2);
          for (final (x, y) in const [
            (50.0, 18.0),
            (18.0, 50.0),
            (82.0, 50.0),
          ]) {
            cross(x, y, 4.4);
          }
        default:
          run(11, 9, 3);
          run(20, 7, -2.6);
          for (final (x, y, _, _) in _inset(11)) {
            knot(x, y, 3.6);
          }
      }
    }
    if (face.y) {
      switch (way) {
        case 0:
          run(10, 6);
          cross(50, 19, 4);
          cross(81, 50, 4);
          cross(19, 50, 4);
          for (final (x, y, _, _) in _inset(20)) {
            knot(x, y);
          }
        case 1:
          run(12, 9, 3.2);
          for (final (x, y, _, _) in _inset(22)) {
            cross(x, y, 3.6);
          }
        case 2:
          run(9.5, 8);
          angles(18, 1);
        default:
          run(10, 5);
          for (var k = -1; k <= 1; k++) {
            knot(50 + k * 9.0, 19);
            knot(19, 50 + k * 9.0);
            knot(81, 50 + k * 9.0);
          }
      }
    }
    if (face.x) {
      switch (way) {
        case 0:
          run(11, 4);
        case 1:
          run(12, 8, 2.8);
        case 2:
          angles(11, 2);
        default:
          run(11, 7);
      }
    }
    // the needle goes round, from where it was first put in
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
      order: _round(
        face.pick(4, 1) * pi / 2 - pi * 3 / 4,
        face.pick(2, 2) == 0 ? 1 : -1,
      ),
    );
    t.still(() {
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
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 20);
    final v = _own(t.face);
    final dashes = Path();
    void st(Offset p, Offset q) => dashes.addPath(
      _segment(_nudge(v, p.dx, p.dy, .8), _nudge(v, q.dx, q.dy, .8)),
      Offset.zero,
    );
    final way = t.face.pick(4);
    if (way == 2) {
      for (final (x, y, a, b) in _inset(10)) {
        for (var k = 0; k < 2; k++) {
          final p = Offset(x + a * k * 7, y + b * k * 7);
          st(p, p + Offset(a * (14.0 - k * 4), 0));
          st(p, p + Offset(0, b * (14.0 - k * 4)));
        }
      }
    } else {
      final (n, wave) = switch (way) {
        0 => (4, 0.0),
        1 => (7, 2.8),
        _ => (7, 0.0),
      };
      final u = 64 / n;
      for (var side = 0; side < 4; side++) {
        for (var j = 0; j < n; j++) {
          st(
            _seamAt(side, 10, 18 + u * j + 1.5, wave),
            _seamAt(side, 10, 18 + u * (j + 1) - 1.5, wave),
          );
        }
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

  /// The stencil's quarter, laid in the corner at the origin.
  static void _motif(TileCanvas t, int way) {
    final f = t.face.f, i = t.face.i;
    final soft = away(f, i, .28), hard = away(f, i, .7);
    final line = mix(f, i, .7);
    switch (way) {
      case 0:
        t.fill(svg('M0 0H34A34 34 0 0 1 0 34Z'), soft);
        t.line(svg('M25 0A25 25 0 0 1 0 25'), line, 3.5);
        t.fill(svg('M0 0H13A13 13 0 0 1 0 13Z'), hard);
      case 1:
        // a petal along the diagonal, a leaf along each side
        t.fill(svg('M2 2C26 4 34 12 33 33C12 34 4 26 2 2Z'), soft);
        t.line(svg('M2 2C26 4 34 12 33 33C12 34 4 26 2 2Z'), line, 2);
        t.fill(svg('M8 8C18 10 24 15 25 25C15 24 10 18 8 8Z'), hard);
        t.fill(
          svg('M20 0Q32-2 44 0Q32 9 20 0ZM0 20Q-2 32 0 44Q9 32 0 20Z'),
          hard,
        );
      case 2:
        // steps
        t.fill(svg('M0 0H36V11H25V25H11V36H0Z'), soft);
        t.line(svg('M36 11H25V25H11V36'), line, 2.6);
        t.fill(svg('M0 0H14V14H0Z'), hard);
      default:
        // a fan
        t.fill(svg('M0 0H36A36 36 0 0 1 0 36Z'), soft);
        t.line(svg('M0 0L34 13M0 0L26 26M0 0L13 34'), line, 2.4);
        t.line(svg('M36 0A36 36 0 0 1 0 36'), line, 2.4);
        t.circle(0, 0, 12, hard);
    }
  }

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
    // which stencil this tile was poured in
    final way = face.pick(4);
    void quarter((double, double, double, double) c) {
      final (x, y, sx, sy) = c;
      final grow = k * (1 + v() * .08);
      ops.piece(x, y, () {
        t.canvas
          ..save()
          ..translate(x + slip.dx, y + slip.dy)
          ..scale(sx * grow, sy * grow);
        _motif(t, way);
        t.canvas.restore();
      }, clip: inside);
    }

    final mid = mix(f, i, .7);
    if (face.g) {
      _corners.forEach(quarter);
      final between = face.pick(3, 1);
      ops.still(() {
        for (var side = 0; side < 4; side++) {
          if (side == 2 && face.marked) continue;
          t.canvas
            ..save()
            ..translate(50, 50)
            ..rotate(side * pi / 2)
            ..translate(-50 + slip.dx, -50 + slip.dy);
          switch (between) {
            case 0:
              t.fill(svg('M50 2l5 8l-5 8l-5-8z'), mid);
            case 1:
              t.circle(50, 9, 4.6, mid);
              t.circle(41, 6, 2.2, mid);
              t.circle(59, 6, 2.2, mid);
            default:
              t.line(svg('M40 7H60M44 14H56'), mid, 3.4);
          }
          t.canvas.restore();
        }
      });
    }
    if (face.y) {
      final other = face.pick(2, 2);
      quarter(_corners[other]);
      quarter(_corners[other + 2]);
    }
    if (face.x) {
      final line = mix(f, face.palette.faint, .7);
      ops.piece(50, 50, () {
        switch (way) {
          case 0:
            t.line(rrect(7, 7, 86, 86, 3).shift(slip), line, 2.4);
          case 1:
            for (final (x, y, a, b) in _inset(7)) {
              final petal =
                  'M$x ${y}q${a * 20} ${b * 3} ${a * 21} ${b * 21}'
                  'q${a * -18} ${b * -1} ${a * -21} ${b * -21}z';
              t.line(svg(petal).shift(slip), line, 2);
            }
          case 2:
            for (final (x, y, a, b) in _inset(7)) {
              t.line(
                svg('M$x ${y + b * 22}V${y}H${x + a * 22}').shift(slip),
                line,
                3,
              );
              t.rect(x + a * 6 - 3.5, y + b * 6 - 3.5, 7, 7, 0, line);
            }
          default:
            t.line(rrect(6, 6, 88, 88, 3).shift(slip), line, 1.8);
            t.line(rrect(12, 12, 76, 76, 2).shift(slip), line, 1.8);
        }
      });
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
    final spin = face.pick(2, 3) == 0 ? 1.0 : -1.0;
    ops.paint(
      t,
      (_, _) => _run(
        face,
        [Pose(s: .4, r: -60 * spin), Pose.rest],
        0,
        1,
        curve: const Cubic(.3, 1.5, .5, 1),
      ),
    );
    t.still(() {
      t.line(rrect(1.5, 1.5, 97, 97, 5), shade(f, .32), 3);
      _gleam(t, 'M6 40V11Q6 6 11 6H46', 4, .85, Offset(v().abs(), v().abs()));
      _under(t, 'M54 94H89Q94 94 94 89V60');
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 6);
    final v = _own(t.face);
    t.line(rrect(5, 5, 90, 90, 3), t.face.ink, 1.6);
    final way = t.face.pick(4);
    final arcs = Path();
    for (final (x, y, sx, sy) in _inset(5)) {
      final r = 25 + v() * 2.5;
      switch (way) {
        case 0 || 3:
          arcs
            ..moveTo(x, y + sy * r)
            ..arcToPoint(
              Offset(x + sx * r, y),
              radius: Radius.circular(r),
              clockwise: sx * sy < 0,
            );
          if (way == 3) {
            arcs
              ..moveTo(x, y)
              ..relativeLineTo(sx * r * .72, sy * r * .72);
          }
        case 1:
          arcs
            ..moveTo(x, y)
            ..relativeQuadraticBezierTo(sx * r, sy * 3, sx * r, sy * r)
            ..relativeQuadraticBezierTo(sx * (3 - r), 0, -sx * r, -sy * r);
        default:
          arcs
            ..moveTo(x, y + sy * r)
            ..relativeLineTo(sx * r / 3, 0)
            ..relativeLineTo(0, -sy * r / 3)
            ..relativeLineTo(sx * r / 3, 0)
            ..relativeLineTo(0, -sy * r / 3)
            ..relativeLineTo(sx * r / 3, 0)
            ..relativeLineTo(0, -sy * r / 3);
      }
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

  static const _sides = [
    (50.0, 13.0), (87.0, 50.0), (50.0, 87.0), (13.0, 50.0), //
  ];
  static const _corners4 = [
    (20.0, 20.0), (80.0, 20.0), (80.0, 80.0), (20.0, 80.0), //
  ];

  /// The dots the kolam is laid out on: the middle and the radius of each.
  static List<(double, double, double)> _grid(
    int way,
    double Function() v, {
    bool coloured = true,
  }) {
    (double, double, double) dot((double, double) p, double r) {
      final at = _nudge(v, p.$1, p.$2, 1.5);
      return (at.dx, at.dy, r * (1 + v() * .18));
    }

    final big = coloured ? 3.4 : 3.2;
    return switch (way) {
      // on the four sides
      0 => [
        for (final p in _sides) dot(p, big),
        if (!coloured)
          for (final p in _corners4) dot(p, 2.2),
      ],
      // a ring of eight
      1 => [
        for (final (k, p) in ngon(50, 50, 39, 8, -pi / 2).indexed)
          dot((p.dx, p.dy), k.isEven ? big : 2.4),
      ],
      // in the corners
      2 => [
        for (final p in _corners4) dot((p.$1 * 1.1 - 5, p.$2 * 1.1 - 5), big),
        for (final p in _sides) dot(p, 2),
      ],
      // three in a row at each side
      _ => [
        for (final (x, y) in _sides)
          for (var k = -1; k <= 1; k++)
            dot((
              x + (x == 50 ? k * 10 : 0),
              y + (y == 50 ? k * 10 : 0),
            ), k == 0 ? big : 2),
      ],
    };
  }

  /// The loop drawn round the top dot, to be turned to the other sides.
  static Path _loop(double Function() v) => Path()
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
    );

  /// One line that swells and draws in [lobes] times round the middle, from
  /// angle [from] through [sweep].
  static Path _wave(
    double Function() v,
    int lobes,
    double r,
    double swell,
    double from, [
    double sweep = 2 * pi,
  ]) {
    final path = Path();
    final lean = v() * .7;
    const n = 72;
    for (var k = 0; k <= n; k++) {
      final a = from + sweep * k / n;
      final far =
          r + swell * cos(lobes * (a + pi / 2)) + .5 * sin(3 * a + lean);
      final x = 50 + far * cos(a), y = 50 + far * sin(a);
      k == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
    }
    return path;
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final c = face.x ? mix(f, face.palette.faint, .9) : mix(f, face.i, .85);
    final ops = _Ops();
    ops.still(() => t.rect(1, 1, 98, 98, 24, f));
    final v = _own(face);
    final way = face.pick(4);
    for (final (x, y, r) in _grid(way, v)) {
      if (face.marked && y > 74 && x > 27 && x < 73) continue;
      ops.piece(x, y, () => t.circle(x, y, face.x ? r * .85 : r, c));
    }
    // the loops, no hand drawing the same one twice
    final loops = <Path>[];
    Path turned(Path p, double by) =>
        p.transform(Pose(r: by + v() * 3).matrix(const Offset(50, 50)).storage);
    if (face.g) {
      switch (way) {
        case 0:
          for (final turn in face.marked ? [0, 90, 270] : [0, 90, 180, 270]) {
            loops.add(turned(_loop(v), turn.toDouble()));
          }
        case 1:
          // one line, winding in and out of the eight
          loops.add(_wave(v, 8, 39, 6.5, -pi / 2));
        case 2:
          for (final turn in const [45.0, 135.0, 225.0, 315.0]) {
            loops.add(turned(_loop(v), turn));
          }
        default:
          // two squares laced together
          for (final turn in const [0.0, 45.0]) {
            loops.add(
              turned(poly(ngon(50, 50, turn == 0 ? 44 : 47, 4, -pi / 2)), turn),
            );
          }
      }
    }
    if (face.y) {
      switch (way) {
        case 0:
          for (final turn in face.marked ? [90, 270] : [0, 180]) {
            loops.add(turned(_loop(v), turn.toDouble()));
          }
        case 1:
          loops.add(_wave(v, 8, 39, 6.5, pi * .75, pi / 2));
          loops.add(_wave(v, 8, 39, 6.5, -pi / 4, pi / 2));
        case 2:
          final other = face.pick(2, 1) * 90.0;
          for (final turn in const [45.0, 225.0]) {
            loops.add(turned(_loop(v), turn + other));
          }
        default:
          loops.add(turned(poly(ngon(50, 50, 44, 4, -pi / 2)), 0));
      }
    }
    final from = face.pick(2, 2);
    // the loops are drawn on, one after another, from one side or the other
    ops.still(() {
      for (var j = 0; j < loops.length; j++) {
        final p = face.after >= 1
            ? 1.0
            : Curves.easeInOut.transform(
                face.part(
                  0,
                  .9,
                  i: from == 0 ? j : loops.length - 1 - j,
                  n: loops.length,
                  step: .04,
                ),
              );
        t.trace(loops[j], c, way == 3 ? 2.6 : 3.2, p);
      }
    });
    ops.paint(t, (_, _) => _run(face, _pop, .4, .6, offsets: _popAt));
    t.still(() {
      for (final (x, y, a, b) in _inset(9)) {
        final d = _c(face);
        for (final (px, py) in [(x, y), (x + a * 8, y), (x, y + b * 8)]) {
          if (way == 3 && (px != x || py != y)) continue;
          t.circle(px + v(), py + v(), 1.8 + v() * .35, d);
        }
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 24);
    final v = _own(t.face);
    for (final (x, y, r) in _grid(t.face.pick(4), v, coloured: false)) {
      t.circle(x, y, r, t.face.ink);
    }
  }
}

/// A point of an oval of [rx] by [ry], the [j]th of [n].
Offset _onOval(double rx, double ry, num j, int n) =>
    Offset(50 + rx * cos(j * 2 * pi / n), 50 + ry * sin(j * 2 * pi / n));

Path _bend(double x0, double y0, double cx, double cy, double x1, double y1) =>
    Path()
      ..moveTo(x0, y0)
      ..quadraticBezierTo(cx, cy, x1, y1);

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
    // the stitch this mirror was held down with
    final way = face.pick(4);
    Offset out(num j, int n) => _onOval(43.5 + v() * .9, 48.5 + v() * .9, j, n);
    Offset inn(num j, int n) => _onOval(36.5 + v() * .9, 43 + v() * .9, j, n);
    if (face.g) {
      switch (way) {
        case 0:
          final a = [for (var j = 0; j < 30; j++) out(j + v() * .18, 30)];
          final b = [for (var j = 0; j < 30; j++) inn(j + v() * .18, 30)];
          for (var j = 0; j < 30; j++) {
            t.line(
              _segment(a[j], b[(j + 1) % 30])
                ..addPath(_segment(a[j], b[(j + 29) % 30]), Offset.zero),
              c,
              1.8,
            );
          }
        case 1:
          // blanket stitch with a knot at each end
          for (var j = 0; j < 20; j++) {
            final a = out(j, 20), b = inn(j + v() * .1, 20);
            t.line(_segment(a, b), c, 2.4);
            t.circle(a.dx, a.dy, 2.7, c);
          }
          t.line(oval(50, 50, 37, 43), c, 2.2);
        case 2:
          // a chain of loops
          for (var j = 0; j < 22; j++) {
            final p = _onOval(40 + v() * .7, 45.5 + v() * .7, j, 22);
            t.ring(p.dx, p.dy, 4.6 + v() * .3, c, 1.8);
          }
        default:
          // two rows of running zigzag
          for (final half in const [0.0, .5]) {
            final path = Path();
            for (var j = 0; j <= 32; j++) {
              final p = j.isEven
                  ? _onOval(44, 49, j / 2 + half, 16)
                  : _onOval(36.5, 43, j / 2 + half, 16);
              final q = p + Offset(v() * .6, v() * .6);
              j == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
            }
            t.line(path, c, 1.7);
          }
      }
    }
    if (face.y) {
      switch (way) {
        case 0:
          for (var j = 0; j < 26; j++) {
            final a = j + v() * .16;
            t.line(_segment(out(a, 26), inn(a + v() * .2, 26)), c, 3);
          }
        case 1:
          for (var j = 0; j < 28; j++) {
            t.line(
              _segment(
                out(j, 28),
                j.isEven
                    ? inn(j, 28)
                    : _onOval(40.5 + v() * .6, 46 + v() * .6, j, 28),
              ),
              c,
              2.8,
            );
          }
        case 2:
          for (var j = 0; j < 13; j++) {
            final p = _onOval(40 + v(), 45.5 + v(), j, 13);
            t.ring(p.dx, p.dy, 4.6, c, 2);
          }
        default:
          // scallops standing on the rim
          for (var j = 0; j < 14; j++) {
            final a = out(j, 14), b = out(j + 1, 14);
            final m = _onOval(35, 41.5, j + .5, 14);
            t.line(_bend(a.dx, a.dy, m.dx, m.dy, b.dx, b.dy), c, 2.4);
            t.circle(a.dx, a.dy, 2.2, c);
          }
      }
    }
    if (face.x) {
      final dash = switch (way) {
        0 => [4 + v(), 4 + v()],
        1 => const [.1, 7.0],
        2 => [11 + v(), 4 + v()],
        _ => const [.1, 4.0, 6.0, 4.0],
      };
      t.line(oval(50, 50, 40, 45.5), c, way == 1 ? 3 : 2, dash: dash);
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
    final shine = Offset(v() * 2, v() * 2);
    final side = face.pick(3, 1);
    final d = switch (side) {
      0 => 'M22 42Q25 22 42 14',
      1 => 'M58 14Q75 22 78 42',
      _ => 'M21 58Q18 32 34 18',
    };
    _gleam(t, d, 4.5, .85, shine);
    if (!face.marked) {
      _gleam(
        t,
        side == 1 ? 'M24 63Q28 74 35 79' : 'M76 63Q72 74 65 79',
        3,
        .85,
        -shine,
      );
    }
  }

  @override
  void paintBlank(TileCanvas t) {
    t.sheet(oval(50, 50, 45, 50 - t.face.edgeWidth / 2));
    final ticks = Path();
    final v = _own(t.face);
    final way = t.face.pick(4);
    final n = way == 2 ? 14 : 22;
    for (var j = 0; j < n; j++) {
      final a = j + v() * .16;
      if (way == 2) {
        final p = _onOval(40 + v(), 45 + v(), a, n);
        ticks.addOval(Rect.fromCircle(center: p, radius: 3.6));
        continue;
      }
      final far = way == 1 && j.isOdd;
      ticks.addPath(
        _segment(
          _onOval(43 + v(), 47 + v(), a, n),
          _onOval(far ? 40 : 36 + v(), far ? 45 : 42 + v(), a + v() * .16, n),
        ),
        Offset.zero,
      );
      if (way == 3) {
        ticks.addPath(
          _segment(_onOval(43, 47, a, n), _onOval(36, 42, a + 1, n)),
          Offset.zero,
        );
      }
    }
    t.line(ticks, t.face.ink, way == 3 ? 1.4 : 1.8);
    t.fill(oval(50, 50, 34, 41), t.face.palette.blank, mat: 'glass');
    t.line(oval(50, 50, 34, 41), t.face.ink, 2.4);
    final side = t.face.pick(3, 1);
    _sheen(
      t,
      switch (side) {
        0 => 'M22 42Q25 22 42 14',
        1 => 'M58 14Q75 22 78 42',
        _ => 'M21 58Q18 32 34 18',
      },
      4,
      Offset(v() * 2, v() * 2),
    );
  }

  /// A band of light crosses the mirror, from one side or the other and at its
  /// own slant, and leaves the new face behind it.
  @override
  Widget change(TileChange c) {
    final p = const Cubic(.35, 0, .65, 1).transform(c.t.clamp(0.0, 1.0));
    final flip = c.to.pick(2, 2) == 1;
    final lean = const [60.0, 25.0, -40.0][c.to.pick(3, 3)];
    final edge = -38 + 176 * p + 30 * (lean > 0 ? 1 : .5);
    Widget turn(Widget w) => flip ? Transform.flip(flipX: true, child: w) : w;
    Widget side(TileFace f, bool after) => turn(
      ClipPath(
        clipper: _Slant(edge, lean, after: after),
        child: turn(c.face(f)),
      ),
    );
    return SizedBox.square(
      dimension: c.to.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          side(c.from, true),
          side(c.to, false),
          Positioned.fill(
            child: turn(CustomPaint(painter: _Band(edge - lean / 2, lean))),
          ),
        ],
      ),
    );
  }
}

/// One side of a slanted edge: the line from [a] + lean/2 at the top to
/// [a] - lean/2 at the foot (percent of the tile); [after] is the side the
/// light has not reached.
class _Slant extends CustomClipper<Path> {
  const _Slant(this.a, this.lean, {required this.after});
  final double a, lean;
  final bool after;

  @override
  Path getClip(Size size) {
    final k = size.width / 100;
    final far = after ? 200.0 : -100.0;
    return poly([
      Offset(far, -10) * k,
      Offset(a + lean * .6, -10) * k,
      Offset(a - lean * .6, 110) * k,
      Offset(far, 110) * k,
    ]);
  }

  @override
  bool shouldReclip(_Slant old) => old.a != a || old.lean != lean;
}

class _Band extends CustomPainter {
  const _Band(this.x, this.lean);
  final double x, lean;

  @override
  void paint(Canvas canvas, Size size) {
    Path band(double from, double to) => poly([
      Offset(x + from + lean * 1.1, -10),
      Offset(x + to + lean * 1.1, -10),
      Offset(x + to - lean * .1, 110),
      Offset(x + from - lean * .1, 110),
    ]);
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100)
      ..clipPath(oval(50, 50, 45, 50))
      ..drawPath(band(-13, 13), Paint()..color = tileLight.withAlpha(0xBF))
      ..drawPath(band(18, 24), Paint()..color = tileLight.withAlpha(0x66))
      ..restore();
  }

  @override
  bool shouldRepaint(_Band old) => old.x != x || old.lean != lean;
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
    void cut(double x, double y, List<Offset> Function() corners) {
      final pts = corners();
      ops.piece(x, y, () => t.fill(poly(pts), hole));
    }

    // a star of [points] points
    void star(
      double x,
      double y,
      double r, [
      int points = 8,
      double waist = .6,
    ]) {
      final at = _nudge(v, x, y, 1);
      final size = r * (1 + v() * .07), turn = v() * .14;
      final deep = waist + v() * .05;
      cut(at.dx, at.dy, () {
        final out = ngon(at.dx, at.dy, size, points * 2, turn);
        final inn = ngon(at.dx, at.dy, size * deep, points * 2, turn);
        return [for (var n = 0; n < points * 2; n++) n.isOdd ? inn[n] : out[n]];
      });
    }

    void hex(double x, double y, double r, [int n = 6, double turned = 0]) {
      final at = _nudge(v, x, y, .9);
      final size = r * (1 + v() * .1);
      final turn = turned + (n == 6 ? pi / 2 : 0.0) + v() * .13;
      cut(at.dx, at.dy, () => ngon(at.dx, at.dy, size, n, turn));
    }

    void round(double x, double y, double r) {
      final at = _nudge(v, x, y, .9);
      final size = r * (1 + v() * .1);
      ops.piece(at.dx, at.dy, () => t.circle(at.dx, at.dy, size, hole));
    }

    // the screen this mason set out
    final way = face.pick(4);
    const edges = [(50.0, 8.0), (92.0, 50.0), (8.0, 50.0), (50.0, 92.0)];
    if (face.g) {
      switch (way) {
        case 0:
          for (final (x, y, _, _) in _inset(14)) {
            star(x, y, 11);
          }
          for (final (x, y) in edges) {
            if (!(face.marked && y > 80)) hex(x, y, 6, 4);
          }
        case 1:
          // a flower of four in each corner
          for (final (x, y, _, _) in _inset(15)) {
            for (final p in ngon(x, y, 7, 4)) {
              round(p.dx, p.dy, 4.6);
            }
          }
          for (final (x, y) in edges) {
            if (!(face.marked && y > 80)) hex(x, y, 7, 4);
          }
        case 2:
          for (final (x, y, a, b) in _inset(14)) {
            hex(x, y, 11.5, 8, pi / 8);
            hex(x + a * 16, y - b * 3, 3.6, 4);
            hex(x - a * 3, y + b * 16, 3.6, 4);
          }
          for (final (x, y) in edges) {
            if (!(face.marked && y > 80)) hex(x, y, 6, 4, pi / 4);
          }
        default:
          for (final (x, y, _, _) in _inset(15)) {
            star(x, y, 13, 4, .34);
            for (final p in ngon(x, y, 10.5, 4, pi / 4)) {
              round(p.dx, p.dy, 2.4);
            }
          }
          for (final (x, y) in edges) {
            if (face.marked && y > 80) continue;
            final upright = x == 50;
            for (var k = -1; k <= 1; k++) {
              round(x + (upright ? k * 9 : 0), y + (upright ? 0 : k * 9), 3.2);
            }
          }
      }
    }
    if (face.y) {
      // round the edge: hexagons, diamonds, rounds or teeth
      void one(double x, double y, int k) {
        switch (way) {
          case 0:
            hex(x, y, 6.5);
          case 1:
            hex(x, y, 7.6, 4);
          case 2:
            round(x, y, k.isEven ? 6.4 : 3.6);
          default:
            final a = atan2(50 - y, 50 - x);
            hex(x, y, 7.4, 3, k.isEven ? a : a + pi);
        }
      }

      var k = 0;
      for (final x in [12.0, 31.0, 50.0, 69.0, 88.0]) {
        one(x, 10, k++);
      }
      for (final y in [30.0, 50.0, 70.0]) {
        one(90, y, k++);
        one(10, y, k++);
      }
      for (final x in [12.0, 31.0, 50.0, 69.0, 88.0]) {
        one(x, 90, k++);
      }
    }
    if (face.x) {
      final edge = mix(f, face.palette.faint, .7);
      for (final (x, y, a, b) in _inset(14)) {
        final at = _nudge(v, x, y, 1.4);
        final r = 6 + v() * .8;
        ops.piece(at.dx, at.dy, () {
          switch (way) {
            case 0:
              t.ring(at.dx, at.dy, r, edge, 2);
            case 1:
              t.line(poly(ngon(at.dx, at.dy, r * 1.3, 4)), edge, 2);
            case 2:
              // two slits across the corner
              for (var k = 0; k < 2; k++) {
                final d = 4.0 - k * 9;
                t.line(
                  _segment(
                    at + Offset(a * (r - d), -b * d),
                    at + Offset(-a * d, b * (r - d)),
                  ),
                  edge,
                  2.4,
                );
              }
            default:
              for (final p in ngon(at.dx, at.dy, r, 3, atan2(-b, -a))) {
                t.circle(p.dx, p.dy, 2.2, edge);
              }
          }
        });
      }
    }
    final spin = face.pick(2, 1) == 0 ? 1.0 : -1.0;
    ops.paint(
      t,
      (i, n) => _run(
        face,
        [Pose(s: 0, r: -90 * spin), Pose.rest],
        0,
        .8,
        i: i,
        n: n,
        step: .02,
      ),
      order: _round(face.pick(4, 2) * pi / 2 - pi, spin),
    );
    t.still(() {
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
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    _card(t, 1, 8);
    t.line(rrect(5, 5, 90, 90, 5), t.face.ink, 1.6);
    final v = _own(t.face);
    final way = t.face.pick(4);
    for (final (x, y, _, _) in _inset(15)) {
      final at = _nudge(v, x, y, 1);
      final size = 8 + v() * .7, turn = v() * .15;
      if (way == 1) {
        for (final p in ngon(at.dx, at.dy, 5, 4, turn)) {
          t.ring(p.dx, p.dy, 3.4, t.face.ink, 1.6);
        }
        continue;
      }
      final pts = switch (way) {
        0 => ngon(at.dx, at.dy, size, 6, pi / 2 + turn),
        2 => ngon(at.dx, at.dy, size, 8, pi / 8 + turn),
        _ => [
          for (final (k, p) in ngon(at.dx, at.dy, size + 1.5, 8, turn).indexed)
            k.isEven ? p : at + (p - at) * .45,
        ],
      };
      t.line(poly(pts), t.face.ink, 1.8);
    }
    t.ring(50, 50, 35, t.face.ink, 2);
  }
}

/// The scalloped edge of a printed block, [m] in, [n] scallops a side, [r]
/// deep.
String _scallop(double m, double r, [int n = 7]) {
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

/// An edge cut with pinking shears, [m] in, [n] teeth a side, [r] deep.
Path _pinked(double m, int n, double r) {
  final w = (100 - 2 * m) / n;
  return poly([
    for (var side = 0; side < 4; side++)
      for (var k = 0; k < n * 2; k++)
        () {
          final at = m + k * w / 2, out = k.isOdd ? m - r / 2 : m + r / 2;
          return switch (side) {
            0 => Offset(at, out),
            1 => Offset(100 - out, at),
            2 => Offset(100 - at, 100 - out),
            _ => Offset(out, 100 - at),
          };
        }(),
  ]);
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

  /// The edge of the carved block of a tile: scalloped, deep or fine, or
  /// pinked.
  static Path _block(TileFace f, double Function() v, double lean) {
    final path = switch (f.pick(4, 5)) {
      0 => svg(_scallop(8, 6)),
      1 => svg(_scallop(9, 8, 5)),
      2 => svg(_scallop(7, 4.5, 10)),
      _ => _pinked(7, 9, 5.5),
    };
    return path.transform(
      Pose(r: v() * lean).matrix(const Offset(50, 50)).storage,
    );
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final v = _own(face);
    // the block is never set down quite straight
    final shape = _block(face, v, 2.6);
    // the second colour, printed off to one side or another
    final toX = face.pick(2, 1) == 0 ? 1.0 : -1.0;
    final toY = face.pick(3, 2) == 0 ? -1.0 : 1.0;
    final off = Offset((3 + v() * 1.3) * toX, (3 + v() * 1.3) * toY);
    final ops = _Ops();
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
      (_, _) =>
          _run(face, [Pose(x: -4 * toX, y: -4 * toY, o: 0), Pose.rest], .4, .6),
    );
    t.still(() {
      // the motif cut into it
      final way = face.pick(4);
      final line = mix(f, i, .6), solid = mix(f, i, .75);
      if (face.g) {
        switch (way) {
          case 0:
            t.line(rrect(16, 16, 68, 68, 3), line, 2.4);
            for (final (x, y, _, _) in _inset(16)) {
              t.circle(x + v(), y + v(), 5 + v() * .6, solid);
            }
          case 1:
            // a diamond with a bud in each corner
            t.line(poly(ngon(50, 50, 40, 4, -pi / 2)), line, 2.4);
            for (final (x, y, a, b) in _inset(14)) {
              final petal =
                  'M$x ${y}q${a * 12} ${b * 1} ${a * 11} ${b * 11}'
                  'q${a * -10} ${b * 1} ${a * -11} ${b * -11}z';
              t.fill(svg(petal), solid);
              t.circle(x + a * 14 + v(), y + v(), 2.6, solid);
              t.circle(x + v(), y + b * 14 + v(), 2.6, solid);
            }
          case 2:
            // a ring of petals
            for (final (k, p) in ngon(50, 50, 39, 12, v() * .1).indexed) {
              final a = k * pi / 6;
              t.canvas
                ..save()
                ..translate(p.dx, p.dy)
                ..rotate(a);
              t.fill(oval(0, 0, 6, 3.4), solid);
              t.canvas.restore();
            }
            for (final (x, y, _, _) in _inset(13)) {
              t.ring(x + v(), y + v(), 4, line, 2.2);
            }
          default:
            // a double frame hatched at the corners
            t.line(rrect(14, 14, 72, 72, 3), line, 2);
            t.line(rrect(20, 20, 60, 60, 2), line, 1.4);
            for (final (x, y, a, b) in _inset(14)) {
              for (var k = 1; k <= 3; k++) {
                t.line(
                  _segment(Offset(x + a * k * 5, y), Offset(x, y + b * k * 5)),
                  solid,
                  2.2,
                );
              }
            }
        }
      }
      if (face.y) {
        final turn = v() * 14;
        Path turned(double r) => oval(
          50,
          50,
          r,
        ).transform(Pose(r: turn).matrix(const Offset(50, 50)).storage);
        switch (way) {
          case 0:
            t.line(turned(37), mix(f, i, .55), 4, dash: const [.1, 9.7]);
          case 1:
            for (final (x, y, a, b) in _inset(13)) {
              for (final p in [
                Offset(x, y),
                Offset(x + a * 11, y),
                Offset(x, y + b * 11),
              ]) {
                t.circle(p.dx + v(), p.dy + v(), 3.2, mix(f, i, .55));
              }
            }
          case 2:
            for (var k = 0; k < 16; k++) {
              final a = k * pi / 8 + turn / 90;
              final p = Offset(50 + 34 * cos(a), 50 + 34 * sin(a));
              final q = Offset(50 + 41 * cos(a), 50 + 41 * sin(a));
              t.line(_segment(p, q), mix(f, i, .55), 3);
            }
          default:
            t.line(
              rrect(15, 15, 70, 70, 4),
              mix(f, i, .55),
              4,
              dash: const [.1, 10],
            );
        }
      }
      // where the block did not ink
      final r = rnd((v().abs() * 1000000).floor() + 31);
      for (var n = 0; n < (face.x ? 22 : 26); n++) {
        final x = 10 + r() * 80, y = 10 + r() * 80;
        if (sqrt(pow(x - 50, 2) + pow(y - 50, 2)) > 33) {
          t.circle(x, y, .7 + r() * 1.5, face.palette.bg, opacity: .7);
        }
      }
      if (face.x) {
        // the little of the block that took ink on a grey cloth
        final edge = mix(f, face.palette.faint, .45);
        for (final (x, y, a, b) in _inset(16)) {
          switch (way) {
            case 0:
              break;
            case 1:
              t.circle(x + v(), y + v(), 3.6, edge);
            case 2:
              t.line(svg('M$x ${y + b * 9}V${y}H${x + a * 9}'), edge, 2.2);
            default:
              t.line(
                _segment(Offset(x + a * 7, y), Offset(x, y + b * 7)),
                edge,
                2.2,
              );
          }
        }
      }
      // the fringe at the foot of the cloth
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
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final v = _own(t.face);
    t.sheet(_block(t.face, v, 2));
    final dash = [5 + v(), 4 + v() * .7];
    t.line(
      switch (t.face.pick(4)) {
        0 => rrect(15, 15, 70, 70, 3),
        1 => poly(ngon(50, 50, 40, 4, -pi / 2)),
        2 => oval(50, 50, 38),
        _ => rrect(17, 17, 66, 66, 2),
      },
      t.face.ink,
      1.6,
      dash: dash,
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
    // the two inks slide into register, each from its own side
    final side = face.pick(2, 1) == 0 ? 1.0 : -1.0;
    final first = _run(
      face,
      [Pose(x: 14 * side, y: 5, o: 0), Pose.rest],
      .1,
      .9,
    );
    final second = _run(face, [Pose(x: -14 * side, o: 0), Pose.rest], 0, .9);
    final v = _own(face);
    // the second ink, off register towards one corner or another
    final toX = side, toY = face.pick(2, 2) == 0 ? 1.0 : -1.0;
    final under = Offset((5 + v() * 1.8) * toX, (5 + v() * 1.8) * toY);
    final ringAt = Offset(
      50 + (2.5 + v() * 1.6) * toX,
      50 + (1.5 + v() * 1.6) * toY,
    );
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
    t.still(() => t.rect(0, 0, 100, 100, 4, f));
    final d = face.x ? mix(f, face.palette.faint, .6) : mix(f, i, .5);
    // the screen: square on, on the slant, or in lines
    final way = face.pick(4);
    final slant = const [0.0, pi / 4, pi / 9, -pi / 9][way];
    final spread = face.pick(3, 3);
    // how much ink there is at a point
    double ink(double x, double y) {
      final h = sqrt(pow(x - 50, 2) + pow(y - 50, 2));
      if (h < 33) return 0;
      if (face.marked && y > 72 && x > 24 && x < 76) return 0;
      // across the card towards one corner
      final across = toX * (x - 50), down = toY * (y - 50);
      if (face.g) {
        return switch (spread) {
          0 => max(0.0, (h - 36) / 32),
          1 => max(0.0, (down + 6) / 46),
          _ => max(0.0, (across + down) / 62) + max(0.0, (h - 44) / 40),
        };
      }
      if (face.y) {
        return switch (spread) {
          0 =>
            max(0.0, (across + down - 18) / 62) +
                max(0.0, (-across - down - 18) / 62),
          1 => max(0.0, (across.abs() - 24) / 24),
          _ => max(0.0, (down.abs() - 24) / 24),
        };
      }
      return 0;
    }

    t.piece(50, 50, second, () {
      final cs = cos(slant), sn = sin(slant);
      for (var r = -10; r <= 10; r++) {
        for (var c = -10; c <= 10; c++) {
          final u = c * 8.0 + (r % 2) * 4, w = r * 8.0;
          final x = 50 + u * cs - w * sn + screen.dx;
          final y = 50 + u * sn + w * cs + screen.dy;
          if (x < 2 || x > 97 || y < 2 || y > 97) continue;
          // how much ink this dot of the screen took
          final took = .85 + dots() * .3;
          var k = ink(x, y);
          if (face.x) {
            k = r % 3 == 0 && c % 3 == 0 && u * u + w * w > 1156 ? .4 : 0;
            if (face.marked && y > 72 && x > 24 && x < 76) k = 0;
          }
          if (k > .08) t.circle(x, y, min(4.4, k * 4.6) * took, d);
        }
      }
    });
    if (!face.x) {
      t.piece(ringAt.dx, ringAt.dy, first, () {
        final c = away(f, i, .5);
        switch (face.pick(3, 4)) {
          case 0:
            t.ring(ringAt.dx, ringAt.dy, 38, c, 2.6);
          case 1:
            t.ring(ringAt.dx, ringAt.dy, 40, c, 1.8);
            t.ring(ringAt.dx, ringAt.dy, 35, c, 1.8);
          default:
            t.line(rrect(ringAt.dx - 37, ringAt.dy - 37, 74, 74, 20), c, 2.6);
        }
      });
    }
    t.still(() {
      final marks = face.pick(3, 5);
      _register(t, 11 + v(), (marks == 1 ? 89 : 11) + v(), _c(face));
      _register(t, 89 + v(), (marks == 2 ? 89 : 11) + v(), _c(face));
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final ink = t.face.ink;
    _card(t, 1, 4);
    final v = _own(t.face);
    final marks = t.face.pick(3, 5);
    _register(t, 11 + v(), (marks == 1 ? 89 : 11) + v(), ink);
    _register(t, 89 + v(), (marks == 2 ? 89 : 11) + v(), ink);
    // the printer's test strip, at the foot, the head or a side
    final way = t.face.pick(3, 3);
    t.canvas.save();
    t.canvas.translate(50, 50);
    t.canvas.rotate(way == 0 ? 0 : (way == 1 ? pi : pi / 2));
    t.canvas.translate(-50, -50);
    for (var j = 2; j < 8; j++) {
      final r = (j.isOdd ? 1.6 : 2.4) * (1 + v() * .22);
      t.circle(10 + j * 8.9, 90 + v() * .6, r, ink);
      if (j < 7) t.circle(14.5 + j * 8.9, 83 + v() * .6, 1 + v() * .25, ink);
    }
    t.canvas.restore();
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

  /// The die: 0 and 1 a round one, 2 a cushion, 3 eight sided.
  static Path _die(int way, Offset at, double r, [double turn = 0]) =>
      switch (way) {
        2 => rrect(at.dx - r * .9, at.dy - r * .9, r * 1.8, r * 1.8, r * .5),
        3 => poly(ngon(at.dx, at.dy, r * 1.04, 8, pi / 8 + turn)),
        _ => oval(at.dx, at.dy, r),
      };

  /// The wax that ran past the pour, at angle [a].
  static void _drip(TileCanvas t, double a, double size, Color c) {
    final at = Offset(50 + 41 * cos(a), 50 + 41 * sin(a));
    final end = Offset(50 + 49 * cos(a), 50 + 49 * sin(a));
    t.line(_segment(at, end), c, size * 1.5);
    t.circle(end.dx, end.dy, size, c);
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f, i = face.i;
    final ops = _Ops();
    final v = _own(face);
    Path? poured;
    // the die is pressed a little off the middle of the wax
    final die = _nudge(v, 50, 50, 1.6);
    final way = face.pick(4);
    final turn = v() * .12;
    void ring(double r, Color c, double w, [List<double>? dash]) => ops.piece(
      die.dx,
      die.dy,
      () => t.line(_die(way, die, r, turn), c, w, dash: dash),
    );
    final trim = face.pick(3, 1);
    final drip = face.pick(8, 2) * pi / 4 + .3;
    final drips = face.pick(3, 3);
    if (face.x) {
      final round = _blob(_pour(face), 44, .08);
      ops.still(() {
        t.fill(round, f);
        if (drips == 0) _drip(t, drip, 4, f);
      });
      ring(36, away(f, i, .3), 4, trim == 1 ? const [9.0, 6.0] : null);
      if (trim == 2) ring(31, away(f, i, .3), 1.6);
    } else {
      final blob = face.g
          ? _blob(_pour(face), 46, .16)
          : _blob(_pour(face), 46, .22);
      poured = blob;
      ops.still(() {
        t.fill(blob.shift(const Offset(1.5, 2.5)), shade(f, .28));
        t.fill(blob, f);
        for (var k = 0; k < drips; k++) {
          _drip(t, drip + k * 2.4, 4.6 - k, f);
        }
      });
      ring(39, away(f, i, .3), 3.5);
      ring(36, mix(f, i, .3), 1.6);
      final dot = away(f, i, .4);
      if (face.g) {
        // what is cut round the die
        final n = const [16, 24, 12, 20][trim == 2 ? 3 : way];
        for (final (k, p) in ngon(die.dx, die.dy, 43, n, v() * .2).indexed) {
          ops.piece(p.dx, p.dy, () {
            switch (trim) {
              case 0:
                t.circle(p.dx, p.dy, 2.4, dot);
              case 1:
                final a = atan2(p.dy - die.dy, p.dx - die.dx);
                final d = Offset.fromDirection(a, 3.4);
                t.line(_segment(p - d, p + d), dot, 2.2);
              default:
                final a = atan2(p.dy - die.dy, p.dx - die.dx);
                t.canvas
                  ..save()
                  ..translate(p.dx, p.dy)
                  ..rotate(a + pi / 2 + (k.isEven ? .5 : -.5));
                t.fill(oval(0, 0, 4.6, 2.1), dot);
                t.canvas.restore();
            }
          });
        }
      } else if (trim == 1) {
        for (final p in ngon(die.dx, die.dy, 43, 4, v() * .2 + pi / 4)) {
          ops.piece(p.dx, p.dy, () => t.circle(p.dx, p.dy, 3, dot));
        }
      } else if (trim == 2) {
        ring(43, dot, 2.2, const [4.0, 7.0]);
      }
    }
    ops.paint(t, (_, _) => _run(face, _appear, .3, .6));
    t.still(() {
      final shine = Offset(v() * 1.8, v() * 1.8);
      final lit_ = face.pick(3, 4);
      if (face.x) {
        _gleam(
          t,
          lit_ == 1 ? 'M60 12Q76 17 83 33' : 'M17 33Q24 17 40 12',
          4,
          .85,
          shine,
        );
      } else {
        _gleam(
          t,
          switch (lit_) {
            0 => 'M14 38Q18 17 40 11',
            1 => 'M60 11Q82 17 86 38',
            _ => 'M14 56Q10 24 34 13',
          },
          5,
          .85,
          shine,
        );
        _under(t, lit_ == 1 ? 'M18 68Q30 87 51 89' : 'M82 68Q70 87 49 89', 4.5);
        // the spatter off the spoon, and a crack where the wax cooled
        final a = face.pick(6, 5) * pi / 3 - .85 + v() * .22;
        t.circle(50 + 46 * cos(a), 50 + 46 * sin(a), 2.8 + v() * .7, f);
        final b = a + .2 + v() * .07;
        t.circle(50 + 45 * cos(b), 50 + 45 * sin(b), 1.6 + v() * .5, f);
        final at = pi * (.55 + v() * .45) + face.pick(2, 6) * pi;
        t.clip(poured!, () => _crack(t, at, v));
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final v = _own(t.face);
    t.sheet(_blob(_pour(t.face), 47, .13));
    final die = Offset(50 + v() * 1.4, 50 + v() * 1.4);
    final way = t.face.pick(4);
    t.line(_die(way, die, 37), t.face.ink, 2.6);
    if (t.face.pick(3, 1) == 2) {
      t.line(_die(way, die, 32), t.face.ink, 1.4, dash: const [4.0, 6.0]);
    }
    _sheen(
      t,
      t.face.pick(3, 4) == 1 ? 'M60 13Q78 20 83 36' : 'M17 36Q22 20 40 13',
      3.5,
      Offset(v(), v()),
    );
  }
}

/// A four-pointed gleam of light at [at].
void _twinkle(TileCanvas t, Offset at, double r, Color c) => t.fill(
  poly([
    for (var k = 0; k < 8; k++)
      at + Offset.fromDirection(k * pi / 4 - pi / 2, k.isEven ? r : r * .24),
  ]),
  c,
  raw: true,
  shine: true,
);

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

  /// The rough stone of a grey tile, one of three breaks.
  static const _breaks = [
    [
      (22.0, 9.0), (68.0, 5.0), (93.0, 29.0), (95.0, 68.0), //
      (73.0, 93.0), (29.0, 95.0), (6.0, 70.0), (8.0, 32.0),
    ],
    [
      (35.0, 5.0), (81.0, 12.0), (95.0, 46.0), (84.0, 82.0), //
      (52.0, 96.0), (14.0, 85.0), (5.0, 49.0), (13.0, 19.0),
    ],
    [
      (12.0, 14.0), (54.0, 4.0), (90.0, 16.0), (92.0, 56.0), //
      (90.0, 90.0), (43.0, 92.0), (9.0, 88.0), (5.0, 45.0),
    ],
  ];

  /// How the stone was cut: its outline and the table on top of it.
  static (List<Offset>, List<Offset>) _cut(TileFace f, Mark? mark) {
    final way = f.pick(3);
    if (mark == Mark.present) {
      return switch (way) {
        0 => (ngon(50, 50, 54, 6), ngon(50, 50, 41, 6)),
        // the same hexagon with a star-cut crown
        1 => (ngon(50, 50, 54, 6), ngon(50, 50, 40, 6, pi / 6)),
        _ => (ngon(50, 50, 54, 6), ngon(50, 50, 45, 6)),
      };
    }
    return switch (way) {
      0 => (_oct(1, 22), _oct(14, 16)),
      // a cushion, its corners well taken off
      1 => (_oct(1, 30), _oct(15, 20)),
      // a step cut
      _ => (_oct(1, 17), _oct(19, 10)),
    };
  }

  @override
  void paint(TileCanvas t) {
    final face = t.face, f = face.f;
    final v = _own(face);
    // the table is never cut dead centre
    final skew = Offset(v() * 3, v() * 3);
    // and the light falls on each from where it stands
    final from = face.pick(3, 1);
    final light = switch (from) {
      0 => const Offset(1, 1),
      1 => const Offset(-1, 1),
      _ => const Offset(0, 1.3),
    };
    final way = face.pick(3);
    // the facets flash one after another
    void gem(List<Offset> out, List<Offset> table) {
      final inn = [for (final p in table) p + skew];
      final n = out.length;
      final crown = way == 1 && face.y;
      final facets = <List<Offset>>[
        for (var j = 0; j < n; j++)
          if (crown) ...[
            [out[j], out[(j + 1) % n], inn[j]],
            [inn[j], out[(j + 1) % n], inn[(j + 1) % n]],
          ] else if (way == 2) ...[
            // two steps down each side
            for (final (a, b) in const [(0.0, .5), (.5, 1.0)])
              [
                Offset.lerp(out[j], inn[j], a)!,
                Offset.lerp(out[(j + 1) % n], inn[(j + 1) % n], a)!,
                Offset.lerp(out[(j + 1) % n], inn[(j + 1) % n], b)!,
                Offset.lerp(out[j], inn[j], b)!,
              ],
          ] else
            [out[j], out[(j + 1) % n], inn[(j + 1) % n], inn[j]],
      ];
      for (final (j, corners) in facets.indexed) {
        final facet = poly(corners);
        var mid = Offset.zero;
        for (final p in corners) {
          mid += p / corners.length.toDouble();
        }
        final d = mid - const Offset(50, 50);
        final l =
            -(d.dx * light.dx + d.dy * light.dy) / (d.distance * 1.1 + .01) +
            v() * .22 +
            (way == 2 && j.isOdd ? .35 : 0);
        final flash = face.after >= 1
            ? 1.0
            : 1.9 -
                  .9 *
                      Curves.easeOut.transform(
                        face.part(
                          0,
                          .6,
                          i: j * n ~/ facets.length,
                          n: n,
                          step: .05,
                        ),
                      );
        final tone = l > 0
            ? lit(f, min(.5, l * .42))
            : shade(f, min(.4, -l * .32));
        t.fill(facet, _bright(tone, flash));
        t.line(facet, _bright(shade(f, .2), flash), .8);
      }
      t.still(() {
        t.fill(poly(inn), f);
        final k = from == 1 ? 1 : (from == 2 ? inn.length ~/ 6 : 0);
        final m = inn.length;
        t.line(
          Path()..addPolygon([
            inn[(k + m - 1) % m],
            inn[k],
            inn[(k + 1) % m],
          ], false),
          lit(f, .55),
          1.6,
        );
      });
    }

    if (face.g || face.y) {
      final (out, table) = _cut(face, face.mark);
      gem(out, table);
    }
    t.still(() {
      if (face.x) {
        // a rough stone, each broken its own way
        final p = [
          for (final (x, y) in _breaks[face.pick(3, 2)]) _nudge(v, x, y, 3.5),
        ];
        t.fill(poly(p), f);
        final crack = mix(f, face.palette.faint, .6);
        final flaws = face.pick(3, 3);
        for (final (a, b, c) in [
          (1, 2, 0),
          (5, 6, 1),
          if (flaws == 2) (3, 4, 2),
        ]) {
          if (flaws == 1 && c == 1) continue;
          final q = (p[a] + p[b]) / 2;
          final inward = q + (const Offset(50, 50) - q) * (.22 + v() * .05);
          t.line(Path()..addPolygon([p[a], inward, p[b]], false), crack, 1.5);
        }
        final top = (p[0] + p[1]) / 2;
        t.line(
          _segment(
            top + Offset(-16 + v() * 4, 6),
            top + Offset(16 + v() * 4, 5),
          ),
          lit(f, face.palette.dark ? .12 : .6),
          2.5,
          opacity: .5,
          shine: true,
        );
      } else {
        final lx = from == 1;
        _gleam(
          t,
          face.g
              ? (lx ? 'M81 33V24L72 17' : 'M19 33V24L28 17')
              : (lx ? 'M87 40L76 20' : 'M13 40L24 20'),
          3.5,
          1,
          Offset(v() * 1.3, v() * 1.3),
        );
        // how it sparkles
        switch (face.pick(3, 4)) {
          case 0:
            for (final (x, y, _, _) in _inset(20)) {
              final at = _nudge(v, x, y, .9) + skew / 2;
              final r = 3.2 + v() * .6;
              t.circle(at.dx, at.dy, r, lit(f, .5), raw: true);
              t.ring(at.dx, at.dy, r, shade(f, .3), 1);
            }
          case 1:
            _twinkle(t, Offset(lx ? 22 : 78, 21) + skew, 11 + v(), lit(f, .7));
            _twinkle(t, Offset(lx ? 80 : 20, 76) + skew, 5.5 + v(), lit(f, .7));
          default:
            _twinkle(t, Offset(lx ? 76 : 24, 22) + skew, 8 + v(), lit(f, .7));
            for (final p in [
              Offset(lx ? 22 : 78, 74),
              Offset(lx ? 30 : 70, 83),
              Offset(lx ? 80 : 20, 24),
            ]) {
              t.circle(p.dx + v(), p.dy + v(), 2.4, lit(f, .6), raw: true);
            }
        }
      }
    });
  }

  @override
  void paintBlank(TileCanvas t) {
    final way = t.face.pick(3);
    final o = switch (way) {
      0 => _oct(1.5, 21),
      1 => _oct(1.5, 29),
      _ => _oct(1.5, 17),
    };
    final n = switch (way) {
      0 => _oct(14, 16),
      1 => _oct(15, 20),
      _ => _oct(19, 10),
    };
    t.sheet(poly(o));
    t.line(poly(n), t.face.ink, 1.6);
    for (var j = 0; j < 8; j++) {
      t.line(_segment(o[j], n[j]), t.face.ink, 1.6);
    }
    if (way == 2) {
      t.line(
        poly([for (var j = 0; j < 8; j++) Offset.lerp(o[j], n[j], .5)!]),
        t.face.ink,
        1.2,
      );
    }
    _sheen(
      t,
      t.face.pick(3, 1) == 1 ? 'M81 33V24L72 17' : 'M19 33V24L28 17',
      3,
    );
  }

  /// A glint crosses the stone, over the letter too, once the colour is on,
  /// from the side its light comes from.
  @override
  Widget change(TileChange c) {
    if (c.t < .5) return c.face(c.from);
    if (c.removing) return c.face(c.to);
    final flip = c.to.pick(3, 1) == 1;
    return SizedBox.square(
      dimension: c.to.size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          c.face(c.to),
          Positioned.fill(
            child: Transform.flip(
              flipX: flip,
              child: CustomPaint(
                painter: _Glint(140 * span(c.to.after, .05, 1)),
              ),
            ),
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
