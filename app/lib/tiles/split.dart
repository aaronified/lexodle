/// A drawing in two: what stays as it is through a move, and what moves.
library;

import 'dart:typed_data';
import 'dart:ui';

/// A canvas that passes on only the part of a drawing before, or only the part
/// after, the moment it is [cut]. The clips and the turns in force at the cut
/// hold for the second part as they did for the first, so the two drawn one
/// over the other are the whole.
class SplitCanvas implements Canvas {
  SplitCanvas(this._to, {required this.after});
  final Canvas _to;

  /// Whether it passes on what comes after the cut, not what comes before.
  final bool after;

  var _isCut = false;

  /// Whether the drawing has come to the cut.
  bool get isCut => _isCut;

  /// What is in force so far, for the second part: a null opens a level.
  final _state = <void Function(Canvas c)?>[];

  bool get _open => _isCut == after;

  void cut() {
    if (_isCut) return;
    if (!after) {
      // what is open is closed: nothing more comes
      for (var i = _levels; i > 1; i--) {
        _to.restore();
      }
      _isCut = true;
      return;
    }
    _isCut = true;
    for (final s in _state) {
      s == null ? _to.save() : s(_to);
    }
    _state.clear();
  }

  void _put(void Function(Canvas c) set) {
    if (_open) set(_to);
    if (after && !_isCut) _state.add(set);
  }

  int _levels = 1;

  @override
  void save() {
    _levels++;
    if (_open) _to.save();
    if (after && !_isCut) _state.add(null);
  }

  @override
  void saveLayer(Rect? bounds, Paint paint) {
    _levels++;
    if (_open) _to.saveLayer(bounds, paint);
    // (a layer the cut falls in is a plain level for what comes after)
    if (after && !_isCut) _state.add(null);
  }

  @override
  void restore() {
    if (_levels <= 1) return;
    _levels--;
    if (after && !_isCut) {
      _state.length = _state.lastIndexOf(null);
      return;
    }
    if (_open) _to.restore();
  }

  @override
  void restoreToCount(int count) {
    while (_levels > count && _levels > 1) {
      restore();
    }
  }

  @override
  int getSaveCount() => _levels;

  @override
  void translate(double dx, double dy) => _put((c) => c.translate(dx, dy));
  @override
  void scale(double sx, [double? sy]) => _put((c) => c.scale(sx, sy));
  @override
  void rotate(double radians) => _put((c) => c.rotate(radians));
  @override
  void transform(Float64List matrix4) => _put((c) => c.transform(matrix4));
  @override
  void clipPath(Path path, {bool doAntiAlias = true}) =>
      _put((c) => c.clipPath(path, doAntiAlias: doAntiAlias));

  @override
  void drawPath(Path path, Paint paint) {
    if (_open) _to.drawPath(path, paint);
  }

  @override
  void drawRect(Rect rect, Paint paint) {
    if (_open) _to.drawRect(rect, paint);
  }

  /// The pieces of a tile, from their sheet (see pieces.dart).
  @override
  void drawVertices(Vertices vertices, BlendMode blendMode, Paint paint) {
    if (_open) _to.drawVertices(vertices, blendMode, paint);
  }

  /// No tile is drawn with anything else.
  @override
  Object? noSuchMethod(Invocation i) => super.noSuchMethod(i);
}
