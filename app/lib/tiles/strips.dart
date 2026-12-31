/// The squished tile of every style and texture: a strip as wide as the tile
/// and [MarkTile.squishedHeight] high.
///
/// A full tile does not survive being pressed flat, so each design is drawn
/// again for the strip, by the same four rules, because a strip is read first
/// and looked at second:
///
///  * the outline and the two ends carry the design;
///  * the middle, where the letter is, is the tile's plain colour;
///  * the material lies over it at a weaker strength than on a tile;
///  * a strip with no room beside its letter keeps only outline and material.
///
/// Everything here is in logical pixels, not in the box of 100 of the tiles.
library;

import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app_log.dart';
import '../tonal.dart' show tileFoilDark, tileFoilLight;
import '../ui.dart' show MarkTile;
import 'draw.dart';
import 'face.dart';
import 'look.dart';
import 'textures.dart';

/// The width kept clear for the letter (a bold w of 13 px).
const stripLetterRoom = 14.0;

/// The canvas of a strip: a [TileCanvas] in pixels, with the materials at the
/// scale they have on the full tile.
class StripCanvas extends TileCanvas {
  StripCanvas(
    super.canvas,
    super.face, {
    required this.w,
    required this.h,
    super.material,
    this.left = true,
    this.right = true,
  });

  final double w, h;

  /// Whether the left and the right end are free for the design: the colour
  /// vision mark sits at the left, a hint's bulb at the right.
  final bool left, right;

  /// The room beside the letter, each side.
  double get room => (w - stripLetterRoom) / 2;

  /// The random numbers of this tile, -1 to 1.
  late final double Function() own = () {
    final r = rnd((face.seed + 1) * 2654435761 % 2147483647);
    r();
    r();
    return () => r() * 2 - 1;
  }();

  Color get f => face.f;
  Color get i => face.i;

  /// The ink of the ends, their light and their shade.
  Color ink([double t = .5]) =>
      face.x ? mix(f, face.palette.faint, min(1, t + .15)) : mix(f, i, t);
  Color get hi => lit(f, face.x && face.palette.dark ? .16 : .5);
  Color get lo => shade(f, face.x && !face.palette.dark ? .2 : .32);
  Color get bg => face.palette.bg;

  @override
  void over(Path path, String m, int side, double opacity) {
    // the image is cut to the box of 100 units, which is the tile's side
    final k = w / 100;
    canvas.save();
    canvas.scale(k);
    super.over(
      path.transform(Matrix4.diagonal3Values(1 / k, 1 / k, 1).storage),
      m,
      side,
      opacity * .7,
    );
    canvas.restore();
  }

  /// Draws [body] at each free end, x running inwards from the edge and y down,
  /// when there are [need] pixels beside the letter.
  void ends(double need, void Function(bool right) body) {
    if (room < need) return;
    if (left) body(false);
    if (right) {
      canvas.save();
      canvas.translate(w, 0);
      canvas.scale(-1, 1);
      body(true);
      canvas.restore();
    }
  }
}

/// How one design is drawn on a strip.
class StripDesign {
  const StripDesign(
    this.shape, {
    this.under,
    this.ends,
    this.lip = false,
    this.fill = true,
    this.low = false,
  });

  /// The outline, coloured or not.
  final Path Function(StripCanvas t) shape;

  /// Drawn before the body, outside of it.
  final void Function(StripCanvas t, Path shape)? under;

  /// The design on the body, clipped to it.
  final void Function(StripCanvas t)? ends;

  /// Whether the body stands on a darker lip, as the plump tiles do.
  final bool lip;

  /// Whether something else than a lip runs along the foot of the strip.
  final bool low;

  /// How far the letter goes up, so its tail stays on the body.
  double get lift => lip || low ? .75 : 0;

  /// Whether the body is filled with the tile's colour ([ends] does it if not).
  final bool fill;
}

Path _bar(StripCanvas t, double r) => rrect(0, 0, t.w, t.h, min(r, t.h / 2));

Path _seg(double a, double b, double c, double d) => Path()
  ..moveTo(a, b)
  ..lineTo(c, d);

/// A bar whose two ends are drawn by [end]: the points from the top corner to
/// the foot of the left end, x running inwards.
Path _ended(StripCanvas t, List<Offset> end) =>
    poly([...end, for (final p in end.reversed) Offset(t.w - p.dx, p.dy)]);

/// How far a shaped end may reach in: never under the letter.
double _reach(StripCanvas t, double most) => max(1.5, min(most, t.room - .5));

final stripDesigns = <int, StripDesign>{
  // 1 bandhani: knots tied at both ends
  1: StripDesign(
    (t) => _bar(t, 4),
    ends: (t) {
      final d = t.ink(t.face.x ? .5 : .55);
      t.ends(5, (_) {
        final cols = t.room >= 14 ? 3 : (t.room >= 9 ? 2 : 1);
        for (var c = 0; c < cols; c++) {
          for (var r = 0; r < (c.isEven ? 3 : 2); r++) {
            final y = t.h * (c.isEven ? .2 + r * .3 : .35 + r * .3);
            t.circle(3 + c * 4.2, y, 1.35, d, raw: true);
            t.circle(3 + c * 4.2, y, .5, t.f, raw: true);
          }
        }
      });
    },
  ),
  // 2 kantha stitch: a running stitch round the ends
  2: StripDesign(
    (t) => _bar(t, 6),
    ends: (t) => t.ends(4, (_) {
      final to = t.room - 1;
      t.line(
        Path()
          ..moveTo(to, 2.4)
          ..lineTo(5.5, 2.4)
          ..quadraticBezierTo(2.4, 2.4, 2.4, 5.5)
          ..lineTo(2.4, t.h - 5.5)
          ..quadraticBezierTo(2.4, t.h - 2.4, 5.5, t.h - 2.4)
          ..lineTo(to, t.h - 2.4),
        t.ink(.7),
        1.1,
        dash: const [2.1, 2.3],
      );
    }),
  ),
  // 3 athangudi: the quarter rounds of the tile's corners
  3: StripDesign(
    (t) => _bar(t, 2),
    ends: (t) {
      final r = min(6.4, t.room - 1);
      t.ends(4, (right) {
        for (final top in [true, false]) {
          if (t.face.y && top == right) continue;
          if (t.face.x) continue;
          final y = top ? 0.0 : t.h;
          t.fill(oval(0, y, r), away(t.f, t.i, .3), raw: true);
          t.ring(0, y, r * .72, t.ink(.6), 1);
          t.fill(oval(0, y, r * .36), t.ink(.6), raw: true);
        }
      });
      t.line(rrect(.5, .5, t.w - 1, t.h - 1, 1.6), t.lo, 1);
      if (t.face.x) {
        t.ends(
          4,
          (_) => t.line(
            Path()
              ..moveTo(t.room - 1, 2.6)
              ..lineTo(2.6, 2.6)
              ..lineTo(2.6, t.h - 2.6)
              ..lineTo(t.room - 1, t.h - 2.6),
            t.ink(.4),
            .8,
          ),
        );
      }
    },
  ),
  // 4 kolam: a loop drawn round a dot
  4: StripDesign(
    (t) => _bar(t, 8),
    ends: (t) => t.ends(6, (_) {
      final x = min(6.2, t.room / 2 + .8), c = t.ink(.75);
      t.circle(x, t.h / 2, 1.15, c);
      if (t.face.x) return;
      t.line(
        Path()
          ..moveTo(t.room - 2, 3)
          ..cubicTo(x, 1, 2, 3, 2, t.h / 2)
          ..cubicTo(2, t.h - 3, x, t.h - 1, t.room - 2, t.h - 3),
        c,
        1.1,
      );
    }),
  ),
  // 5 shisha: a mirror in its stitched rim
  5: StripDesign(
    (t) => _bar(t, 8),
    ends: (t) {
      final m = min(4.2, t.room - 1);
      t.ends(4, (_) {
        final n = t.face.x ? 3 : 5;
        for (var k = 0; k < n; k++) {
          final a = pi - (k - (n - 1) / 2) * (t.face.x ? .75 : .5);
          final c = Offset(t.h / 2, t.h / 2);
          final p = c + Offset.fromDirection(a, t.h / 2 - .8);
          final q = c + Offset.fromDirection(a, t.h / 2 - m + 1);
          t.line(_seg(p.dx, p.dy, q.dx, q.dy), t.ink(.65), 1.1);
        }
        t.line(
          Path()
            ..moveTo(t.room, 2)
            ..cubicTo(m + 1, 2, m, 4, m, t.h / 2)
            ..cubicTo(m, t.h - 4, m + 1, t.h - 2, t.room, t.h - 2),
          t.ink(.45),
          1,
        );
      });
      if (t.left && t.room >= 9) {
        t.line(_seg(m + 2.2, 7.5, m + 4, 4.4), t.hi, 1.3, shine: true);
      }
    },
  ),
  // 6 jali screen: cut right through at the ends
  6: StripDesign(
    (t) => _bar(t, 2.5),
    ends: (t) {
      t.ends(5, (_) {
        void hole(double x, double y, double r, int n, [double turn = 0]) =>
            t.face.x
            ? t.line(poly(ngon(x, y, r - .3, n, turn)), t.ink(.55), .9)
            : t.fill(poly(ngon(x, y, r, n, turn)), t.bg, raw: true);
        if (t.face.g) {
          hole(4.4, t.h / 2, 2.9, 8, pi / 8);
          if (t.room >= 11) {
            hole(9.4, 3.9, 1.6, 4);
            hole(9.4, t.h - 3.9, 1.6, 4);
          }
        } else {
          hole(3.8, 4, 2, 6, pi / 6);
          hole(3.8, t.h - 4, 2, 6, pi / 6);
          if (t.room >= 11) hole(8.4, t.h / 2, 2, 6, pi / 6);
        }
      });
      t.line(rrect(.5, .5, t.w - 1, t.h - 1, 2), t.lo, 1);
    },
  ),
  // 7 block print: the scalloped edge of the block, the pink a little off
  7: StripDesign(
    (t) => _scalloped(t),
    low: true,
    under: (t, shape) {
      if (!t.face.x) {
        t.line(shape.shift(const Offset(1, 1)), t.face.palette.pk, 1);
      }
    },
    ends: (t) => t.ends(7, (_) {
      final x = min(5.5, t.room - 3);
      if (t.face.x) {
        t.circle(x, t.h / 2, 1, t.ink(.5));
      } else {
        for (final p in ngon(x, t.h / 2, 2.1, 4)) {
          t.circle(p.dx, p.dy, .95, t.ink(.65));
        }
      }
    }),
  ),
  // 8 riso halftone: dots that thin out towards the letter
  8: StripDesign(
    (t) => rrect(0, 0, t.w - 1.5, t.h - 1.5, 1),
    low: true,
    under: (t, shape) {
      if (!t.face.x) {
        t.fill(
          shape.shift(const Offset(1.5, 1.5)),
          t.face.palette.pk,
          raw: true,
        );
      }
    },
    ends: (t) {
      final d = t.ink(.5);
      t.ends(4, (_) {
        for (var c = 0; c * 2.7 < t.room - 1; c++) {
          final r = 1.45 * (1 - c * 2.7 / t.room) + .15;
          for (var y = c.isEven ? 1.6 : 3.1; y < t.h - 1; y += 3) {
            t.circle(1.5 + c * 2.7, y, t.face.x ? r * .7 : r, d, raw: true);
          }
        }
      });
    },
  ),
  // 9 wax seal: poured, with a ring pressed in
  9: StripDesign(
    (t) => _poured(t),
    lip: true,
    ends: (t) {
      t.ends(5, (right) {
        t.line(
          Path()
            ..moveTo(t.room, 3)
            ..lineTo(7, 3)
            ..arcToPoint(
              Offset(7, t.h - 4),
              radius: Radius.circular((t.h - 7) / 2),
              clockwise: false,
            )
            ..lineTo(t.room, t.h - 4),
          away(t.f, t.i, .3),
          1.2,
        );
        if (!right) {
          t.line(
            Path()
              ..moveTo(1.7, 6.4)
              ..quadraticBezierTo(2, 2.6, 5.6, 1.7),
            t.hi,
            1.2,
            shine: true,
          );
        }
      });
    },
  ),
  // 10 cut gems: facets round the table
  10: StripDesign(
    (t) {
      final c = _reach(t, t.face.y ? 6.5 : 4.5);
      return t.face.y
          ? _ended(t, [Offset(c, 0), Offset(0, t.h / 2), Offset(c, t.h)])
          : _ended(t, [
              Offset(c, 0),
              Offset(0, c),
              Offset(0, t.h - c),
              Offset(c, t.h),
            ]);
    },
    ends: (t) {
      final c = _reach(t, t.face.y ? 6.5 : 4.5), h = t.h;
      final k = min(4.0, max(0.0, t.room - c));
      // the light comes from the top left
      t.fill(
        poly([
          Offset(c, 0),
          Offset(t.w - c, 0),
          Offset(t.w - c - k, 2),
          Offset(c + k, 2),
        ]),
        lit(t.f, t.face.x && t.face.palette.dark ? .1 : .4),
        raw: true,
      );
      t.fill(
        poly([
          Offset(c, h),
          Offset(t.w - c, h),
          Offset(t.w - c - k, h - 2),
          Offset(c + k, h - 2),
        ]),
        shade(t.f, .26),
        raw: true,
      );
      t.ends(4, (right) {
        final a = right ? shade(t.f, .16) : lit(t.f, .3);
        final b = right ? shade(t.f, .3) : lit(t.f, .12);
        final mid = h / 2;
        t.fill(
          poly([
            Offset(0, mid),
            Offset(0, t.face.y ? mid : c),
            Offset(c, 0),
            Offset(c + k, 2),
            Offset(k + 1, mid),
          ]),
          a,
          raw: true,
        );
        t.fill(
          poly([
            Offset(0, mid),
            Offset(0, t.face.y ? mid : h - c),
            Offset(c, h),
            Offset(c + k, h - 2),
            Offset(k + 1, mid),
          ]),
          b,
          raw: true,
        );
        t.line(
          Path()
            ..moveTo(c + k, 2)
            ..lineTo(k + 1, mid)
            ..lineTo(c + k, h - 2),
          shade(t.f, .22),
          .7,
        );
      });
    },
  ),
  // 11 origami: the corners folded in
  11: StripDesign(
    (t) => _bar(t, 1),
    ends: (t) => t.ends(5, (right) {
      final d = min(9.0, t.room), h = t.h;
      final c = t.face.x ? t.ink(.4) : t.lo;
      t.fill(
        poly([Offset.zero, Offset(d, 0), Offset(0, h / 2)]),
        lit(t.f, t.face.x && t.face.palette.dark ? .08 : .3),
        raw: true,
      );
      t.fill(
        poly([Offset(0, h), Offset(d, h), Offset(0, h / 2)]),
        shade(t.f, .14),
        raw: true,
      );
      t.line(
        Path()
          ..moveTo(d, 0)
          ..lineTo(0, h / 2)
          ..lineTo(d, h),
        c,
        .9,
      );
      if (t.face.y && right) {
        // the dog ear of a misplaced letter
        t.fill(
          poly([Offset.zero, const Offset(6, 0), const Offset(0, 6)]),
          t.bg,
          raw: true,
        );
        t.fill(
          poly(const [Offset(6, 0), Offset(0, 6), Offset(5, 5)]),
          lit(t.f, .5),
          raw: true,
        );
      }
    }),
  ),
  // 12 split flap: two halves and their hinges
  12: StripDesign(
    (t) => _bar(t, 3),
    ends: (t) {
      t.fill(rrect(0, 0, t.w, t.h / 2), away(t.f, t.i, .12), raw: true);
      t.ends(3, (right) {
        t.rect(0, t.h / 2 - .5, max(2, t.room - 2.5), 1, 0, t.bg, raw: true);
        t.rect(0, t.h / 2 - 2.5, 1.8, 5, .6, t.face.palette.faint, raw: true);
        if (t.room >= 6 && (t.face.g || (t.face.y && right))) {
          t.circle(5, 3.7, 1.2, t.i, raw: true);
        }
      });
    },
  ),
  // 13 scratch card: foil left at the ends
  13: StripDesign(
    (t) => _bar(t, 3.5),
    ends: (t) {
      final foil = t.face.palette.dark ? tileFoilDark : tileFoilLight;
      final v = t.own;
      t.ends(4, (_) {
        final e = min(6.0, t.room * .55);
        final edge = [
          for (var k = 0; k <= 5; k++)
            Offset(e * (k.isEven ? .55 : 1) + v() * .9, t.h * k / 5),
        ];
        t.fill(
          poly([Offset.zero, ...edge, Offset(0, t.h)]),
          foil,
          mat: 'brushed',
          grainAt: .26,
        );
        // what the coin left behind
        for (var k = 0; k < 2; k++) {
          final y = t.h * (.3 + k * .42) + v();
          t.line(_seg(e + 1, y, e + 2.6 + v(), y - 1.2), foil, .9);
        }
      });
    },
  ),
  // 14 chatai weave: the mat at the ends, the strips crossing
  14: StripDesign(
    (t) => _bar(t, 2),
    ends: (t) {
      t.ends(5, (_) {
        final deep = shade(t.f, .38);
        final cols = max(1, ((t.room - 1) / 5).floor().clamp(1, 3));
        for (var c = 0; c < cols; c++) {
          for (var r = 0; r < 3; r++) {
            final x = c * 5.0, y = r * 5.0;
            t.rect(x, y, 5, 5, 0, deep, raw: true);
            for (var n = 0; n < 2; n++) {
              (r + c).isEven
                  ? t.rect(
                      x + .2,
                      y + .4 + n * 2.3,
                      4.6,
                      1.9,
                      .8,
                      lit(t.f, .2),
                      raw: true,
                    )
                  : t.rect(
                      x + .4 + n * 2.3,
                      y + .2,
                      1.9,
                      4.6,
                      .8,
                      shade(t.f, .06),
                      raw: true,
                    );
            }
          }
        }
        t.line(_seg(cols * 5.0 + .4, 0, cols * 5.0 + .4, t.h), deep, .8);
      });
    },
  ),
  // 15 patang kite: pointed, with its bow and spine
  15: StripDesign(
    (t) {
      final c = _reach(t, 11), h = t.h;
      return Path()
        ..moveTo(0, h / 2)
        ..quadraticBezierTo(c * .55, h * .28, c, 0)
        ..lineTo(t.w - c, 0)
        ..quadraticBezierTo(t.w - c * .55, h * .28, t.w, h / 2)
        ..quadraticBezierTo(t.w - c * .55, h * .72, t.w - c, h)
        ..lineTo(c, h)
        ..quadraticBezierTo(c * .55, h * .72, 0, h / 2)
        ..close();
    },
    ends: (t) => t.ends(6, (_) {
      final c = _reach(t, 11), h = t.h;
      if (!t.face.x) {
        t.fill(
          poly([
            Offset(0, 0),
            Offset(c * .5, 0),
            Offset(c * .5, h),
            Offset(0, h),
          ]),
          mix(t.f, t.i, .28),
          raw: true,
        );
      }
      t.line(_seg(0, h / 2, t.room - 1.5, h / 2), t.ink(.7), 1);
      t.line(
        Path()
          ..moveTo(c, 0)
          ..quadraticBezierTo(c * .45, h / 2, c, h),
        t.ink(.6),
        1,
      );
    }),
  ),
  // 16 diya: the bowl of the lamp and its flame
  16: StripDesign(
    (t) {
      final h = t.h, r = _reach(t, 9);
      return Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(t.w / 2, 2.4, t.w, 0)
        ..quadraticBezierTo(t.w - .5, h, t.w - r, h)
        ..lineTo(r, h)
        ..quadraticBezierTo(.5, h, 0, 0)
        ..close();
    },
    ends: (t) => t.ends(7, (right) {
      final x = min(8.0, t.room - 3.2);
      if (t.face.x) {
        t.line(_seg(x, 5, x + .8, 9.5), t.ink(.75), 1.2);
        return;
      }
      final s = t.face.g ? 1.0 : .78;
      Path flame(double k) => Path()
        ..moveTo(x, 7.6 - 5.2 * k)
        ..cubicTo(
          x + 2.2 * k,
          7.6 - 2 * k,
          x + 3 * k,
          7.6 + 1 * k,
          x,
          7.6 + 3.6 * k,
        )
        ..cubicTo(
          x - 3 * k,
          7.6 + 1 * k,
          x - 2.2 * k,
          7.6 - 2 * k,
          x,
          7.6 - 5.2 * k,
        )
        ..close();
      t.fill(flame(s), t.ink(.6), raw: true);
      t.fill(flame(s * .45).shift(const Offset(0, 1.2)), t.hi, raw: true);
    }),
  ),
  // 17 filling jar: glass on its side, a wave along the top
  17: StripDesign(
    (t) => _bar(t, 7.5),
    fill: false,
    under: (t, shape) => t.fill(shape, mix(t.bg, t.f, .32), raw: true),
    ends: (t) {
      final y = t.face.g ? .9 : (t.face.y ? 2.4 : 2.0);
      final a = t.face.x ? 0.0 : 1.1;
      final from = -6 + t.own() * 3;
      final wave = Path()..moveTo(from, y);
      for (var k = 0; from + k * 6 < t.w; k++) {
        wave.relativeQuadraticBezierTo(3, k.isEven ? -a * 1.6 : a * 1.6, 6, 0);
      }
      wave
        ..lineTo(t.w + 8, t.h + 1)
        ..lineTo(from, t.h + 1)
        ..close();
      t.fill(wave, t.f);
      t.line(
        rrect(.6, .6, t.w - 1.2, t.h - 1.2, 6.9),
        t.face.x ? t.ink(.4) : t.f,
        1.2,
      );
      t.ends(6, (right) {
        if (right) {
          if (t.face.g) {
            t.ring(5.5, 9, 1.3, t.hi, .9);
            if (t.room > 9) t.ring(8.8, 5.6, .8, t.hi, .8);
          }
          return;
        }
        t.line(
          Path()
            ..moveTo(3.2, 9.6)
            ..quadraticBezierTo(2.8, 5.2, 6.4, 3.8),
          t.hi,
          1.4,
          shine: true,
        );
      });
    },
  ),
  // 18 contour map: the lines of a hill beyond each end
  18: StripDesign(
    (t) => _bar(t, 4),
    ends: (t) => t.ends(5, (right) {
      final v = t.own() * 1.5;
      final cy = (t.face.y ? (right ? t.h * .1 : t.h * .9) : t.h / 2) + v;
      for (var r = 4.0; r < t.room + 1; r += 3) {
        t.line(
          Path()..addOval(
            Rect.fromCenter(
              center: Offset(-1, cy),
              width: r * 2,
              height: r * (t.face.x ? 4.4 : 2.7),
            ),
          ),
          t.ink(.45),
          .95,
        );
      }
    }),
  ),
  // 19 punched ticket: a notch at each end and the tear line
  19: StripDesign(
    (t) {
      final r = min(3.0, max(.8, t.room));
      return Path.combine(
        PathOperation.difference,
        _bar(t, 1.5),
        oval(0, t.h / 2, r)..addPath(oval(t.w, t.h / 2, r), Offset.zero),
      );
    },
    ends: (t) => t.ends(6, (right) {
      final x = min(6.2, t.room - .8);
      t.line(_seg(x, 1.6, x, t.h - 1), t.ink(.55), 1, dash: const [1.4, 2.2]);
      if (t.room >= 13 && !t.face.x) {
        t.circle(x + 4, t.h / 2, 1.5, t.bg, raw: true);
      }
    }),
  ),
  // 20 mosaic: loose pieces at the ends
  20: StripDesign(
    (t) => _bar(t, 1.5),
    fill: false,
    under: (t, shape) {},
    ends: (t) {
      final v = t.own;
      final side = (t.h - 1) / 3;
      final cols = t.room < 5 ? 0 : (t.room < 11 ? 1 : 2);
      final e = cols * (side + .5);
      t.fill(
        rrect(
          t.left ? e : 0,
          0,
          t.w - (t.left ? e : 0) - (t.right ? e : 0),
          t.h,
          1.5,
        ),
        t.f,
      );
      if (cols == 0) return;
      t.ends(5, (_) {
        for (var c = 0; c < cols; c++) {
          for (var r = 0; r < 3; r++) {
            final tone = v();
            final col = t.face.y && (r + c).isOdd
                ? mix(t.f, t.bg, .5)
                : tone > .3
                ? lit(t.f, t.face.x && t.face.palette.dark ? .1 : .24)
                : tone < -.3
                ? shade(t.f, .18)
                : t.f;
            if (t.face.x && tone > .55) continue;
            final x = c * (side + .5), y = r * (side + .5);
            double j() => v() * .45;
            t.fill(
              poly([
                Offset(x + .3 + j(), y + .3 + j()),
                Offset(x + side - .3 + j(), y + .3 + j()),
                Offset(x + side - .3 + j(), y + side - .3 + j()),
                Offset(x + .3 + j(), y + side - .3 + j()),
              ]),
              col,
            );
          }
        }
      });
    },
  ),
  // 21 button cushion: plump, a button at each end
  21: StripDesign(
    (t) => _bar(t, 7),
    lip: true,
    ends: (t) => t.ends(6, (right) {
      final x = min(6.5, t.room - 3), y = t.h / 2 - .7;
      t.circle(x, y, 2.3, t.lo, raw: true);
      t.circle(
        x,
        y - .4,
        1.9,
        t.face.y
            ? t.ink(.6)
            : lit(t.f, t.face.x && t.face.palette.dark ? .12 : .32),
        raw: true,
      );
      for (final d in const [-1.0, 1.0]) {
        t.line(_seg(x + d * 3, y - 1.8, x + d * 4.6, y - 3.4), t.lo, .8);
        t.line(_seg(x + d * 3, y + 1.6, x + d * 4.6, y + 3.2), t.lo, .8);
      }
    }),
  ),
  // 22 pillow: drawn in at the sides, full at the corners, a stitched hem
  22: StripDesign(
    (t) {
      final h = t.h, d = min(1.6, _reach(t, 1.6));
      return Path()
        ..moveTo(3, .2)
        ..quadraticBezierTo(t.w / 2, 1.8, t.w - 3, .2)
        ..quadraticBezierTo(t.w, -.4, t.w - .3, 3)
        ..quadraticBezierTo(t.w - d * 1.4, h / 2, t.w - .3, h - 3)
        ..quadraticBezierTo(t.w, h + .4, t.w - 3, h - .2)
        ..quadraticBezierTo(t.w / 2, h - 1.8, 3, h - .2)
        ..quadraticBezierTo(0, h + .4, .3, h - 3)
        ..quadraticBezierTo(d * 1.4, h / 2, .3, 3)
        ..quadraticBezierTo(0, -.4, 3, .2)
        ..close();
    },
    ends: (t) => t.ends(5, (_) {
      final h = t.h;
      t.line(
        Path()
          ..moveTo(t.room, 3.2)
          ..lineTo(5, 2.8)
          ..quadraticBezierTo(3.4, 2.8, 3.5, 4.6)
          ..quadraticBezierTo(4.2, h / 2, 3.5, h - 4.6)
          ..quadraticBezierTo(3.4, h - 2.8, 5, h - 2.8)
          ..lineTo(t.room, h - 3.2),
        t.ink(.6),
        1,
        dash: t.face.g ? const [1.8, 2] : null,
      );
      t.line(
        _seg(.8, 1, 2.6, 2.4)
          ..addPath(_seg(.8, h - 1, 2.6, h - 2.4), Offset.zero),
        t.lo,
        .9,
      );
    }),
  ),
  // 23 heart: lying on its side, its lobes at the left
  23: StripDesign(
    (t) {
      final h = t.h, r = h / 4, c = _reach(t, 12);
      return Path()
        ..moveTo(4.2, h / 2)
        ..cubicTo(-1.4, h / 2 + .4, -1.4, 0, r + 1.8, 0)
        ..lineTo(t.w - c, 0)
        ..cubicTo(t.w - c * .55, 0, t.w - c * .3, h * .3, t.w, h / 2)
        ..cubicTo(t.w - c * .3, h * .7, t.w - c * .55, h, t.w - c, h)
        ..lineTo(r + 1.8, h)
        ..cubicTo(-1.4, h, -1.4, h / 2 - .4, 4.2, h / 2)
        ..close();
    },
    lip: true,
    ends: (t) {
      if (t.room < 5) return;
      if (t.left) {
        t.line(
          Path()
            ..moveTo(1.9, 4.6)
            ..quadraticBezierTo(2.4, 1.8, 6, 1.7),
          t.hi,
          1.4,
          shine: true,
        );
      }
      if (t.right && t.face.g) {
        final c = _reach(t, 12), h = t.h;
        t.line(
          Path()
            ..moveTo(t.w - t.room, 2.6)
            ..lineTo(t.w - c, 2.6)
            ..quadraticBezierTo(t.w - c * .5, 3.4, t.w - 4, h / 2 - .4)
            ..quadraticBezierTo(t.w - c * .5, h - 4, t.w - c, h - 3.4)
            ..lineTo(t.w - t.room, h - 3.4),
          t.ink(.6),
          .95,
          dash: const [1.7, 1.9],
        );
      }
      if (t.right && t.face.y) {
        t.circle(t.w - 6.5, t.h / 2 - .5, 1.4, t.ink(.6));
      }
    },
  ),
  // 24 flower: petals round both ends
  24: StripDesign(
    (t) {
      final r = t.h / 4 + .2, h = t.h;
      final m = min(r + 1.6, t.room + 2);
      var p = rrect(m, .8, t.w - 2 * m, h - 1.6, 2);
      for (final right in [false, true]) {
        double x(double v) => right ? t.w - v : v;
        for (final (cx, cy) in [(r, h / 2), (r + 3.4, r), (r + 3.4, h - r)]) {
          p = Path.combine(PathOperation.union, p, oval(x(cx), cy, r));
        }
      }
      if (t.room >= 4) return p;
      // the petals are under the letter: no gap between them there
      return Path.combine(
        PathOperation.union,
        p,
        rrect(t.w / 2 - 6.6, .8, 13.2, h - 1.6, 2.5),
      );
    },
    lip: true,
    ends: (t) => t.ends(6, (_) {
      final h = t.h, x = t.h / 4 + 4.6;
      for (final a in [pi, pi * .7, -pi * .7]) {
        final d = Offset.fromDirection(a);
        final from = Offset(x, h / 2 - .4) + d * 1.6,
            to = Offset(x, h / 2 - .4) + d * 4.2;
        t.line(
          _seg(from.dx, from.dy, to.dx, to.dy),
          t.face.x ? t.lo : t.ink(.55),
          1,
        );
      }
    }),
  ),
  // 25 honey hexagon: a long cell, its wall inside
  25: StripDesign(
    (t) {
      final c = _reach(t, 7), h = t.h;
      return Path()
        ..moveTo(c + 1.2, 0)
        ..lineTo(t.w - c - 1.2, 0)
        ..quadraticBezierTo(t.w - c, 0, t.w - c + 1, 1.4)
        ..lineTo(t.w - .7, h / 2 - 1)
        ..quadraticBezierTo(t.w, h / 2, t.w - .7, h / 2 + 1)
        ..lineTo(t.w - c + 1, h - 1.4)
        ..quadraticBezierTo(t.w - c, h, t.w - c - 1.2, h)
        ..lineTo(c + 1.2, h)
        ..quadraticBezierTo(c, h, c - 1, h - 1.4)
        ..lineTo(.7, h / 2 + 1)
        ..quadraticBezierTo(0, h / 2, .7, h / 2 - 1)
        ..lineTo(c - 1, 1.4)
        ..quadraticBezierTo(c, 0, c + 1.2, 0)
        ..close();
    },
    lip: true,
    ends: (t) => t.ends(6, (right) {
      final c = _reach(t, 7), h = t.h;
      t.line(
        Path()
          ..moveTo(t.room, 2.6)
          ..lineTo(min(c + 2, t.room), 2.6)
          ..lineTo(3.8, h / 2 - .5)
          ..lineTo(min(c + 2, t.room), h - 3.6)
          ..lineTo(t.room, h - 3.6),
        t.face.g ? t.ink(.6) : t.lo,
        .95,
        dash: t.face.g ? const [1.8, 1.9] : null,
      );
      if (!right) {
        t.line(_seg(2.8, 5.4, c + .4, 1.6), t.hi, 1.3, shine: true);
      } else if (t.face.y) {
        t.circle(min(c + 1.5, t.room - 2), h / 2 - .5, 1.3, t.ink(.6));
      }
    }),
  ),
  // 26 cloud: puffs along the top, flat below
  26: StripDesign(
    (t) {
      final h = t.h, v = t.own;
      final mid = min(t.w * .3, max(9.0, t.w * .24));
      var p = rrect(0, 5, t.w, h - 5, 5);
      for (final (x, y, rx, ry) in [
        (t.w / 2, h * .55, mid, h * .55),
        (t.w * .22 + v() * .6, h * .56, max(3.6, t.w * .14), h * .4),
        (t.w * .79 + v() * .6, h * .6, max(3.4, t.w * .13), h * .36),
      ]) {
        p = Path.combine(PathOperation.union, p, oval(x, y, rx, ry));
      }
      // the letter keeps its colour under all of it
      return Path.combine(
        PathOperation.union,
        p,
        rrect(t.w / 2 - 7.5, 1, 15, h - 2, 4),
      );
    },
    ends: (t) => t.ends(5, (right) {
      for (var x = 4.0; x < t.room - 1; x += 3.4) {
        t.line(_seg(x, t.h - 1, x + t.own() * .4, t.h - 3), t.ink(.5), .9);
      }
      if (!right && t.room > 8) {
        t.line(
          Path()
            ..moveTo(3.4, 8.4)
            ..quadraticBezierTo(4, 5.4, 7, 5.2),
          t.hi,
          1.2,
          shine: true,
        );
      }
    }),
  ),
  // 27 dewdrop: a drop running to the right
  27: StripDesign(
    (t) {
      final h = t.h, c = _reach(t, 15);
      return Path()
        ..moveTo(h / 2, 0)
        ..lineTo(t.w - c, 0)
        ..cubicTo(
          t.w - c * .55,
          .4,
          t.w - c * .35,
          h * .4,
          t.w - .6,
          h / 2 - .8,
        )
        ..quadraticBezierTo(t.w, h / 2, t.w - .6, h / 2 + .8)
        ..cubicTo(t.w - c * .35, h * .6, t.w - c * .55, h - .4, t.w - c, h)
        ..lineTo(h / 2, h)
        ..arcToPoint(Offset(h / 2, 0), radius: Radius.circular(h / 2))
        ..close();
    },
    lip: true,
    ends: (t) {
      if (t.room < 5) return;
      if (t.left) {
        t.line(
          Path()
            ..moveTo(2.4, 8.4)
            ..quadraticBezierTo(2.4, 3.2, 7, 2.2),
          t.hi,
          1.5,
          shine: true,
        );
        if (t.room > 9) t.circle(t.room - 2.5, 10.6, .9, t.hi, raw: true);
      }
      if (t.right) {
        t.circle(t.w - min(9, t.room - 1), t.h / 2 - .4, 1.1, t.hi, raw: true);
      }
    },
  ),
  // 28 plump star: the points of a star at both ends
  28: StripDesign(
    (t) {
      final h = t.h, c = _reach(t, 8);
      return _ended(t, [
        Offset(c + 1, 0),
        Offset(c * .78, h * .24),
        Offset(0, h * .3),
        Offset(c * .5, h * .58),
        Offset(c * .22, h),
        Offset(c + 1, h * .96),
      ]);
    },
    lip: true,
    ends: (t) => t.ends(6, (right) {
      final c = _reach(t, 8), h = t.h;
      final x = min(c + 2.6, t.room - 2.6), y = h / 2 - .1;
      t.fill(
        poly([
          for (var k = 0; k < 10; k++)
            Offset(x, y) +
                Offset.fromDirection(
                  -pi / 2 + k * pi / 5,
                  k.isEven ? 3.3 : 1.45,
                ),
        ]),
        t.face.x ? t.ink(.35) : t.ink(t.face.g ? .6 : .45),
        raw: true,
      );
      if (!right) {
        t.line(_seg(2.6, h * .34, c * .8, h * .29), t.hi, 1.1, shine: true);
      }
    }),
  ),
};

/// The scalloped outline of a printed block, its scallops a whole number to
/// the width.
Path _scalloped(StripCanvas t) {
  const d = 1.3;
  final w = t.w - 1, h = t.h - 1;
  final nx = max(3, (w / 4.8).round()), ny = max(2, (h / 4.7).round());
  final sx = (w - 2 * d) / nx, sy = (h - 2 * d) / ny;
  final p = Path()..moveTo(d, d);
  for (var k = 0; k < nx; k++) {
    p.relativeQuadraticBezierTo(sx / 2, -2 * d, sx, 0);
  }
  for (var k = 0; k < ny; k++) {
    p.relativeQuadraticBezierTo(2 * d, sy / 2, 0, sy);
  }
  for (var k = 0; k < nx; k++) {
    p.relativeQuadraticBezierTo(-sx / 2, 2 * d, -sx, 0);
  }
  for (var k = 0; k < ny; k++) {
    p.relativeQuadraticBezierTo(-2 * d, -sy / 2, 0, -sy);
  }
  return p..close();
}

/// Wax poured out long: never quite straight.
Path _poured(StripCanvas t) {
  final h = t.h, v = t.own;
  final n = max(3, (t.w / 13).round());
  final step = (t.w - 12) / n;
  final p = Path()..moveTo(6, .6);
  for (var k = 0; k < n; k++) {
    p.relativeQuadraticBezierTo(step / 2, v() * 1.1 - .2, step, 0);
  }
  p.cubicTo(t.w + .4, .4 + v() * .6, t.w + .4, h - .4, t.w - 6, h - .6);
  for (var k = 0; k < n; k++) {
    p.relativeQuadraticBezierTo(-step / 2, v() * 1.1 + .2, -step, 0);
  }
  p.cubicTo(-.4, h - .4, -.4, .4 + v() * .6, 6, .6);
  return p..close();
}

/// Paints a squished tile: [look]'s design, or its texture, on the strip.
class StripPainter extends CustomPainter {
  StripPainter(
    this.look,
    this.face, {
    this.left = true,
    this.right = true,
    this.empty = false,
  }) : super(repaint: TileImages.instance);

  final TileLook look;
  final TileFace face;
  final bool left, right;

  /// Whether the strip has no letter: its edge is fainter then.
  final bool empty;
  double get edge => empty ? .4 : .75;

  static var _failed = false;

  /// The strips drawn so far. A board has over a hundred of them, and all are
  /// painted again at each frame of a row that turns over.
  static final _drawn = <Object, ui.Picture>{};
  static var _drawnAt = 0;

  /// The strips kept (for tests).
  static int get kept => _drawn.length;

  /// All that a strip's drawing depends on.
  Object _keyOf(Size size) => (
    look.style?.number ?? look.texture,
    (face.mark, face.seed, left, right, empty),
    size,
    (
      face.f,
      face.i,
      face.palette.bg,
      face.palette.faint,
      face.palette.pk,
      face.palette.dark,
    ),
  );

  @override
  void paint(Canvas canvas, Size size) {
    // one that is opening or closing is another height at each frame
    if (size.height != MarkTile.squishedHeight) return _draw(canvas, size);
    final arrived = TileImages.instance.arrived;
    if (_drawnAt != arrived || _drawn.length > 1200) {
      for (final p in _drawn.values) {
        p.dispose();
      }
      _drawn.clear();
      _drawnAt = arrived;
    }
    final picture = _drawn[_keyOf(size)] ??= () {
      final recorder = ui.PictureRecorder();
      _draw(Canvas(recorder), size);
      return recorder.endRecording();
    }();
    canvas.drawPicture(picture);
  }

  void _draw(Canvas canvas, Size size) {
    final style = look.style;
    final t = StripCanvas(
      canvas,
      face,
      w: size.width,
      h: size.height,
      material: style?.material,
      left: left,
      right: right,
    );
    canvas.save();
    final saved = canvas.getSaveCount();
    try {
      if (style == null) {
        paintTexturedStrip(t, look.texture, edge);
      } else {
        _design(t, stripDesigns[style.number]!);
      }
    } catch (e) {
      if (!_failed) {
        _failed = true;
        appLog.w('tiles', 'a strip could not be painted: ${e.runtimeType}');
      }
      canvas.restoreToCount(saved);
      canvas.drawPath(
        _bar(t, 4),
        Paint()..color = face.blank ? face.palette.blank : face.f,
      );
    }
    canvas.restore();
  }

  void _design(StripCanvas t, StripDesign d) {
    if (face.blank) {
      // the shape alone, at the weight of an empty flat strip's edge
      final shape = d.shape(t);
      t.fill(shape, face.palette.blank);
      t.clip(
        shape,
        () => t.line(shape, face.palette.faint, 1.6, opacity: edge),
      );
      return;
    }
    // the lip takes a pixel and a half of the height
    const lip = 1.5;
    final body = d.lip
        ? StripCanvas(
            t.canvas,
            face,
            w: t.w,
            h: t.h - lip,
            material: t.material,
            left: left,
            right: right,
          )
        : t;
    final shape = d.shape(body);
    if (d.lip) {
      t.fill(
        shape.shift(const Offset(0, lip)),
        shade(face.f, face.palette.dark ? .42 : .28),
        raw: true,
      );
    }
    d.under?.call(body, shape);
    if (d.fill) body.fill(shape, face.f);
    final ends = d.ends;
    if (ends != null) body.clip(shape, () => ends(body));
  }

  @override
  bool shouldRepaint(StripPainter old) =>
      old.look.style != look.style ||
      old.look.texture != look.texture ||
      old.face.mark != face.mark ||
      old.face.size != face.size ||
      old.face.seed != face.seed ||
      old.face.palette.scheme != face.palette.scheme ||
      old.left != left ||
      old.right != right ||
      old.empty != empty;
}

/// The plain tile's strip in texture [name]: a slice of the tile itself.
void paintTexturedStrip(StripCanvas t, String name, double edge) {
  final face = t.face;
  final shape = _bar(t, 4);
  final base = face.blank ? face.palette.blank : face.f;
  t.fill(shape, base, raw: true);
  if (!face.blank) {
    t.clip(shape, () {
      final k = t.w / 100;
      t.canvas.save();
      t.canvas.scale(k);
      // the band of the tile the strip shows
      final band = t.h / k;
      final from = max(0.0, 100 - band) * (.5 + t.own() * .3);
      t.canvas.translate(0, -from);
      paintTextureOver(TileCanvas(t.canvas, face), name, strength: .8);
      t.canvas.restore();
    });
  }
  if (face.blank) {
    t.clip(shape, () => t.line(shape, face.palette.faint, 1.6, opacity: edge));
  }
}
