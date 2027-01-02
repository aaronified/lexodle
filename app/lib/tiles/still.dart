/// Finished tiles kept as images.
///
/// A tile is a few dozen paths, clips and materials. Its painter runs once, but
/// what it drew is drawn again by the graphics chip at every frame that moves
/// it: a quartet scrolling is up to 180 tiles of it, sixty times a second or
/// more. So a tile at rest is drawn once into an image of its own, at the
/// screen's own resolution, and from then on it is one image to copy. Of a tile
/// that is changing colour, what stays put is such an image too, made ready as
/// the guess is made, and so is a sheet of the pieces that move (see
/// pieces.dart): a frame only says where each of them is.
library;

import 'dart:async';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';

import '../app_log.dart';
import 'pieces.dart';
import 'textures.dart';

/// One finished drawing of [size], the same for as long as its key is: first as
/// the picture of its strokes, then as an image. It tells its listeners when
/// the image has come.
class Still extends ChangeNotifier {
  Still._(this._key, this.size, this.scale, this._draw, this._reach);

  /// The sheet of the pieces that [moves] draws, for a tile of [_tile] pixels a
  /// side: how large it is is worked out only as it is made.
  Still._sheet(
    this._key,
    double this._tile,
    void Function(PieceCanvas canvas) this._moves,
  ) : size = Size.zero,
      scale = 1,
      _reach = 0;

  double? _tile;
  void Function(PieceCanvas canvas)? _moves;
  PiecePlan? _plan;
  Paint? _sheetPaint;

  final Object _key;
  Size size;

  /// Physical pixels to a logical one.
  final double scale;
  late final void Function(Canvas canvas) _draw;

  /// How far past its box it draws, when that is more than a design does.
  final double _reach;

  ui.Picture? _picture;
  ui.Image? _image;

  /// Where between two physical pixels the image has the tile's corner.
  Offset _phase = Offset.zero;

  /// How many materials had come when it was drawn without one it needs; null
  /// when it lacks none.
  int? _lacksAt;
  var _failed = false;

  /// Who shows it, and how it lay on the screen when it was last looked at.
  _ShowsStill? _shown;
  Object? _lay;

  /// When a turning tile last asked for it: null for one that was only shown,
  /// which goes with its screen.
  int? _usedAt;

  /// Whether it is an image by now.
  bool get isImage => _image != null;

  /// Whether it is all there is to draw: false for the part of a moving tile
  /// that stays put. Told as it is drawn, and asking draws it: a face taken up
  /// in mid-move, with nothing made ready, must not pass for one at rest.
  bool get whole {
    if (_whole == null) _drawn();
    return _whole ?? true;
  }

  set whole(bool v) => _whole = v;
  bool? _whole;

  /// Room around the tile, in physical pixels: some designs reach past it, and
  /// the corner is up to a pixel in.
  int get _room => _tile != null
      ? 1
      : (max(max(size.shortestSide * .16, 4), _reach) * scale).ceil() + 1;

  (int, int) get _pixels => (
    (size.width * scale).ceil() + 2 * _room,
    (size.height * scale).ceil() + 2 * _room,
  );

  int get _bytes => _pixels.$1 * _pixels.$2 * 4;

  static final _paint = Paint()..filterQuality = FilterQuality.low;

  /// Draws it with its corner at the origin. [phase] is where between two
  /// pixels that is, null when the tile is turned or scaled just now.
  void paint(Canvas canvas, [Offset? phase = Offset.zero]) {
    final tiles = StillTiles.instance.._used(this);
    if (_image case final image?) {
      final (w, h) = _pixels;
      final from = Offset(_room + _phase.dx, _room + _phase.dy) / scale;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
        // one pixel of it is one pixel of the screen
        Rect.fromLTWH(-from.dx, -from.dy, w / scale, h / scale),
        _paint,
      );
      if (phase != null && !_near(phase, _phase)) tiles._ask(this);
      return;
    }
    final picture = _drawn();
    canvas.drawPicture(picture);
    if (_lacksAt == null && !_failed) tiles._ask(this);
  }

  /// Less than a tenth of a pixel apart, the last and the first being so too.
  static bool _near(Offset a, Offset b) {
    double d(double x) => (x - x.roundToDouble()).abs();
    return d(a.dx - b.dx) < .1 && d(a.dy - b.dy) < .1;
  }

  /// [to] with the pieces of this sheet, or null while there is no image of it:
  /// they are drawn live then.
  PieceCanvas? over(Canvas to) {
    StillTiles.instance._used(this, turning: true);
    final plan = _plan, image = _image;
    if (plan == null || image == null) {
      StillTiles.instance._needed(this);
      return null;
    }
    final paint = _sheetPaint ??= Paint()
      ..shader = ui.ImageShader(
        image,
        TileMode.clamp,
        TileMode.clamp,
        Matrix4.identity().storage,
        filterQuality: FilterQuality.low,
      );
    return PieceCanvas.play(to, plan, paint, _room.toDouble());
  }

  /// It could not be drawn from: it is not tried again.
  void fail() {
    _failed = true;
    _release();
  }

  /// Works out a sheet, when that has not been done; whether there is anything
  /// to make an image of.
  bool _planned() {
    final moves = _moves;
    if (moves == null) return true;
    if (_failed) return false;
    try {
      if (_plan == null) {
        final plan = _plan = PiecePlan(_tile!, moves);
        size = plan.size;
        _draw = plan.drawSheet;
      }
      return !_plan!.isEmpty;
    } catch (e) {
      _failed = true;
      appLog.w('tiles', 'a sheet could not be planned: ${e.runtimeType}');
      return false;
    }
  }

  /// The picture of its strokes.
  ui.Picture _drawn() {
    final images = TileImages.instance;
    if (_lacksAt != null && _lacksAt != images.arrived) {
      _picture?.dispose();
      _picture = null;
    }
    if (_picture case final picture?) return picture;
    final lacked = images.lacked, arrived = images.arrived;
    final recorder = ui.PictureRecorder();
    _draw(Canvas(recorder));
    _lacksAt = images.lacked == lacked ? null : arrived;
    return _picture = recorder.endRecording();
  }

  /// Whether it lies as it did when last asked, so that it can be kept.
  bool _lies() {
    final lay = _shown?.lay;
    if (lay == null) return false;
    final same = lay == _lay;
    _lay = lay;
    return same;
  }

  Future<void> _toImage() async {
    final phase = _shown?.phase ?? Offset.zero;
    if (_image != null && _near(phase, _phase)) return;
    ui.Picture? placed;
    StillTiles.instance._making++;
    try {
      final picture = _drawn();
      if (_lacksAt != null) return;
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
        ..translate(_room + phase.dx, _room + phase.dy)
        ..scale(scale)
        ..drawPicture(picture);
      placed = recorder.endRecording();
      final (w, h) = _pixels;
      final image = await placed.toImage(w, h);
      // (let go meanwhile)
      if (!identical(picture, _picture)) return image.dispose();
      _release();
      _image = image;
      _phase = phase;
    } catch (e) {
      _failed = true;
      appLog.w('tiles', 'a tile could not be kept: ${e.runtimeType}');
    } finally {
      StillTiles.instance._making--;
      placed?.dispose();
    }
  }

  /// Lets go of what it holds; the next [paint] draws it again. (What is on
  /// screen already keeps its own hold of the pixels.)
  void _release() {
    _sheetPaint?.shader?.dispose();
    _sheetPaint = null;
    _picture?.dispose();
    _image?.dispose();
    _picture = _image = null;
    _lacksAt = null;
  }

  void _tell() => notifyListeners();
}

/// The finished tiles of the app: those on screen, and the latest of the others
/// up to [spare].
class StillTiles with WidgetsBindingObserver {
  StillTiles._();
  static final instance = StillTiles._();

  /// Whether they become images; a test turns it off for the whole run, as an
  /// image comes only in real time (test/flutter_test_config.dart).
  static bool images = true;

  /// The most all the images may take: a quartet with every row open is 14 MB
  /// on a usual phone and 25 on the sharpest. What does not fit is drawn stroke
  /// by stroke.
  static int most = 40 << 20;

  /// The most the images of tiles that are not on screen may take; twice that
  /// just after a tile turned, and what one turning now is made of is kept.
  static int spare = 6 << 20;

  /// For how long, in milliseconds, what a turning tile is made of is kept
  /// whatever it takes (up to [most]). A tile asks for it as its row is guessed,
  /// and then only as it turns: more than a whole row takes (`Flips.rowMax`).
  static const _turning = 600;

  /// How many tiles become images between two frames.
  static const _batch = kIsWeb ? 3 : 8;

  /// And how many while tiles are turning (see [soon]).
  static const _atOnce = kIsWeb ? 2 : 4;

  final _kept = <Object, Still>{};
  final _asked = <Still>{};
  var _busy = false, _trims = false, _observes = false;

  /// What the images take now, and how many tiles are kept.
  int get bytes =>
      _kept.values.fold(0, (n, s) => n + (s.isImage ? s._bytes : 0));
  int get length => _kept.length;

  /// How many images are being made now: a test waits for them, however busy
  /// the machine it runs on.
  @visibleForTesting
  int get making => _making;
  var _making = 0;

  /// The drawing [key] names: all that it depends on. [draw] makes it, in a box
  /// of [size].
  Still of(
    Object key,
    Size size,
    double scale,
    void Function(Canvas canvas) draw, {
    double reach = 0,
  }) {
    final whole = (key, size, scale);
    return _kept[whole] ??= Still._(whole, size, scale, draw, reach);
  }

  /// The sheet [key] names, of the pieces that [moves] draws in the 100 unit box
  /// of a tile of [side] (see [PieceCanvas]).
  Still sheet(
    Object key,
    double side,
    double scale,
    void Function(PieceCanvas canvas) moves,
  ) {
    final whole = (key, side, scale);
    return _kept[whole] ??= Still._sheet(whole, side * scale, moves);
  }

  /// Puts [s] last in line to be let go.
  void _used(Still s, {bool turning = false}) {
    if (turning) s._usedAt = _now;
    _kept.remove(s._key);
    _kept[s._key] = s;
  }

  /// The time of the latest frame, in milliseconds.
  static int get _now =>
      SchedulerBinding.instance.currentSystemFrameTimeStamp.inMilliseconds;

  final _first = <Still>{}, _soon = <Still>{}, _later = <Still>{};
  var _hurries = false;

  /// Draws [s] and makes it an image as soon as can be, whoever shows it and
  /// however it will lie: a few at each frame, so that they do not cost the
  /// frames they are to save. With [later], once all the others are made.
  void soon(Still s, {bool later = false}) {
    _used(s, turning: true);
    if (s.isImage) return;
    if (!images || s._failed) {
      // (a sheet is of use only as an image)
      if (s._moves == null && !later) s._drawn();
      return;
    }
    for (final waiting in [_first, _soon, _later]) {
      if (waiting.contains(s)) return;
    }
    (later ? _later : _soon).add(s);
    _start();
  }

  /// [s] is wanted now: it goes before those whose tile still waits its turn.
  /// (A tile that turned at once never asked for it before.)
  void _needed(Still s) {
    if (!images || s._failed || _first.contains(s)) return;
    _soon.remove(s);
    _later.remove(s);
    _first.add(s);
    _start();
  }

  void _start() {
    if (_hurries) return;
    _hurries = true;
    unawaited(_hurry());
  }

  Future<void> _hurry() async {
    Set<Still>? next() => [
      _first,
      _soon,
      _later,
    ].where((waiting) => waiting.isNotEmpty).firstOrNull;
    try {
      for (var from = next(); from != null; from = next()) {
        final few = from.take(_atOnce).toList();
        from.removeAll(few);
        await Future.wait([
          for (final s in few)
            if (s._planned() && bytes + s._bytes <= most) s._toImage(),
        ]);
        await WidgetsBinding.instance.endOfFrame;
      }
      _trim();
    } catch (e) {
      appLog.w('tiles', 'the tiles could not be made ready: ${e.runtimeType}');
    } finally {
      _hurries = false;
    }
  }

  void _ask(Still s) {
    if (!images || s._shown == null || !_asked.add(s)) return;
    s._lay = null;
    if (_busy) return;
    _busy = true;
    unawaited(_work());
  }

  Future<void> _work() async {
    try {
      while (_asked.isNotEmpty) {
        await WidgetsBinding.instance.endOfFrame;
        _asked.removeWhere((s) => s._shown == null);
        // one that is still moving waits until it has come to rest
        final fit = <Still>[];
        var room = most - bytes;
        for (final s in _asked.where((s) => s._lies()).toList()) {
          if (fit.length == _batch) break;
          _asked.remove(s);
          // (one that does not fit stays strokes, and is asked for again when
          // it is painted next)
          if (s.isImage || (room -= s._bytes) >= 0) fit.add(s);
        }
        await Future.wait([for (final s in fit) s._toImage()]);
        for (final s in fit) {
          if (s.isImage) s._tell();
        }
      }
      _trim();
    } catch (e) {
      appLog.w('tiles', 'the tiles could not be kept: ${e.runtimeType}');
    } finally {
      _busy = false;
    }
  }

  /// A tile has left the screen: see, once the frame is over, what to let go.
  void _left() {
    if (_trims) return;
    _trims = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _trims = false;
      _trim();
    });
  }

  void _trim() {
    if (!_observes) {
      _observes = true;
      WidgetsBinding.instance.addObserver(this);
    }
    // from the one used last to the one used first
    var free = 0, others = 0;
    for (final s in _kept.values.toList().reversed) {
      if (s._shown != null) continue;
      free += s.isImage ? s._bytes : 0;
      others++;
      final at = s._usedAt;
      final ago = at == null ? null : _now - at;
      // (its tile turns, or is about to: it would only have to be made again)
      if (ago != null && ago < _turning) continue;
      final inUse = ago != null && ago < 1000;
      if (free > (inUse ? 2 * spare : spare) || others > 400) _drop(s);
    }
  }

  void _drop(Still s) {
    _kept.remove(s._key);
    _asked.remove(s);
    _first.remove(s);
    _soon.remove(s);
    _later.remove(s);
    s._release();
  }

  /// Lets go of all that is not on screen.
  @override
  void didHaveMemoryPressure() {
    for (final s in _kept.values.toList()) {
      if (s._shown == null) _drop(s);
    }
  }

  /// Forgets everything (for tests).
  @visibleForTesting
  void reset() {
    for (final s in _kept.values.toList()) {
      _drop(s);
    }
    _asked.clear();
    _first.clear();
    _soon.clear();
    _later.clear();
    _busy = _trims = _hurries = false;
  }
}

/// Whether [m] moves what it is given, and does nothing else to it.
bool _isShift(List<double> m) =>
    (m[0] - 1).abs() < 1e-6 &&
    (m[5] - 1).abs() < 1e-6 &&
    m[1] == 0 &&
    m[4] == 0 &&
    m[3] == 0 &&
    m[7] == 0;

/// What [painter] draws, kept as [still]; or while the tile is changing, with
/// no [still], what [painter] draws of it over [under].
class StillBox extends LeafRenderObjectWidget {
  const StillBox({
    super.key,
    required this.painter,
    this.still,
    this.under,
    this.stretches = false,
  });
  final CustomPainter painter;
  final Still? still, under;

  /// Whether what [painter] draws in a box of another size is the same drawing
  /// stretched: [still] then does for that box too (a row that opens).
  final bool stretches;

  @override
  RenderStill createRenderObject(BuildContext context) =>
      RenderStill(painter, still, under, stretches: stretches);

  @override
  void updateRenderObject(BuildContext context, RenderStill renderObject) =>
      renderObject.show(painter, still, under, stretches: stretches);
}

/// What shows a [Still]: it is painted again when the image comes, and says how
/// it lies on the screen.
mixin _ShowsStill on RenderBox {
  Still? _still;

  void _take(Still? still) {
    if (identical(still, _still)) return;
    if (attached) _leave();
    _still = still;
    if (attached) _come();
  }

  void _come() {
    _still?.addListener(markNeedsPaint);
    _still?._shown = this;
  }

  void _leave() {
    final still = _still;
    if (still == null) return;
    still.removeListener(markNeedsPaint);
    if (!identical(still._shown, this)) return;
    still._shown = null;
    StillTiles.instance._left();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _come();
  }

  @override
  void detach() {
    _leave();
    super.detach();
  }

  /// Where its corner is between two physical pixels; null when it is turned or
  /// scaled.
  Offset? get phase {
    final m = getTransformTo(null).storage;
    if (!_isShift(m)) return null;
    final scale = _still?.scale ?? 1;
    final x = m[12] * scale, y = m[13] * scale;
    return Offset(x - x.floorToDouble(), y - y.floorToDouble());
  }

  /// How it lies on the screen, to see whether it moves.
  Object? get lay {
    if (!attached || !hasSize) return null;
    int q(double v) => (v * 32).round();
    if (phase case final p?) return (q(p.dx), q(p.dy));
    final m = getTransformTo(null).storage;
    return (q(m[0]), q(m[1]), q(m[4]), q(m[5]), q(m[12]), q(m[13]));
  }
}

class RenderStill extends RenderBox with _ShowsStill {
  RenderStill(
    this._painter,
    Still? still,
    this._under, {
    bool stretches = false,
  }) : _stretches = stretches {
    _still = still;
  }
  CustomPainter _painter;
  Still? _under;
  bool _stretches;

  void show(
    CustomPainter painter,
    Still? still,
    Still? under, {
    bool stretches = false,
  }) {
    _stretches = stretches;
    final again = still == null
        ? _still != null ||
              !identical(under, _under) ||
              painter.shouldRepaint(_painter)
        : !identical(still, _still);
    _under = under;
    _take(still);
    _painter = painter;
    if (again) markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    // (a design is drawn without a material that is still loading)
    TileImages.instance.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    TileImages.instance.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool hitTestSelf(Offset position) => true;

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    final still = _still;
    // (a row that is opening or closing is another height at each frame)
    if (still != null && still.size == size) {
      still.paint(canvas, phase);
    } else if (still != null && _stretches) {
      canvas.scale(
        size.width / still.size.width,
        size.height / still.size.height,
      );
      // (it is not at rest for a while: its image must not wait for that)
      StillTiles.instance.soon(still);
      still.paint(canvas, null);
    } else {
      _under?.paint(canvas, null);
      _painter.paint(canvas, size);
    }
    canvas.restore();
  }
}

/// A [text] with blurred shadows, kept as an image as a tile is: the graphics
/// chip blurs each shadow again at every frame of anything that moves on the
/// screen, which on a keyboard of ringed letters is over two hundred blurs.
/// [reach] is how far the shadows go past the text.
class StillText extends SingleChildRenderObjectWidget {
  const StillText({super.key, required this.reach, required Text text})
    : super(child: text);
  final double reach;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderStillText(reach, MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderStillText renderObject) =>
      renderObject
        ..reach = reach
        ..scale = MediaQuery.devicePixelRatioOf(context);
}

class RenderStillText extends RenderProxyBox with _ShowsStill {
  RenderStillText(this._reach, this._scale);

  double _reach, _scale;
  set reach(double v) {
    if (v == _reach) return;
    _reach = v;
    markNeedsPaint();
  }

  set scale(double v) {
    if (v == _scale) return;
    _scale = v;
    markNeedsPaint();
  }

  /// Its own, and another with each layout (a font that has come): no two of
  /// them on the screen share an image, which fits one place between pixels.
  Object _id = Object();

  @override
  void performLayout() {
    super.performLayout();
    _id = Object();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child is! RenderParagraph) return super.paint(context, offset);
    _take(
      StillTiles.instance.of(
        (_id, child.text),
        size,
        _scale,
        (canvas) => child.paint(_OnCanvas(canvas), Offset.zero),
        reach: _reach,
      ),
    );
    final canvas = context.canvas;
    canvas.save();
    canvas.translate(offset.dx, offset.dy);
    _still!.paint(canvas, phase);
    canvas.restore();
  }
}

/// Lets a text paint on a canvas of one's own.
class _OnCanvas extends PaintingContext {
  _OnCanvas(this.canvas) : super(ContainerLayer(), Rect.largest);

  @override
  final Canvas canvas;
}

/// Puts [child] on a whole physical pixel, however far what holds it has been
/// scrolled, so that the tiles in it lie between the pixels as they did when
/// they were kept, and stay sharp.
class OnPixel extends SingleChildRenderObjectWidget {
  const OnPixel({super.key, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderOnPixel(MediaQuery.devicePixelRatioOf(context));

  @override
  void updateRenderObject(BuildContext context, RenderOnPixel renderObject) =>
      renderObject.scale = MediaQuery.devicePixelRatioOf(context);
}

/// The boards a scroll view holds: a scroll moves them as they are, and paints
/// none of them again.
class StillBoards extends StatelessWidget {
  const StillBoards({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      OnPixel(child: RepaintBoundary(child: child));
}

class RenderOnPixel extends RenderProxyBox {
  RenderOnPixel(this._scale);
  double _scale;
  set scale(double v) {
    if (v == _scale) return;
    _scale = v;
    markNeedsPaint();
  }

  /// From where it was put to the nearest pixel.
  Offset _shift = Offset.zero;

  @override
  void paint(PaintingContext context, Offset offset) {
    double off(double v) => (v * _scale).roundToDouble() / _scale - v;
    final m = getTransformTo(null).storage;
    // (nothing to gain while it is turned or scaled)
    _shift = _isShift(m) ? Offset(off(m[12]), off(m[13])) : Offset.zero;
    super.paint(context, offset + _shift);
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    super.applyPaintTransform(child, transform);
    transform.translateByDouble(_shift.dx, _shift.dy, 0, 1);
  }
}
