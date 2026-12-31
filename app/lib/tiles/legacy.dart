/// What the styles and textures needed before they were redistributed (0.19 and
/// earlier). Only used once, to keep what a player had already opened: see
/// [legacyTiles]. Never change this.
library;

import 'ids.dart';

const _styles = <int, (String, int)>{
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

const _textures = <String, (String, int)>{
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

/// Whether [key] (`s7`, `tdenim`) names a style or a texture there is.
bool isTileKey(String key) {
  if (key.startsWith('s')) {
    final n = int.tryParse(key.substring(1));
    return n != null && n > 0 && n < tileStyleNames.length;
  }
  return key.startsWith('t') &&
      key != 't$noTexture' &&
      tileTextureNames.contains(key.substring(1));
}

/// The styles and textures a player had before the redistribution: what their
/// achievements opened then, and what they had chosen or looked at. Read from
/// the achievements as they are stored, so that the retired ones are still
/// there: [achievements] holds maps of an achievement's id to its state (or, in
/// the earliest format, to the day it was earned). What cannot be read is
/// left out.
Set<String> legacyTiles({
  required Iterable<Object?> achievements,
  Object? style,
  Object? texture,
  Iterable<Object?> seen = const [],
}) {
  final times = <String, int>{};
  for (final map in achievements) {
    if (map is! Map) continue;
    for (final e in map.entries) {
      final v = e.value;
      final n = v is Map ? v['times'] : (v is String ? 1 : null);
      if (n is int && n > (times['${e.key}'] ?? 0)) times['${e.key}'] = n;
    }
  }
  bool had((String, int) u) => (times[u.$1] ?? 0) > u.$2;
  return {
    for (final e in _styles.entries)
      if (had(e.value)) 's${e.key}',
    for (final e in _textures.entries)
      if (had(e.value)) 't${e.key}',
    if (style is int && isTileKey('s$style')) 's$style',
    if (texture is String && isTileKey('t$texture')) 't$texture',
    for (final k in seen)
      if (k is String && isTileKey(k)) k,
  };
}
