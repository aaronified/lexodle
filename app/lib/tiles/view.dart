/// The widgets of a styled or textured tile, and how a flip tells the tile it
/// is changing.
library;

import 'dart:math';

import 'package:flutter/material.dart';

import '../app_log.dart';
import '../ui.dart';
import 'contour.dart';
import 'look.dart';
import 'split.dart';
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
    this.edges = const [],
  });

  /// What is drawn along the outline of the tile (the cursor, a lock), moving
  /// with it.
  final List<TileEdge> edges;

  /// The tile's own place (see [tileSeed]); the letter stands in without it.
  final int? seed;

  final TileLook look;
  final Mark? mark;
  final String letter;
  final double size;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final scope = TileScope.maybeOf(context);
    TileFace faceOf_(Mark? m, {double after = 1}) =>
        _faceOf(context, m, after: after, quick: scope?.quick ?? false);
    final style = look.style;
    if (scope == null || scope.t >= 1 || scope.from == scope.to) {
      return _face(context, faceOf_(mark));
    }
    final t = scope.t;
    // its turn has not come: the time to make the new face ready
    if (t <= 0) {
      _ready(context, faceOf_(scope.to));
      return _face(context, faceOf_(scope.from));
    }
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
      // no two tiles move quite alike: some lean the other way, some further
      final way = change.to.pick(2, 90) == 0 ? 1.0 : -1.0;
      final far = .8 + change.to.pick(5, 91) * .1;
      child = Transform(
        transform: Pose(
          sx: 1 + (g.pose.sx - 1) * far,
          sy: 1 + (g.pose.sy - 1) * far,
          x: g.pose.x * k * way * far,
          y: g.pose.y * k,
          r: g.pose.r * way * far,
          skewX: g.pose.skewX * way * far,
        ).matrix(Offset.zero),
        alignment: g.origin,
        child: child,
      );
    }
    return child;
  }

  TileFace _faceOf(
    BuildContext context,
    Mark? m, {
    double after = 1,
    bool quick = false,
  }) => TileFace(
    palette: TilePalette.of(context),
    mark: m,
    size: size,
    seed: TileFace.seedFor(seed ?? tileSeed(letter), m),
    after: after,
    quick: quick,
    busy: look.style?.busy ?? false,
  );

  /// [part] of [f] at rest, as [painter] draws it: one time only (see
  /// [StillTiles]).
  Still _rest(
    BuildContext context,
    TileFace f,
    String part,
    CustomPainter painter,
  ) {
    final box = Size.square(size);
    return StillTiles.instance.of(
      (part, look.style?.number ?? look.texture, f.key),
      box,
      MediaQuery.devicePixelRatioOf(context),
      (canvas) => painter.paint(canvas, box),
    );
  }

  /// What of the body of [f] does not move while the rest of it does: all that
  /// is drawn before the first thing that does.
  Still _under(BuildContext context, TileFace f) {
    final box = Size.square(size);
    late final Still still;
    return still = StillTiles.instance.of(
      ('under', look.style?.number, f.quick, f.key),
      box,
      MediaQuery.devicePixelRatioOf(context),
      (canvas) => still.whole = !TileBodyPainter(
        look,
        f,
        part: TilePart.still,
      ).draw(canvas, box),
    );
  }

  /// Draws [f], the face a tile is about to take, so that it is there when the
  /// tile turns.
  void _ready(BuildContext context, TileFace f) {
    final tiles = StillTiles.instance;
    if (look.style != null && !f.blank) {
      final under = _under(context, f);
      tiles.soon(under);
      if (!under.whole) return;
    }
    tiles.soon(_rest(context, f, 'body', TileBodyPainter(look, f)));
  }

  Widget _body(BuildContext context, TileFace f) {
    // (a texture does not move, nor does a face not yet coloured)
    if (f.after < 1 && look.style != null && !f.blank) {
      final under = _under(context, f);
      if (!under.whole) {
        return StillBox(
          painter: TileBodyPainter(look, f, part: TilePart.moving),
          under: under,
        );
      }
    }
    final painter = TileBodyPainter(look, f);
    return StillBox(
      painter: painter,
      still: _rest(context, f, 'body', painter),
      stretches: true,
    );
  }

  Widget _edge(TileFace f, TileEdge e, {bool glow = false}) => Positioned.fill(
    child: EdgeBox(
      size: Size.square(size),
      painter: EdgePainter(
        e,
        contour: (box) => tileContour(look, f, box),
        id: (look.style?.number ?? look.texture, f.key),
        radius: size < 30 ? radiusInner : radiusElement,
        glow: glow,
      ),
    ),
  );

  Widget _mark(BuildContext context, TileFace f, _MarkPainter painter) =>
      StillBox(
        painter: painter,
        still: _rest(context, f, 'mark', painter),
        stretches: true,
      );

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
          if (body) ...[
            for (final e in edges)
              if (e.glow != null) _edge(f, e, glow: true),
            Positioned.fill(child: _body(context, f)),
            for (final e in edges) _edge(f, e),
          ],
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
                child: _mark(context, f, _MarkPainter(f, spec, style.material)),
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
    this.edges = const [],
  });

  /// As of a [StyledTile].
  final List<TileEdge> edges;

  final TileLook look;
  final Mark? mark;
  final String letter;
  final double size;
  final int? seed;

  /// Whether a hint's bulb takes the right end.
  final bool hinted;

  StripPainter _painter(BuildContext context, Mark? mark) {
    final face = TileFace(
      palette: TilePalette.of(context),
      mark: mark,
      size: size,
      seed: TileFace.seedFor(seed ?? tileSeed(letter), mark),
    );
    return StripPainter(
      look,
      face,
      left: !face.marked,
      right: !hinted,
      empty: letter.isEmpty,
    );
  }

  Still _still(BuildContext context, StripPainter painter) {
    final box = Size(size, MarkTile.squishedHeight);
    return StillTiles.instance.of(
      painter.key,
      box,
      MediaQuery.devicePixelRatioOf(context),
      (canvas) => painter.paint(canvas, box),
    );
  }

  @override
  Widget build(BuildContext context) {
    // a flip has begun: the time to make the face it turns to ready (read once,
    // so that the strip is not built at each frame of it)
    final scope = context.getInheritedWidgetOfExactType<TileScope>();
    if (scope != null && scope.t < .5 && scope.to != mark) {
      StillTiles.instance.soon(_still(context, _painter(context, scope.to)));
    }
    final painter = _painter(context, mark);
    final box = Size(size, MarkTile.squishedHeight);
    final body = StillBox(painter: painter, still: _still(context, painter));
    if (edges.isEmpty) return body;
    Widget edge(TileEdge e, {bool glow = false}) => EdgeBox(
      size: box,
      painter: EdgePainter(
        e,
        contour: (box) => stripContour(painter, box),
        id: painter.key,
        radius: 4,
        glow: glow,
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        for (final e in edges)
          if (e.glow != null) edge(e, glow: true),
        body,
        for (final e in edges) edge(e),
      ],
    );
  }
}

/// Makes ready what shows when the row being typed is a guess and turns into
/// strips, for its tile of [seed] with a letter on it, and the tile under it,
/// of [next], which opens then: made at that moment they would be drawn stroke
/// by stroke while they move.
void readyToSquish(
  BuildContext context, {
  required TileLook look,
  required double size,
  required int seed,
  required int next,
}) {
  if (look.bare) return;
  try {
    final strip = StyledStrip(
      look: look,
      mark: null,
      letter: ' ',
      size: size,
      seed: seed,
    );
    StillTiles.instance.soon(
      strip._still(context, strip._painter(context, null)),
    );
    final tile = StyledTile(
      look: look,
      mark: null,
      letter: '',
      size: size,
      seed: next,
    );
    tile._ready(context, tile._faceOf(context, null));
  } catch (e) {
    appLog.w('tiles', 'a row could not be made ready: ${e.runtimeType}');
  }
}

/// What of a face's body to paint: all of it, or while it moves only what is
/// drawn before the first thing that moves, or only the rest (see
/// [SplitCanvas]).
enum TilePart { all, still, moving }

/// Paints a face's body. A style that fails is logged and left flat.
class TileBodyPainter extends CustomPainter {
  TileBodyPainter(this.look, this.face, {this.part = TilePart.all})
    : super(repaint: TileImages.instance);
  final TileLook look;
  final TileFace face;
  final TilePart part;

  static var _failed = false;

  @override
  void paint(Canvas canvas, Size size) => draw(canvas, size);

  /// Paints [part] and says whether anything of the body moves (known only
  /// when a part is asked for).
  bool draw(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final style = look.style;
    final split = part == TilePart.all
        ? null
        : SplitCanvas(canvas, after: part == TilePart.moving);
    final t = TileCanvas(
      split ?? canvas,
      split == null ? face : face.copyWith(onMove: split.cut),
      material: style?.material,
    );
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
    return split?.isCut ?? false;
  }

  @override
  bool shouldRepaint(TileBodyPainter old) =>
      old.look.style != look.style ||
      old.look.texture != look.texture ||
      old.part != part ||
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
