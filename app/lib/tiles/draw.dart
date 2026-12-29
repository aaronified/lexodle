/// Drawing helpers for the tile styles. Everything is drawn in a box of 100 by
/// 100 units, as in the approved mockup, so its path strings and numbers can be
/// used as they are.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../tonal.dart' show tileLight, tileShadow;

Color mix(Color a, Color b, double t) => Color.lerp(a, b, t)!;
Color lit(Color c, double t) => mix(c, tileLight, t);
Color shade(Color c, double t) => mix(c, tileShadow, t);

/// Moves a fill [f] away from the letter colour [i], so shading never costs
/// contrast.
Color away(Color f, Color i, double t) =>
    i.computeLuminance() < f.computeLuminance() ? lit(f, t) : shade(f, t);

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + .05) / (min(x, y) + .05);
}

/// The mockup's seeded random numbers, 0 to 1: the same seed, the same tile.
double Function() rnd(int seed) {
  var s = seed % 2147483647;
  if (s <= 0) s += 2147483646;
  return () => (s = (s * 16807) % 2147483647) / 2147483647;
}

/// The [n] corners of a regular polygon of radius [r].
List<Offset> ngon(double cx, double cy, double r, int n, [double rot = 0]) => [
  for (var i = 0; i < n; i++)
    Offset(
      cx + r * cos(rot + i * 2 * pi / n),
      cy + r * sin(rot + i * 2 * pi / n),
    ),
];

/// A closed path through [pts].
Path poly(List<Offset> pts) => Path()..addPolygon(pts, true);

Path rrect(double x, double y, double w, double h, [double r = 0]) => Path()
  ..addRRect(
    RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)),
  );

Path oval(double cx, double cy, double rx, [double? ry]) => Path()
  ..addOval(
    Rect.fromCenter(
      center: Offset(cx, cy),
      width: rx * 2,
      height: (ry ?? rx) * 2,
    ),
  );

final _token = RegExp(
  r'[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d*\.\d+|\d+\.?)(?:e-?\d+)?',
);
final _paths = <String, Path>{};

/// The path of an SVG `d` string (every command of one). Parsed once; do not
/// change the path returned.
Path svg(String d) {
  if (_paths.length > 2000) _paths.clear();
  return _paths[d] ??= _parse(d);
}

Path _parse(String d) {
  final t = [for (final m in _token.allMatches(d)) m[0]!];
  final path = Path();
  var i = 0;
  var cmd = 'M';
  var at = Offset.zero, start = Offset.zero;
  // the last control point, for the smooth curves
  Offset? cubic, quad;
  double num_() => double.parse(t[i++]);
  bool letter(String s) => s.length == 1 && RegExp('[A-Za-z]').hasMatch(s);
  while (i < t.length) {
    if (letter(t[i])) cmd = t[i++];
    final rel = cmd == cmd.toLowerCase();
    final base = rel ? at : Offset.zero;
    Offset pt() {
      final x = num_();
      return Offset(x, num_()) + base;
    }

    Offset? nextCubic, nextQuad;
    switch (cmd.toUpperCase()) {
      case 'M':
        at = start = pt();
        path.moveTo(at.dx, at.dy);
        cmd = rel ? 'l' : 'L';
      case 'L':
        at = pt();
        path.lineTo(at.dx, at.dy);
      case 'H':
        at = Offset(num_() + base.dx, at.dy);
        path.lineTo(at.dx, at.dy);
      case 'V':
        at = Offset(at.dx, num_() + base.dy);
        path.lineTo(at.dx, at.dy);
      case 'C' || 'S':
        final a = cmd.toUpperCase() == 'C'
            ? pt()
            : (cubic == null ? at : at * 2 - cubic);
        final b = pt(), e = pt();
        path.cubicTo(a.dx, a.dy, b.dx, b.dy, e.dx, e.dy);
        nextCubic = b;
        at = e;
      case 'Q' || 'T':
        final a = cmd.toUpperCase() == 'Q'
            ? pt()
            : (quad == null ? at : at * 2 - quad);
        final e = pt();
        path.quadraticBezierTo(a.dx, a.dy, e.dx, e.dy);
        nextQuad = a;
        at = e;
      case 'A':
        final rx = num_(), ry = num_(), rot = num_();
        final large = num_() != 0, sweep = num_() != 0;
        at = pt();
        path.arcToPoint(
          at,
          radius: Radius.elliptical(rx, ry),
          rotation: rot,
          largeArc: large,
          clockwise: sweep,
        );
      case 'Z':
        path.close();
        at = start;
        // nothing follows a z but a command
        if (i < t.length && !letter(t[i])) i++;
    }
    cubic = nextCubic;
    quad = nextQuad;
  }
  return path;
}
