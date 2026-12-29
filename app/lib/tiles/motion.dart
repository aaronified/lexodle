/// The poses and keyframes of the styles' own gestures (the mockup's MOTION).
library;

import 'package:flutter/material.dart';

/// Where a piece (or the whole tile) is at one keyframe: scaled, moved, turned
/// ([r] and [skewX] in degrees) and see-through ([o]).
@immutable
class Pose {
  const Pose({
    double? s,
    double? sx,
    double? sy,
    this.x = 0,
    this.y = 0,
    this.r = 0,
    this.skewX = 0,
    this.o = 1,
  }) : sx = sx ?? s ?? 1,
       sy = sy ?? s ?? 1;

  static const rest = Pose();

  final double sx, sy, x, y, r, skewX, o;

  bool get isRest =>
      sx == 1 && sy == 1 && x == 0 && y == 0 && r == 0 && skewX == 0 && o == 1;

  static Pose lerp(Pose a, Pose b, double t) => Pose(
    sx: a.sx + (b.sx - a.sx) * t,
    sy: a.sy + (b.sy - a.sy) * t,
    x: a.x + (b.x - a.x) * t,
    y: a.y + (b.y - a.y) * t,
    r: a.r + (b.r - a.r) * t,
    skewX: a.skewX + (b.skewX - a.skewX) * t,
    o: a.o + (b.o - a.o) * t,
  );

  /// The keyframe made larger, as the mockup's `boost` does: by 1.8, 0 to 1.7
  /// for a piece; 1.6, .66 to 1.32 for the whole tile's body; 1 for WHOLE.
  Pose boosted([double k = 1.8, double lo = 0, double hi = 1.7]) {
    double grow(double v) => (1 + (v - 1) * k).clamp(lo, hi);
    return Pose(
      sx: grow(sx),
      sy: grow(sy),
      x: x * 1.7,
      y: y * 1.7,
      r: r * 1.5,
      skewX: skewX,
      o: o,
    );
  }

  /// The pose at [t] (0 to 1) of [frames], at [offsets] (evenly spaced when
  /// null); [curve] runs over the whole of it, as in the Web Animations API.
  static Pose at(
    double t,
    List<Pose> frames, [
    List<double>? offsets,
    Curve curve = Curves.easeOut,
  ]) {
    final n = frames.length;
    final off = offsets ?? [for (var i = 0; i < n; i++) i / (n - 1)];
    // (a springy curve runs past 1: the last two frames carry on)
    final v = t <= 0 ? 0.0 : (t >= 1 ? 1.0 : curve.transform(t));
    var i = 1;
    while (i < n - 1 && v > off[i]) {
      i++;
    }
    final span = off[i] - off[i - 1];
    return lerp(
      frames[i - 1],
      frames[i],
      span <= 0 ? 1 : (v - off[i - 1]) / span,
    );
  }

  /// The matrix about [origin]: move, turn, skew, scale, in CSS order.
  Matrix4 matrix(Offset origin) => Matrix4.identity()
    ..translateByDouble(origin.dx + x, origin.dy + y, 0, 1)
    ..rotateZ(r * 3.1415926535 / 180)
    ..multiply(Matrix4.skewX(skewX * 3.1415926535 / 180))
    ..scaleByDouble(sx, sy, 1, 1)
    ..translateByDouble(-origin.dx, -origin.dy, 0, 1);
}

/// Progress of a part of a change: [t] of the whole, from [from] to [to].
double span(double t, double from, double to) =>
    ((t - from) / (to - from)).clamp(0.0, 1.0);

/// A move of the whole tile. [pose]'s x and y are pixels of the mockup's 64 px
/// tile (scaled to the tile's size); [origin] is where it turns and scales
/// about.
@immutable
class TileGesture {
  const TileGesture(this.pose, [this.origin = Alignment.center]);
  final Pose pose;
  final Alignment origin;

  /// The mockup's `m.body(keyframes, origin, ease)`: runs from .35 of the change
  /// [t] to its end, the keyframes boosted.
  static TileGesture body(
    double t,
    List<Pose> frames, {
    List<double>? offsets,
    Alignment origin = Alignment.center,
    Curve curve = Curves.easeOut,
    double boost = 1.6,
  }) => TileGesture(
    // before .35 the tile is left alone (the old face is still on show)
    t < .35
        ? Pose.rest
        : Pose.at(
            span(t, .35, 1),
            [for (final f in frames) f.boosted(boost, .66, 1.32)],
            offsets,
            curve,
          ),
    origin,
  );
}
