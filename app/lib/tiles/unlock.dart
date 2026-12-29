/// What opens each style and texture: one achievement level each, earned in any
/// language (already earned opens at once). Plain, no texture and every font
/// are free. In the Play version all of them also need the one-time purchase,
/// which opens [grantedStyles] and [grantedTextures] at once.
library;

import '../main.dart';
import '../store.dart';
import 'ids.dart';
import 'supporter.dart';

/// An achievement's id (store.dart) and the level of it, from 0.
typedef TileUnlock = (String id, int level);

const styleUnlocks = <int, TileUnlock>{
  1: ('learn_streak', 0),
  2: ('bits', 0),
  3: ('language_mastery', 0),
  4: ('daily_full_days', 0),
  5: ('chameleon', 1),
  6: ('lockdown_flawless', 1),
  7: ('quick', 1),
  8: ('skill_every', 0),
  9: ('hint_free', 0),
  10: ('lockdown_last_heart', 0),
  11: ('mastermind_wins', 0),
  12: ('one_each', 0),
  13: ('luck', 0),
  14: ('relay_chain', 0),
  15: ('blind_streak', 0),
  16: ('double_fire', 1),
  17: ('quartet_wins', 0),
  18: ('geography_win_streak', 0),
  19: ('equation_wins', 0),
  20: ('quartet_streak', 0),
  21: ('played', 0),
  22: ('blind_wins', 0),
  23: ('lockdown_wins', 0),
  24: ('languages', 0),
  25: ('relay_wins', 0),
  26: ('lengths', 0),
  27: ('beat_median', 0),
  28: ('quartet_last', 0),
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
  'granite': ('classic_time', 0),
  'marble': ('noted_words', 0),
  'brushed metal': ('last_try', 0),
};

const grantedStyles = {21, 22};
const grantedTextures = {'cotton', 'linen'};

/// The achievement level that opens [u], for its title and description.
Achievement? unlockAchievement(TileUnlock u) =>
    achievementById(u.$1)?.atLevel(u.$2);

bool _open(TileUnlock? u, bool granted, bool play) {
  if (u == null) return false;
  if (play) {
    if (!Supporter.owned) return false;
    if (granted) return true;
  }
  return appState.earnedAnywhere(u.$1, u.$2);
}

bool styleOpen(int number, {bool play = playStore}) =>
    number == 0 ||
    _open(styleUnlocks[number], grantedStyles.contains(number), play);

bool textureOpen(String name, {bool play = playStore}) =>
    name == noTexture ||
    _open(textureUnlocks[name], grantedTextures.contains(name), play);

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
  'learn_streak': 'days',
  'blind_streak': 'days',
  'quartet_streak': 'days',
  'daily_streak': 'days',
  'lockdown_flawless': 'games',
  'geography_win_streak': 'games',
  'hint_free': 'dailies',
  'dailies': 'dailies',
  'daily_day': 'dailies',
  'double_fire': 'fires',
  'languages': 'languages',
  'lengths': 'lengths',
  'saved_words': 'words',
  'collected': 'words',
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
