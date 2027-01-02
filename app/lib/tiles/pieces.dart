/// The loose pieces of a tile as images.
///
/// A style's own gesture moves many small pieces at once: eighty knots of a
/// bandhani, sixteen stones of a mosaic. Drawn live, each is a few paths with
/// its material at every frame of twenty tiles. None of them changes as it
/// moves, so each is drawn once, side by side on one sheet, and a frame then
/// lays them all out from it in one call, each with its own move.
library;

import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/widgets.dart' show Matrix4, MatrixUtils;

/// Where a piece lies on the sheet, in pixels of it: [at] is its corner there,
/// [from] what of the 100 unit box it holds. Null [from]: it draws nothing.
typedef PieceSlot = ({Rect? from, Offset at});

/// The pieces of one drawing and where each lies on their sheet.
class PiecePlan {
  PiecePlan._(this.size, this.scale, this._slots, this._draw);

  /// The size of the sheet, in pixels.
  final Size size;

  /// Pixels of the sheet to a unit of the box.
  final double scale;
  final Map<int, PieceSlot> _slots;
  final void Function(PieceCanvas canvas) _draw;

  /// How much finer the sheet is than the screen: a piece springs past its own
  /// size, and lies between the pixels as it turns.
  static const fine = 1.5;

  /// The most a sheet holds, in areas of a tile: what of a drawing does not fit
  /// is drawn live.
  static const _most = 6.0;

  /// The plan of what [draw] draws, for a tile of [pixels] pixels a side. A
  /// piece that changes as it moves (its drawing asks how far the move is) is
  /// left out, and so drawn live, and what moves inside it is looked at.
  factory PiecePlan(double pixels, void Function(PieceCanvas canvas) draw) {
    final scale = pixels * fine / 100;
    final measure = PieceCanvas._measure();
    draw(measure);
    final found = measure._found;
    final slots = <int, PieceSlot>{};
    final boxes = <(int, Rect)>[];
    var area = 0.0;
    for (final (id, rect) in found) {
      if (rect.isEmpty) {
        slots[id] = (from: null, at: Offset.zero);
        continue;
      }
      // (on whole pixels, with a clear one all round)
      final box = Rect.fromLTRB(
        (rect.left * scale).floorToDouble() - 1,
        (rect.top * scale).floorToDouble() - 1,
        (rect.right * scale).ceilToDouble() + 1,
        (rect.bottom * scale).ceilToDouble() + 1,
      );
      final more = box.width * box.height;
      if (area + more > _most * 1e4 * scale * scale) continue;
      area += more;
      boxes.add((id, box));
    }
    // on shelves, the highest first
    boxes.sort((a, b) => b.$2.height.compareTo(a.$2.height));
    final wide = boxes.fold(sqrt(area) * 1.1, (w, b) => max(w, b.$2.width));
    var x = 0.0, y = 0.0, shelf = 0.0, right = 0.0;
    for (final (id, box) in boxes) {
      if (x > 0 && x + box.width > wide) {
        y += shelf;
        x = shelf = 0;
      }
      slots[id] = (
        from: Rect.fromLTRB(
          box.left / scale,
          box.top / scale,
          box.right / scale,
          box.bottom / scale,
        ),
        at: Offset(x, y),
      );
      x += box.width;
      right = max(right, x);
      shelf = max(shelf, box.height);
    }
    return PiecePlan._(Size(right, y + shelf), scale, slots, draw);
  }

  /// Whether there is nothing to keep.
  bool get isEmpty => size.isEmpty;

  /// Draws the sheet.
  void drawSheet(Canvas canvas) => _draw(PieceCanvas._sheet(canvas, this));
}

enum _Does { measure, sheet, play }

/// What holds of the drawing inside one piece as it is measured.
class _Frame {
  var at = Matrix4.identity();
  Rect? clip;
  Rect bounds = Rect.zero;
  final _kept = <(Matrix4, Rect?)>[];

  void save() => _kept.add((at.clone(), clip));
  void restore() {
    if (_kept.isEmpty) return;
    final (was, clipped) = _kept.removeLast();
    at = was;
    clip = clipped;
  }

  void add(Rect r) {
    var b = MatrixUtils.transformRect(at, r);
    if (clip case final c?) b = b.intersect(c);
    if (b.width <= 0 || b.height <= 0) return;
    bounds = bounds.isEmpty ? b : bounds.expandToInclude(b);
  }
}

/// The canvas of a tile whose pieces are on a sheet: it lays those out from the
/// sheet, and passes on all else. It also makes the sheet: the same drawing is
/// gone through once to measure its pieces and once to draw them.
class PieceCanvas implements Canvas {
  /// Passes on to [to], with the pieces of [plan] from the sheet that [sheet]
  /// paints with, [room] pixels in from its corner.
  PieceCanvas.play(Canvas to, PiecePlan plan, Paint sheet, double room)
    : this._(_Does.play, to, plan, sheet, room);
  PieceCanvas._measure() : this._(_Does.measure, null, null, null, 0);
  PieceCanvas._sheet(Canvas to, PiecePlan plan)
    : this._(_Does.sheet, to, plan, null, 0);
  PieceCanvas._(this._does, this._to, this._plan, this._paint, this._room);

  final _Does _does;
  final Canvas? _to;
  final PiecePlan? _plan;
  final Paint? _paint;
  final double _room;

  /// Whether the first moving thing has come: what is drawn before it is no
  /// piece (it is in the still part of the tile).
  var begun = false;

  /// How often the drawing has asked how far the move is.
  var _asks = 0;

  /// The drawing asks how far the move is.
  void asked() {
    begun = true;
    _asks++;
  }

  // the pieces are told apart by their turn, inside the one that holds them
  var _in = 0, _next = 1;

  final _found = <(int, Rect)>[];
  final _frames = <_Frame>[];

  /// Whether what is drawn now goes on the sheet.
  var _inks = false;

  // what is to be laid out with the next call
  final _xy = <double>[], _uv = <double>[];
  final _tints = <int>[];

  /// A piece: [live] draws it where it stands, [body] as it lies at rest.
  /// [move] is how it has moved, [seen] how far it shows; not [shown], nothing
  /// of it does.
  void piece(
    Matrix4? move,
    double seen,
    bool shown,
    void Function() live,
    void Function() body,
  ) {
    if (!begun) {
      if (shown) live();
      return;
    }
    final id = _in * 512 + _next++;
    void inside(void Function() draw) {
      final outer = _in, next = _next;
      _in = id;
      _next = 1;
      draw();
      _in = outer;
      _next = next;
    }

    switch (_does) {
      case _Does.measure:
        final frame = _Frame();
        final asks = _asks, found = _found.length;
        _frames.add(frame);
        inside(body);
        _frames.removeLast();
        if (_asks == asks) {
          // (what is inside moves with it)
          _found.length = found;
          _found.add((id, frame.bounds));
        }
        if (_frames.lastOrNull case final outer?) {
          outer
            ..save()
            ..at.multiply(move ?? Matrix4.identity())
            ..add(frame.bounds)
            ..restore();
        }
      case _Does.sheet:
        // (a piece in a piece that is being drawn is a part of it)
        if (_inks) return live();
        final slot = _plan!._slots[id];
        if (slot == null) return inside(body);
        final from = slot.from;
        if (from == null) return;
        final scale = _plan.scale, to = _to!;
        to
          ..save()
          ..translate(slot.at.dx, slot.at.dy)
          ..clipRect(Offset.zero & from.size * scale, doAntiAlias: false)
          ..scale(scale)
          ..translate(-from.left, -from.top);
        _inks = true;
        inside(body);
        _inks = false;
        to.restore();
      case _Does.play:
        if (!shown) return;
        final slot = _plan!._slots[id];
        if (slot == null) return inside(live);
        final from = slot.from;
        if (from != null) _lay(from, slot.at, move, seen);
    }
  }

  void _lay(Rect from, Offset at, Matrix4? move, double seen) {
    final k = _plan!.scale;
    final l = _room + at.dx, t = _room + at.dy;
    final r = l + from.width * k, b = t + from.height * k;
    void corner(Offset o, double u, double v) {
      final p = move == null ? o : MatrixUtils.transformPoint(move, o);
      _xy
        ..add(p.dx)
        ..add(p.dy);
      _uv
        ..add(u)
        ..add(v);
      _tints.add((seen.clamp(0.0, 1.0) * 255).round() << 24 | 0xFFFFFF);
    }

    corner(from.topLeft, l, t);
    corner(from.topRight, r, t);
    corner(from.bottomRight, r, b);
    corner(from.bottomLeft, l, b);
  }

  /// Draws the pieces laid out so far, all in one call.
  void flush() {
    if (_tints.isEmpty) return;
    final n = _tints.length ~/ 4;
    final corners = Uint16List(n * 6);
    for (var i = 0; i < n; i++) {
      for (final (j, c) in const [0, 1, 2, 0, 2, 3].indexed) {
        corners[i * 6 + j] = i * 4 + c;
      }
    }
    final vertices = Vertices.raw(
      VertexMode.triangles,
      Float32List.fromList(_xy),
      textureCoordinates: Float32List.fromList(_uv),
      colors: Int32List.fromList(_tints),
      indices: corners,
    );
    _xy.clear();
    _uv.clear();
    _tints.clear();
    _to!.drawVertices(vertices, BlendMode.modulate, _paint!);
    vertices.dispose();
  }

  // ---- what a tile is drawn with ----

  /// Where a drawing call goes: null for nowhere.
  Canvas? get _out => switch (_does) {
    _Does.measure => null,
    _Does.sheet => _inks ? _to : null,
    _Does.play => _to,
  };

  void _put(void Function(Canvas c) set, [void Function(_Frame f)? measure]) {
    if (_does == _Does.play) flush();
    if (_out case final out?) set(out);
    if (measure != null && _frames.isNotEmpty) measure(_frames.last);
  }

  @override
  void save() => _put((c) => c.save(), (f) => f.save());
  @override
  void saveLayer(Rect? bounds, Paint paint) =>
      _put((c) => c.saveLayer(bounds, paint), (f) => f.save());
  @override
  void restore() => _put((c) => c.restore(), (f) => f.restore());
  @override
  void translate(double dx, double dy) => _put(
    (c) => c.translate(dx, dy),
    (f) => f.at.translateByDouble(dx, dy, 0, 1),
  );
  @override
  void scale(double sx, [double? sy]) => _put(
    (c) => c.scale(sx, sy),
    (f) => f.at.scaleByDouble(sx, sy ?? sx, 1, 1),
  );
  @override
  void rotate(double radians) =>
      _put((c) => c.rotate(radians), (f) => f.at.rotateZ(radians));
  @override
  void transform(Float64List matrix4) => _put(
    (c) => c.transform(matrix4),
    (f) => f.at.multiply(Matrix4.fromFloat64List(matrix4)),
  );

  @override
  void clipPath(Path path, {bool doAntiAlias = true}) =>
      _put((c) => c.clipPath(path, doAntiAlias: doAntiAlias), (f) {
        // (one that leaves out a middle still lies within its bounds)
        final r = MatrixUtils.transformRect(f.at, path.getBounds());
        f.clip = f.clip?.intersect(r) ?? r;
      });

  /// What [paint] adds round a path: half its line, and a pointed corner.
  static double _past(Paint paint) => paint.style == PaintingStyle.stroke
      ? paint.strokeWidth * (paint.strokeJoin == StrokeJoin.round ? .5 : 1.5)
      : 0;

  @override
  void drawPath(Path path, Paint paint) => _put(
    (c) => c.drawPath(path, paint),
    (f) => f.add(path.getBounds().inflate(_past(paint))),
  );
  @override
  void drawRect(Rect rect, Paint paint) => _put(
    (c) => c.drawRect(rect, paint),
    (f) => f.add(rect.inflate(_past(paint))),
  );

  /// No tile is drawn with anything else.
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
