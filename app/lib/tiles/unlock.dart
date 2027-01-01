/// What opens each style and texture: one achievement level each, earned in any
/// language (already earned opens at once). What was once open stays open
/// ([AppState.tilesOwned]). Plain, no texture and every font are free. In the Play version all of them also need the one-time purchase,
/// which opens [grantedStyles] and [grantedTextures] at once.
library;

import '../main.dart';
import '../store.dart';
import 'ids.dart';
import 'supporter.dart';

/// An achievement's id (achievements_catalogue.dart) and the level of it, from 0.
typedef TileUnlock = (String id, int level);

// How hard a level is: the games it takes, roughly. A win is three games in
// four; a day of a streak counts two; a feat that only some games do counts
// one game in that share. (The shares are estimates, see the table in
// test/tile_unlocks_test.dart.) Textures are the easiest (13 games at most);
// six styles are as easy, sprinkled in; the rest climb.
const styleUnlocks = <int, TileUnlock>{
  1: ('rescue_wins', 0),
  2: ('bits', 1),
  3: ('language_mastery', 0),
  4: ('daily_full_days', 1),
  5: ('chameleon', 1),
  6: ('lockdown_flawless', 1),
  7: ('quick', 1),
  8: ('relay_chain', 1),
  9: ('hint_free', 1),
  10: ('duo_twin', 1),
  11: ('mastermind_wins', 1),
  12: ('one_each', 1),
  13: ('liar_caught', 1),
  14: ('lockdown_wins', 1),
  15: ('blind_streak', 2),
  16: ('quartet_streak', 1),
  17: ('blitz_run', 1),
  18: ('geography_win_streak', 1),
  19: ('equation_wins', 1),
  20: ('blitz_clean', 1),
  21: ('quartet_wins', 0),
  22: ('blind_wins', 0),
  23: ('liar_wins', 0),
  24: ('languages', 1),
  25: ('relay_wins', 0),
  26: ('lengths', 0),
  27: ('rescue_fast', 2),
  28: ('blind_quick', 1),
};

const textureUnlocks = <String, TileUnlock>{
  'cotton': ('wins', 0),
  'linen': ('saved_words', 0),
  'canvas': ('collected', 0),
  'cardboard': ('modes_won', 0),
  'denim': ('dailies', 0),
  'wool': ('daily_streak', 0),
  'walnut': ('daily_day', 0),
  'leather': ('streak', 0),
  'granite': ('duo_wins', 0),
  'marble': ('noted_words', 0),
  'brushed metal': ('blitz_words', 0),
};

const grantedStyles = {21, 22};
const grantedTextures = {'cotton', 'linen'};

/// The achievement level that opens [u], for its title and description.
Achievement? unlockAchievement(TileUnlock u) =>
    achievementById(u.$1)?.atLevel(u.$2);

bool _open(String key, TileUnlock? u, bool granted, bool play) {
  if (u == null) return false;
  if (play) {
    if (!Supporter.owned) return false;
    if (granted) return true;
  }
  return appState.tilesOwned.contains(key) ||
      appState.earnedAnywhere(u.$1, u.$2);
}

bool styleOpen(int number, {bool play = playStore}) =>
    number == 0 ||
    _open(
      's$number',
      styleUnlocks[number],
      grantedStyles.contains(number),
      play,
    );

bool textureOpen(String name, {bool play = playStore}) =>
    name == noTexture ||
    _open('t$name', textureUnlocks[name], grantedTextures.contains(name), play);

/// A tile style or texture by its stored key: `s7`, `tdenim`.
typedef TileItem = ({int? style, String? texture});

TileItem tileItem(String key) => key.startsWith('s')
    ? (style: int.parse(key.substring(1)), texture: null)
    : (style: null, texture: key.substring(1));

TileUnlock? unlockOf(String key) {
  final i = tileItem(key);
  return i.style != null ? styleUnlocks[i.style] : textureUnlocks[i.texture];
}

bool tileOpen(String key, {bool play = playStore}) {
  final i = tileItem(key);
  return i.style != null
      ? styleOpen(i.style!, play: play)
      : textureOpen(i.texture!, play: play);
}

String tileName(String key) {
  final i = tileItem(key);
  return i.style != null ? tileStyleNames[i.style!] : i.texture!;
}

/// Every style and texture that has to be opened.
final lockableTiles = [
  for (final n in styleUnlocks.keys) 's$n',
  for (final t in textureUnlocks.keys) 't$t',
];

/// What is open and was not yet looked at.
List<String> newTiles({bool play = playStore}) => [
  for (final k in lockableTiles)
    if (tileOpen(k, play: play) && !appState.tilesSeen.contains(k)) k,
];

/// Puts the tile [key] into use.
void useTile(String key) {
  final i = tileItem(key);
  appState.setTileStyle(i.style ?? 0);
  if (i.texture != null) appState.setTileTexture(i.texture!);
  appState.markTilesSeen([key]);
}

/// What the count of an achievement's progress is a count of.
const _units = {
  'blind_streak': 'days',
  'quartet_streak': 'days',
  'daily_streak': 'days',
  'lockdown_flawless': 'games',
  'geography_win_streak': 'games',
  'hint_free': 'dailies',
  'dailies': 'dailies',
  'daily_day': 'dailies',
  'daily_full_days': 'days',
  'languages': 'languages',
  'lengths': 'lengths',
  'saved_words': 'words',
  'collected': 'words',
  'blitz_words': 'words',
  'streak': 'wins',
};

/// How far [u] is, for one that counts up; null for the others.
({int have, int need, String unit})? unlockProgress(TileUnlock u) {
  final a = achievementById(u.$1);
  if (a == null || !a.numbered) return null;
  final need = a.targetAt(u.$2);
  if (need <= 1) return null;
  final have = (appState.ach[a.id]?.value ?? 0).toInt();
  return (have: have.clamp(0, need), need: need, unit: _units[a.id] ?? 'other');
}

/// The locked tile nearest to opening, of those that have begun.
String? nextTile({bool play = playStore}) {
  String? best;
  var ratio = 0.0;
  for (final k in lockableTiles) {
    if (tileOpen(k, play: play)) continue;
    final p = unlockProgress(unlockOf(k)!);
    if (p != null && p.have / p.need > ratio) {
      best = k;
      ratio = p.have / p.need;
    }
  }
  return best;
}
