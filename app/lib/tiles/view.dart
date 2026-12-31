/// The widgets of a styled or textured tile, and how a flip tells the tile it
/// is changing.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../app_log.dart';
import '../ui.dart';
import 'look.dart';
import 'still.dart';
import 'strips.dart';
import 'style.dart';
import 'textures.dart';

/// Told by a `FlipReveal` to the tile under it: the colour it had and takes,
/// and how far the change is.
class TileScope extends InheritedWidget {
  const TileScope({
    super.key,
    required this.from,
    required this.to,
    required this.t,
    required this.quick,
    required super.child,
  });

  final Mark? from, to;

  /// 0 to 1 while changing, 1 at rest.
  final double t;
  final bool quick;

  static TileScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<TileScope>();

  @override
  bool updateShouldNotify(TileScope old) =>
      old.from != from || old.to != to || old.t != t;
}

/// The body and letter of a tile whose look is not bare: it fills the tile,
/// under the overlays. [letter] is as shown; [ink] replaces the letter's colour
/// on an unassigned face (a word not in the list, a blank).
class StyledTile extends StatelessWidget {
  const StyledTile({
    super.key,
    required this.look,
    required this.mark,
    required this.letter,
    required this.size,
    this.ink,
    this.seed,
  });

  /// The tile's own place (see [tileSeed]); the letter stands in without it.
  final int? seed;

  final TileLook look;
  final Mark? mark;
  final String letter;
  final double size;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final palette = TilePalette.of(context);
    final scope = TileScope.maybeOf(context);
    final base = seed ?? tileSeed(letter);
    TileFace faceOf_(Mark? m, {double after = 1}) => TileFace(
      palette: palette,
      mark: m,
      size: size,
      seed: (base ^ ((m?.index ?? 3) * 7919 + 1)) & 0x3fffffff,
      after: after,
      quick: scope?.quick ?? false,
      busy: look.style?.busy ?? false,
    );
    final style = look.style;
    if (scope == null || scope.t >= 1 || scope.from == scope.to) {
      return _face(context, faceOf_(mark));
    }
    final t = scope.t;
    final change = TileChange(
      t: t,
      quick: scope.quick,
      from: faceOf_(scope.from),
      to: faceOf_(scope.to, after: max(0, t * 2 - 1)),
      face: (f, {body = true, letter = true}) =>
          _face(context, f, body: body, withLetter: letter),
    );
    if (style == null) return _face(context, t < .5 ? change.from : change.to);
    var child = style.change(change);
    final g = style.gesture(t, quick: scope.quick, to: scope.to);
    if (g != null && !g.pose.isRest) {
      // the gesture's pixels are those of the mockup's 64 px tile
      final k = size / 64;
      child = Transform(
        transform: Pose(
          sx: g.pose.sx,
          sy: g.pose.sy,
          x: g.pose.x * k,
          y: g.pose.y * k,
          r: g.pose.r,
          skewX: g.pose.skewX,
        ).matrix(Offset.zero),
        alignment: g.origin,
        child: child,
      );
    }
    return child;
  }

  /// [part] of [f], as [painter] draws it: at each frame while the face is
  /// still moving, and once it is at rest one time only (see [StillTiles]).
  Widget _resting(
    BuildContext context,
    TileFace f,
    String part,
    CustomPainter painter,
  ) {
    final box = Size.square(size);
    return StillBox(
      painter: painter,
      still: f.after < 1 && !f.blank
          ? null
          : StillTiles.instance.of(
              (part, look.style?.number ?? look.texture, f.key),
              box,
              MediaQuery.devicePixelRatioOf(context),
              (canvas) => painter.paint(canvas, box),
            ),
    );
  }

  Widget _face(
    BuildContext context,
    TileFace f, {
    bool body = true,
    bool withLetter = true,
  }) {
    final c = Theme.of(context).colorScheme;
    final style = look.style;
    final spec = style?.letter(f) ?? const TileLetter();
    var y = spec.y;
    final ring = max(min(5.0, size * .25), size * .1);
    // the letter goes up to clear the colour-blind mark
    if (f.palette.cb && !f.blank) {
      y = style == null
          ? y - TileMark.liftOf(c, f.mark, size) * f.u
          : min(y, spec.markY - ring * 50 / size - 3.5 - spec.size * .34);
    }
    final fg = f.blank ? (ink ?? f.i) : f.i;
    return SizedBox.square(
      dimension: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (body)
            Positioned.fill(
              child: _resting(context, f, 'body', TileBodyPainter(look, f)),
            ),
          if (withLetter) ...[
            Positioned.fill(
              child: Transform.rotate(
                angle: spec.tilt * pi / 180,
                child: Transform.translate(
                  offset: Offset(0, (y - 50) / f.u),
                  child: Center(
                    child: Text(
                      letter,
                      style: TextStyle(
                        fontFamily: look.font.family,
                        fontSize: spec.size / f.u,
                        fontWeight: FontWeight.bold,
                        color: fg,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (style == null)
              ?TileMark.onTile(c, f.mark, size)
            else if (f.marked)
              Positioned.fill(
                child: _resting(
                  context,
                  f,
                  'mark',
                  _MarkPainter(f, spec, style.material),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The body of a squished tile whose look is not bare (see strips.dart); the
/// letter and the colour vision mark are the flat strip's own, over it.
class StyledStrip extends StatelessWidget {
  const StyledStrip({
    super.key,
    required this.look,
    required this.mark,
    required this.letter,
    required this.size,
    this.seed,
    this.hinted = false,
  });

  final TileLook look;
  final Mark? mark;
  final String letter;
  final double size;
  final int? seed;

  /// Whether a hint's bulb takes the right end.
  final bool hinted;

  @override
  Widget build(BuildContext context) {
    final palette = TilePalette.of(context);
    final face = TileFace(
      palette: palette,
      mark: mark,
      size: size,
      seed:
          ((seed ?? tileSeed(letter)) ^ ((mark?.index ?? 3) * 7919 + 1)) &
          0x3fffffff,
    );
    final painter = StripPainter(
      look,
      face,
      left: !face.marked,
      right: !hinted,
      empty: letter.isEmpty,
    );
    final box = Size(size, MarkTile.squishedHeight);
    return StillBox(
      painter: painter,
      still: StillTiles.instance.of(
        painter.key,
        box,
        MediaQuery.devicePixelRatioOf(context),
        (canvas) => painter.paint(canvas, box),
      ),
    );
  }
}

/// Paints a face's body. A style that fails is logged and left flat.
class TileBodyPainter extends CustomPainter {
  TileBodyPainter(this.look, this.face) : super(repaint: TileImages.instance);
  final TileLook look;
  final TileFace face;

  static var _failed = false;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final style = look.style;
    final t = TileCanvas(canvas, face, material: style?.material);
    final saved = canvas.getSaveCount();
    try {
      if (style == null) {
        paintTextured(t, look.texture);
      } else if (face.blank) {
        style.paintBlank(t);
      } else {
        style.paint(t);
      }
    } catch (e) {
      // (once: this runs every frame of a flip)
      if (!_failed) {
        _failed = true;
        appLog.w('tiles', 'a tile could not be painted: ${e.runtimeType}');
      }
      canvas.restoreToCount(saved);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 100, 100),
        Paint()..color = face.blank ? face.palette.blank : face.f,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(TileBodyPainter old) =>
      old.look.style != look.style ||
      old.look.texture != look.texture ||
      old.face.after != face.after ||
      old.face.quick != face.quick ||
      old.face.size != face.size ||
      old.face.key != face.key;
}

/// The colour-blind bar (right place) or ring (wrong place) of a design.
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.face, this.spec, this.material)
    : super(repaint: TileImages.instance);
  final TileFace face;
  final TileLetter spec;
  final String? material;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final px = face.size, u = face.u, my = spec.markY;
    if (spec.patch) {
      // the tile's own colour and material, so the chip does not show as one
      TileCanvas(
        canvas,
        face,
        material: material,
      ).fill(rrect(24, my - 8, 52, 15, 7.5), face.f);
    }
    if (face.g) {
      final h = max(min(3.0, max(1.5, px * .075)), px * .06) * u;
      canvas.drawPath(
        rrect(29, my - h / 2, 42, h, 2 * u),
        Paint()..color = face.i,
      );
    } else {
      final d = max(min(5.0, px * .25), px * .1) * u;
      final e = max(min(1.5, px * .08), px * .03) * u;
      canvas.drawCircle(
        Offset(50, my),
        (d - e) / 2,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = e
          ..color = face.i,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) =>
      old.face.size != face.size ||
      old.face.key != face.key ||
      old.material != material ||
      old.spec.markY != spec.markY ||
      old.spec.patch != spec.patch;
}
