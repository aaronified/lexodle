/// The tiles' look in use: the player's choice, as far as it is open.
library;

import '../l10n/tr.dart' show uiLocale;
import '../main.dart';
import 'font_support.dart';
import 'ids.dart';
import 'registry.dart';
import 'style.dart';
import 'unlock.dart';

class TileLook {
  const TileLook(this.style, this.texture, this.font);

  /// The design, null for plain.
  final TileStyle? style;

  /// The texture of the plain tile ([noTexture] with a design).
  final String texture;
  final ({String family, String name, double scale}) font;

  /// Plain with no texture: the tiles are drawn as they always were.
  bool get bare => style == null && texture == noTexture;

  /// What the sound files of this look are called after.
  String get slug =>
      (style?.name ?? (bare ? 'plain' : texture)).replaceAll(' ', '_');

  /// The sounds of a row revealed in this look, to load before the first.
  List<String> get reveals => bare
      ? const ['tile1', 'tile2', 'tile3']
      : [for (final m in Mark.values) sound(m, quick: false)];

  /// The sound of a change to [to] (null: the colour is taken off), of a
  /// reveal or, [quick], by hand: `tile_<slug>_<g|y|x>[_q]` and
  /// `tile_<slug>_off_q` in assets/sounds.
  String sound(Mark? to, {required bool quick}) {
    final c = switch (to) {
      Mark.correct => 'g',
      Mark.present => 'y',
      Mark.absent => 'x',
      null => 'off',
    };
    return 'tile_${slug}_$c${quick || to == null ? '_q' : ''}';
  }
}

/// The id of the font drawn now: the one chosen, unless it lacks a letter of
/// the language of the words or of the interface. The choice stays stored for
/// other languages.
String get fontInUse =>
    fontFor(appState.tileFont, appState.lang, uiLocale.value.languageCode);

TileLook get tileLook {
  final n = appState.tileStyle;
  final style = n != 0 && styleOpen(n) ? tileStyles[n] : null;
  final tx = appState.tileTexture;
  return TileLook(
    style,
    n == 0 && textureOpen(tx) ? tx : noTexture,
    tileFonts[fontInUse]!,
  );
}
