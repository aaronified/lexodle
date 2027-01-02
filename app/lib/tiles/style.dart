/// A tile style: what one of the 28 designs draws, and how it moves when a
/// colour is assigned or removed.
///
/// A style file gives a list of [TileStyle]s (`stylesA`, `stylesB`, `stylesC`);
/// the registry picks them up by [number]. What the framework does, so a style
/// does not: the letter and the colour-blind bar or ring (placed by [letter]),
/// the flip (timing, stagger, reduced motion), the sounds, the material over
/// coloured fills and the quieting of a busy style (both in `TileCanvas`), and
/// the overlays (lock, dots, bulb, cursor).
library;

import 'package:flutter/material.dart';

import '../logic.dart';
import 'face.dart';
import 'ids.dart';
import 'motion.dart';

export '../logic.dart' show Mark;
export 'draw.dart';
export 'face.dart';
export 'motion.dart';

/// Where a face's letter sits, in the 100 unit box: [y] its middle, [size] its
/// font size, [markY] the middle of the colour-blind bar or ring, and [patch]
/// a chip of the tile's colour behind the mark.
@immutable
class TileLetter {
  const TileLetter({
    this.y = 50,
    this.size = 50,
    this.markY = 82,
    this.patch = false,
    this.tilt = 0,
  });

  /// Degrees the letter hangs about the tile's middle, with its body.
  final double tilt;
  final double y, size, markY;
  final bool patch;
}

/// A change of a tile's colour in progress, for a style that does more than
/// turn over.
class TileChange {
  const TileChange({
    required this.t,
    required this.quick,
    required this.from,
    required this.to,
    required this.face,
    this.moving,
  });

  /// How far the change is, 0 to 1, over the flip's time.
  final double t;

  /// By hand (160 ms) rather than a reveal (250 ms).
  final bool quick;

  /// The face before and after. [to.mark] is null when a colour is removed.
  final TileFace from, to;

  bool get removing => to.blank;

  /// The widget of a face: its body and, unless [letter] is false, the letter
  /// and its mark. [body] false gives the letter alone.
  final Widget Function(TileFace f, {bool body, bool letter}) face;

  /// What [TileStyle.paintChange] draws at [t], filling its parent; null for a
  /// style that has none.
  final Widget? moving;
}

abstract class TileStyle {
  const TileStyle();

  /// 0 (plain) to 28, as in [tileStyleNames].
  int get number;
  String get name => tileStyleNames[number];

  /// The material laid over its coloured fills (an image of
  /// `assets/tiles/textures`), or null.
  String? get material => null;

  /// Whether what is drawn inside stays far weaker than the letter.
  bool get busy => false;

  /// Whether its coloured face is drawn in loose parts, or as less than its
  /// whole: its outline is then that of the unassigned face (see contour.dart).
  bool get loose => false;

  /// Whether the tile turns over (the app's flip) as its colour changes; false
  /// when [change] does its own turning (split flap).
  bool get turnsOver => true;

  /// Where the letter is on a face; an unassigned face has it where the
  /// coloured one has, unless the style says otherwise.
  TileLetter letter(TileFace f) => const TileLetter();

  /// The coloured face, without the letter.
  void paint(TileCanvas t);

  /// The unassigned face: the style's shape and material, not yet coloured.
  /// Nothing on it moves.
  void paintBlank(TileCanvas t);

  /// The move of the whole tile at [t] of a change to or from a colour; null
  /// for none.
  TileGesture? gesture(double t, {required bool quick, required Mark? to}) =>
      null;

  /// Whether it has a [paintChange].
  bool get paintsChange => false;

  /// What of a change lies over the old face, drawn at [t] of it on the canvas
  /// of the old face and on that of the new: nothing but pieces (see
  /// [TileCanvas.moved]), the same ones at every moment.
  void paintChange(TileCanvas from, TileCanvas to, double t) {}

  /// What is on show during a change; by default the old face, then the new
  /// one (the flip hides the switch).
  Widget change(TileChange c) => c.face(c.t < .5 ? c.from : c.to);
}
