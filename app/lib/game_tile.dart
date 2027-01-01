// A tile of a game's board, the same for a game of one board (game.dart) and
// of several (multi_game.dart): the hop of a winning row, the pop of a typed
// letter, the flip of a guess made, and the tile itself.
import 'package:flutter/material.dart';

import 'celebration.dart';
import 'flip_reveal.dart';
import 'lex.dart' show HintKind;
import 'logic.dart';
import 'motion.dart';
import 'ui.dart';

/// All that a tile of a board is made from, but what a tap on it does.
typedef GameTileSpec = ({
  /// The hop of the row that won, null for any other.
  Animation<double>? hop,
  int index,
  int count,
  Key? key,
  int? seed,
  double size,
  String ch,

  /// What the tile shows, a change of which turns it over: its mark, or its
  /// mark and whether its guess is made.
  Object? flip,

  /// Whether the tile is of the row being typed (a letter that comes pops).
  bool active,
  bool cursor,
  bool locked,
  bool fixed,
  bool helper,
  bool wrong,
  Mark? seen,
  bool missed,
  HintKind? hint,
  bool bad,
  bool squished,
  bool sounding,
  Duration flipDelay,
  Duration flipDuration,
  Object? epoch,

  /// Which tap the tile takes, if any: two tiles with the same one must do the
  /// same thing when tapped.
  Object? tap,
});

Mark? _markOf(Object? flip) => flip is (Mark?, bool) ? flip.$1 : flip as Mark?;

/// The tile of [spec], which [onTap] is a tap on.
Widget gameTile(GameTileSpec spec, VoidCallback? onTap) {
  assert((onTap == null) == (spec.tap == null));
  Widget face(Mark? mark) => MarkTile(
    spec.ch,
    key: spec.key,
    seed: spec.seed,
    mark: mark,
    size: spec.size,
    onTap: onTap,
    cursor: spec.cursor,
    locked: spec.locked,
    fixed: spec.fixed,
    helper: spec.helper,
    wrong: spec.wrong,
    seen: spec.seen,
    missed: spec.missed,
    hint: spec.hint,
    bad: spec.bad,
    squished: spec.squished,
  );
  return HopTile(
    hop: spec.hop,
    index: spec.index,
    count: spec.count,
    // a letter typed pops its tile; a guess made turns it over
    child: LetterPop(
      letter: spec.active ? spec.ch : '',
      child: FlipReveal(
        value: spec.flip,
        delay: spec.flipDelay,
        duration: spec.flipDuration,
        epoch: spec.epoch,
        markOf: _markOf,
        sounding: spec.sounding,
        builder: (context, v) => face(_markOf(v)),
      ),
    ),
  );
}

/// The tiles of the build before, each kept while what it is made from is the
/// same: the next build then hands the framework the very same widget, and the
/// framework skips it. A letter typed builds the tiles it changes and no
/// other. What a tap does is not compared, only which tap it is
/// ([GameTileSpec.tap]): it must do the same thing from one build to the
/// next (a method of the page's state on the tile's own place). The theme, the
/// text size and the look of the tiles still reach a kept tile, which depends
/// on them itself.
class GameTileReuse {
  final _made = <Object, (GameTileSpec, Widget)>{};

  /// The tile at [place] (its board, row and column).
  Widget call(Object place, GameTileSpec spec, VoidCallback? onTap) {
    if (_made[place] case (final from, final tile)? when from == spec) {
      return tile;
    }
    final tile = gameTile(spec, onTap);
    _made[place] = (spec, tile);
    return tile;
  }

  /// Forgets the tiles (a new game).
  void clear() => _made.clear();
}
