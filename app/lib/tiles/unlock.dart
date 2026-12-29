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
