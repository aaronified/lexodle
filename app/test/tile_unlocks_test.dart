import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/merge.dart';
import 'package:lexodle/stats.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/tiles/legacy.dart';
import 'package:lexodle/tiles/unlock.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// What opens the styles and textures, and that the redistribution took nothing
/// away from anyone.

/// The games each unlock takes, roughly: a win is three games in four (N wins
/// cost N / .75); a feat done in a share p of games costs N / p; a day of a
/// streak counts two games; collected, saved and noted words cost a game or so
/// each. The shares are estimates.
const effort = <String, double>{
  // textures
  't:cotton': 1.3, // 1 win
  't:linen': 2, // 5 words saved
  't:canvas': 13, // 10 words collected
  't:cardboard': 4, // 2 modes won in
  't:denim': 5, // 5 dailies
  't:wool': 6, // 3 days of the daily
  't:walnut': 2, // 2 dailies in a day
  't:leather': 5.5, // 3 wins in a row
  't:granite': 1.3, // 1 duo win
  't:marble': 1, // 1 note
  't:brushed metal': 3, // 10 blitz words
  // styles, by number
  '1': 1.3, // 1 rescue
  '2': 10, // 8 bits in a guess (p .1)
  '3': 80, // a language mastered
  '4': 84, // 7 days with every daily
  '5': 100, // 2 playstyles
  '6': 25, // 5 lockdowns without a heart lost (p .2)
  '7': 10, // a win in 3 (p .1)
  '8': 50, // 5 relay chains (p .1)
  '9': 30, // 15 dailies in a row without a hint
  '10': 167, // 5 duos within 4 guesses (p .03)
  '11': 7, // 5 mastermind wins
  '12': 100, // 3 times one guess for each word (p .03)
  '13': 17, // 5 lies all caught (p .3)
  '14': 13, // 10 lockdown wins
  '15': 60, // 30 days of the blind daily
  '16': 20, // 10 days of the quartet daily
  '17': 10, // 6 words in one blitz run (p .1)
  '18': 27, // 7 geography wins in a row
  '19': 13, // 10 equation wins
  '20': 25, // 5 clean blitz runs (p .2)
  '21': 1.3, // 1 quartet win
  '22': 1.3, // 1 blind win
  '23': 1.3, // 1 liar win
  '24': 60, // wins in 3 languages
  '25': 1.3, // 1 relay win
  '26': 6, // wins at 2 lengths
  '27': 5, // a rescue in 3 (p .2)
  '28': 50, // 5 blind wins in 5 guesses (p .1)
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('textures are easier than styles, and a few styles are as easy', () {
    final textures = [for (final t in textureUnlocks.keys) effort['t:$t']!];
    final styles = [for (final n in styleUnlocks.keys) effort['$n']!]..sort();
    final hardest = textures.reduce((a, b) => a > b ? a : b);
    expect(hardest, lessThan(styles[styles.length ~/ 2]));
    expect(styles.where((e) => e <= 6).length, 7);
    expect(effort.length, styleUnlocks.length + textureUnlocks.length);
  });

  test('one achievement opens one thing, and none is a learn one', () {
    final ids = [
      for (final u in styleUnlocks.values) u.$1,
      for (final u in textureUnlocks.values) u.$1,
    ];
    expect(ids.toSet().length, ids.length);
    for (final id in ids) {
      expect(achievementById(id), isNotNull, reason: id);
      expect(id.startsWith('learn'), isFalse, reason: id);
    }
    // the newer modes have their share
    for (final m in ['duo', 'liar', 'blitz', 'rescue']) {
      expect(ids.any((i) => i.startsWith('${m}_')), isTrue, reason: m);
    }
  });

  test('the 63 learn achievements of the removed drills are retired', () {
    // (and the lengths learnt, retired before)
    expect(retiredAchievements.length, 64);
    for (final id in retiredAchievements) {
      expect(achievementById(id), isNull, reason: id);
    }
    for (final id in [
      'learn_words',
      'learn_words_blind',
      'learn_sequence_best_mastermind',
    ]) {
      expect(achievementById(id), isNotNull, reason: id);
    }
  });

  /// What a version before the redistribution had stored: styles 1 (the
  /// learning streak, now retired), 16 (ten double fires), 27 and 28, a
  /// texture, and a chosen style that was never opened.
  Map<String, Object> oldSave() => {
    'seenHowTo': true,
    'achievementsVersion': AppState.achievementsVersion,
    'tileStyle': 12,
    'tileTexture': 'none',
    'ach': jsonEncode({
      'learn_streak': {
        'times': 1,
        'dates': ['2026-11-01'],
      },
    }),
    'achLang': jsonEncode({
      'de': {
        'double_fire': {'times': 2},
        'beat_median': {'times': 1},
        'quartet_last': {'times': 1},
        'classic_time': {'times': 1},
      },
    }),
  };

  const had = {'s1', 's12', 's16', 's27', 's28', 'tgranite'};

  void expectOpen(AppState s) {
    expect(s.tilesOwned, containsAll(had));
    appState.tilesOwned = s.tilesOwned;
    for (final k in had) {
      expect(tileOpen(k, play: false), isTrue, reason: k);
    }
    appState.tilesOwned = {};
  }

  setUp(() {
    appState
      ..tilesOwned = {}
      ..ach = {};
  });

  test('nothing open or chosen before the update is lost by it', () async {
    SharedPreferences.setMockInitialValues(oldSave());
    final s = AppState();
    await s.load();
    expectOpen(s);
    // the retired state is dropped, and the tiles stay after another start
    expect(s.achOf('')['learn_streak'], isNull);
    s.setTileStyle(0);
    final again = AppState();
    await again.load();
    expectOpen(again);
  });

  test('a new player owns nothing, and earns by the new rules', () async {
    SharedPreferences.setMockInitialValues({});
    final s = AppState();
    await s.load();
    expect(s.tilesOwned, isEmpty);
    // what the old rules opened for this is not given any more
    s.achOf('en')['quartet_last'] = AchState(times: 1);
    final again = AppState();
    await again.load();
    expect(again.tilesOwned, isEmpty);
  });

  test('a backup from before the update keeps what it had opened', () async {
    final old = {
      'app': 'lexodle',
      'version': 1,
      'settings': {'tileStyle': 12, 'tileTexture': 'none'},
      'stats': Stats().toJson(),
      'achievements': {
        'learn_streak': {'times': 1},
      },
      'languages': {
        'de': {
          'achievements': {
            'double_fire': {'times': 2},
            'beat_median': {'times': 1},
            'quartet_last': {'times': 1},
            'classic_time': {'times': 1},
          },
        },
      },
    };
    final b = parseBackup(jsonEncode(old));
    expect(b.tiles, had);
    SharedPreferences.setMockInitialValues({});
    final s = AppState();
    await s.load();
    s.restore(
      settings: b.settings,
      stats: b.stats,
      ach: b.achievements,
      languages: b.languages,
      tiles: b.tiles,
    );
    expectOpen(s);
    // and it goes on into the next backup, and survives a merge
    final next = parseBackup(backupToText(s));
    expect(next.tiles, containsAll(had));
    final none = parseBackup(progressToText(AppState(), save: ''));
    expect(mergeBackups(none, next).tiles, containsAll(had));
  });

  test('a damaged or unknown entry is left out', () {
    expect(
      legacyTiles(
        achievements: [
          null,
          'x',
          {'quick': 3, 'bits': <String, Object>{}},
        ],
        style: 99,
        texture: 'none',
        seen: ['s99', 'tnone', 7, 's3'],
      ),
      {'s3'},
    );
  });
}
