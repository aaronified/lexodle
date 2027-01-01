import 'dart:collection';
import 'dart:convert';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';

import 'app_log.dart';

import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';

import 'custom_mode.dart';
import 'daily.dart';
import 'difficulty.dart';
import 'history.dart';
import 'colour_vision.dart';
import 'collection.dart';
import 'ladder.dart' as ladder show stepOpen, openModes, gamesToOpen;
import 'lex.dart';
import 'my_dailies.dart';
import 'profile.dart';
import 'puzzle.dart' show savedAnswerHash;
import 'reminders.dart' show ReminderSettings;
import 'tiles/ids.dart';
import 'tiles/legacy.dart';
import 'tiles/unlock.dart' show styleUnlocks, textureUnlocks;
import 'today_prefs.dart';
import 'learn_log.dart';
import 'medal.dart';
import 'equations.dart' show equationLengths, equationTriesLevels;
import 'gesture_tips.dart';
import 'l10n/tr.dart' show applyUiLang, enabledUiLangs, uiLocale;
import 'blitz.dart';
import 'modes.dart';
import 'achievement_text.dart';
import 'playstyle.dart';
import 'saved_words.dart';
import 'share_link.dart'
    show LinkGames, LinkSender, LinkSenders, newSenderId, senderIdLength;
import 'words.dart';
import 'wiktionary.dart' show WordInfo;

/// How much the game tells you while you play. Whatever the level, a finished
/// game reveals everything (as in the original).
enum Helper {
  off('off', 'nothing until the game ends', false, false, false),
  skill('skill only', 'skill after each guess', true, false, false),
  skillLuck(
    'skill + luck',
    'skill and luck after each guess',
    true,
    true,
    false,
  ),
  full('full help', 'skill, luck and words left', true, true, true);

  const Helper(
    this.label,
    this.sub,
    this.showSkill,
    this.showLuck,
    this.showWordsLeft,
  );
  final String label;
  final String sub;
  final bool showSkill;
  final bool showLuck;
  final bool showWordsLeft;
}

/// One finished game, as achievements see it.
class GameResult {
  const GameResult({
    required this.lang,
    required this.length,
    required this.tries,
    required this.used,
    required this.won,
    this.pool = 0,
    this.skills = const [],
    this.mode = GameMode.classic,
    this.freeRides = 0,
    this.lateSingles = false,
    this.daily = false,
    this.dailyStreak = 0,
    this.style,
    this.styleChanged = false,
    this.stylesHeld = 0,
    this.luck,
    this.risk,
    this.maxBits = 0,
    this.hearts = 0,
    this.heartsLeft = 0,
    this.largest = false,
    this.date = '',
    this.hints = const [],
    this.ms,
    this.liesCaught = false,
    this.run,
  });

  /// Liar: every lie of the game was marked, each with its true colour.
  final bool liesCaught;

  /// Blitz: what the run came to (null for the other modes).
  final BlitzTally? run;

  /// How long the game took, in milliseconds (null when it is not known).
  final int? ms;

  /// The hints used in the game, by kind; a game with any pays no lex (see
  /// lex.dart) but counts for streaks and achievements as ever.
  final List<HintKind> hints;
  bool get hinted => hints.isNotEmpty;

  /// The date of the daily (`2026-11-04`), empty for any other game.
  final String date;

  /// A mastermind game that always kept the largest pool.
  final bool largest;

  /// The hearts a lockdown game began with and had left at the end (0 for the
  /// other modes).
  final int hearts;
  final int heartsLeft;
  final String lang;
  final int length;
  final int tries;
  final int used;
  final bool won;

  /// The answer-pool size the game was played at (0 when not known).
  final int pool;

  /// The skill score of every guess, in order (for a quartet or a relay race,
  /// the combined skill of each guess; see multi_analysis.dart).
  final List<double> skills;

  /// How the game was played. Only a classic game counts towards language
  /// mastery and towards the achievements that assume a single word.
  final GameMode mode;

  /// Relay race: boards that were solved the moment they opened, by the
  /// guesses made before.
  final int freeRides;

  /// Quartet or relay race: won with one guess for each of the later three
  /// words (see [MultiGame.lateSingles]).
  final bool lateSingles;

  /// Whether it was the daily word, and the daily streak it left (0 when the
  /// daily was missed).
  final bool daily;
  final int dailyStreak;

  /// The playstyle the player is rated as once this game is counted (a
  /// [Playstyle.id], null while they are not rated), whether this game moved
  /// them to another one, and how many different ones they have been rated.
  final String? style;
  final bool styleChanged;
  final int stylesHeld;

  /// The mean luck and risk of the guesses that had a choice (null when none
  /// had), and the most bits one guess gained. A classic game only.
  final double? luck;
  final double? risk;
  final double maxBits;

  /// A double fire: a win in three guesses or fewer, or with every guess at 80
  /// skill or more; in blitz, a run of [blitzHot] words.
  bool get isDouble => switch (run) {
    _? => hotRun,
    _ =>
      won && (used <= 3 || (skills.isNotEmpty && skills.every((s) => s >= 80))),
  };

  /// A blitz run of [blitzHot] words or more.
  bool get hotRun => (run?.solved ?? 0) >= blitzHot;

  /// How the day went, for the daily log (see [dailyMissed]).
  int get dailyTier => !won
      ? dailyMissed
      : isDouble
      ? dailyDouble
      : dailySolved;

  double get avgSkill =>
      skills.isEmpty ? 0 : skills.reduce((a, b) => a + b) / skills.length;

  /// A win in which every guess scored above [threshold] skill.
  bool wonAllAbove(double threshold) =>
      won && skills.isNotEmpty && skills.every((s) => s > threshold);
}

class Stats {
  int played = 0;
  int wins = 0;
  int streak = 0;
  int bestStreak = 0;
  Set<String> langsWon = {};
  Set<int> lengthsWon = {};

  /// Per language, the settings it has been won at; see [masteryCell].
  Map<String, Set<String>> mastery = {};

  Map<String, dynamic> toJson() => {
    'played': played,
    'wins': wins,
    'streak': streak,
    'bestStreak': bestStreak,
    'langsWon': langsWon.toList(),
    'lengthsWon': lengthsWon.toList(),
    'mastery': {for (final e in mastery.entries) e.key: e.value.toList()},
  };

  static Stats fromJson(Map<String, dynamic> j) => Stats()
    ..played = j['played'] ?? 0
    ..wins = j['wins'] ?? 0
    ..streak = j['streak'] ?? 0
    ..bestStreak = j['bestStreak'] ?? 0
    ..langsWon = {for (final l in j['langsWon'] ?? []) l as String}
    ..lengthsWon = {for (final l in j['lengthsWon'] ?? []) l as int}
    ..mastery = {
      // a cell is `length:tries`; before the word pool went there was a third
      // part, which is dropped
      for (final e in ((j['mastery'] ?? {}) as Map).entries)
        e.key as String: {
          for (final x in e.value as List)
            (x as String).split(':').take(2).join(':'),
        },
    };

  void record(GameResult r) {
    played++;
    if (r.won) {
      wins++;
      streak++;
      if (streak > bestStreak) bestStreak = streak;
      langsWon.add(r.lang);
      lengthsWon.add(r.length);
      final cell = r.mode == GameMode.classic
          ? masteryCell(r.length, r.tries)
          : null;
      if (cell != null) (mastery[r.lang] ??= {}).add(cell);
    } else {
      streak = 0;
    }
  }
}

/// The settings a win counts towards mastery for: one word length at one tries
/// level of the difficulty matrix. Null for a game played at settings outside
/// the matrix.
String? masteryCell(int length, int tries) =>
    triesLevels.any((l) => l.$2 == tries) ? '$length:$tries' : null;

/// How many settings a language has to be won at for mastery: every length it
/// offers at every tries level.
int masteryTarget(Language l) => l.lengths.length * triesLevels.length;

/// How many of [cells] (`length:tries`) are settings [l] still offers. A win at
/// a setting a language no longer offers stays recorded but does not count
/// towards its mastery.
int masteryWon(Language l, Set<String>? cells) {
  if (cells == null) return 0;
  final seen = <String>{};
  for (final cell in cells) {
    final p = cell.split(':');
    if (p.length < 2) continue;
    final length = int.tryParse(p[0]), tries = int.tryParse(p[1]);
    if (length == null || tries == null) continue;
    if (l.lengths.contains(length) && triesLevels.any((t) => t.$2 == tries)) {
      seen.add('$length:$tries');
    }
  }
  return seen.length;
}

/// How an achievement is earned.
enum Track {
  /// Earned by a single game meeting a condition.
  event,

  /// Counts games meeting a condition, up to the target.
  counter,

  /// Counts wins in a row; a loss starts again.
  streak,

  /// Counts distinct languages won in, up to the target.
  languages,

  /// Counts distinct word lengths won at, up to the target.
  lengths,

  /// Collects badges that stay earned (one per language mastered); no target.
  badges,

  /// A number kept over the games (see [metrics]) reaching the target. Every
  /// achievement a player sees is of this kind.
  metric,
}

/// One step of an achievement: the [medal] it earns and the number its metric
/// has to reach.
class Level {
  const Level(this.medal, this.target, this.name, {this.lex, this.base});
  final Medal medal;

  /// What it pays in lex when that is not what its medal and mode say (the
  /// one-time achievements), see [lexValue].
  final int? lex;

  /// What the level is worth before its mode's multiplier, when that is not
  /// what its medal says (the top tier of a very lucky feat pays 10).
  final int? base;
  final int target;

  /// The level's own name. No screen shows it: an achievement has one name,
  /// its family's with the medal (see [Achievement.title]).
  final String name;
}

/// An achievement. Most have levels, from bronze to platinum, that ask for more
/// of the same thing (more skill, more games, longer streaks): one achievement,
/// one row, its medal the highest level reached. The streaks are [separate]:
/// each level is an icon of its own, grouped together.
class Achievement {
  /// The two that collect badges, which are not shown.
  const Achievement(
    this.id,
    this.icon, {
    this.track = Track.event,
    this.modes = _classicOnly,
  }) : levels = const [],
       metric = '',
       strict = false,
       smaller = false,
       tag = null,
       tagIcon = null,
       separate = false,
       icons = const [],
       hit = null,
       level = 0;

  /// An achievement of [levels], earned level by level as its [metric] reaches
  /// each target ([description] says what a level asks for). [strict]: it has to
  /// pass the target; [smaller]: the smaller number is the better one (the
  /// fastest win). [mode] is the mode it is about, for its tag; [separate] and
  /// [icons] draw each level as an icon of its own.
  Achievement.leveled(
    this.id,
    this.icon,
    this.metric,
    this.levels, {
    this.strict = false,
    this.smaller = false,
    GameMode? mode,
    this.tagIcon,
    this.separate = false,
    this.icons = const [],
    this.hit,
  }) : track = Track.metric,
       modes = _anyMode,
       tag = mode,
       level = 0;

  /// What it is called at the level it stands for (the first, by default): the
  /// family's name and that level's medal, the same on every screen (#266).
  String get title => levels.isEmpty ? family : '$family ${medal.label}';

  Achievement._at(Achievement a, this.level)
    : id = a.id,
      icon = a.separate && a.icons.length > level ? a.icons[level] : a.icon,
      track = a.track,
      modes = a.modes,
      levels = a.levels,
      metric = a.metric,
      strict = a.strict,
      smaller = a.smaller,
      tag = a.tag,
      tagIcon = a.tagIcon,
      separate = a.separate,
      icons = a.icons,
      hit = a.hit;

  final String id;

  /// Name of a Tabler filled icon in assets/icons.
  final String icon;

  /// The name of the whole achievement, as shown.
  String get family => achievementName(id, base: _learnBase, thing: _thing);

  /// A learn achievement's id without its mode, which its text goes by.
  String? get _learnBase {
    final m = tag;
    if (tagIcon == null || m == null || !id.endsWith('_${m.name}')) return null;
    return id.substring(0, id.length - m.name.length - 1);
  }

  String get _thing => thingOf(tag ?? GameMode.classic);

  final Track track;
  final List<Level> levels;

  /// The modes whose games count for it.
  final Set<GameMode> modes;

  /// The number it reads (see [metrics]), and how it is compared with a target.
  final String metric;
  final bool strict;
  final bool smaller;

  /// The mode it is about, shown on it (quartet or relay), if any.
  final GameMode? tag;

  /// The icon shown beside it when it is about something that is not a mode
  /// (the learn achievements).
  final String? tagIcon;
  final bool separate;
  final List<String> icons;

  /// Whether a game does what a level of [target] asks, for the achievements
  /// that can be earned again: every such game is counted once the level is
  /// earned (null for the ones that count up, which cannot be done again).
  final bool Function(GameResult r, int target)? hit;

  /// Which level this is, when it stands for one (an earned one, say).
  final int level;

  /// This achievement as its level [i]: its medal, its icon, what it asks.
  Achievement atLevel(int i) => Achievement._at(this, i);

  /// What the level asks for, as shown.
  String get description =>
      achievementText(id, target, base: _learnBase, thing: _thing);

  Medal get medal => levels.isEmpty ? Medal.bronze : levels[level].medal;
  int get target => levels.isEmpty ? 0 : levels[level].target;

  /// Whether it has targets and a progress bar: it counts up to the next one (a
  /// best-of number, such as the best skill, has none).
  bool get numbered =>
      track == Track.metric &&
      (_counted.contains(metric) || learnMetrics.containsKey(metric));

  /// Whether it spans languages (the ones that count languages, and the mastery
  /// badges), so belongs to none. Every other is earned, and counted, in one
  /// language at a time.
  bool get global =>
      track == Track.badges ||
      (track == Track.metric &&
          (_globalMetrics.contains(metric) ||
              _globalCounts.contains(metric) ||
              learn));

  /// Whether it is earned by learn mode (see [learnMetrics]). These are kept
  /// once for the player, like the ones that count languages, but their
  /// targets are never cut down to the number of languages.
  bool get learn => track == Track.metric && learnMetrics.containsKey(metric);

  /// The target of level [i], with "every language" as [languages] when it asks
  /// for more than there are.
  int targetAt(int i, {int languages = 0, int words = 0}) {
    final t = levels[i].target;
    // "every word of the language" is the number of words it has
    if (metric == 'collected' && t >= allWords) return words > 0 ? words : t;
    return _globalMetrics.contains(metric) && languages > 0 && t > languages
        ? languages
        : t;
  }

  /// Whether [v] of its metric reaches level [i].
  bool reached(int i, double v, {int languages = 0, int words = 0}) {
    final t = targetAt(i, languages: languages, words: words).toDouble();
    if (smaller) return v > 0 && v <= t;
    return strict ? v > t : v >= t;
  }

  /// How many levels it has in all.
  int get count => levels.length;

  /// Whether it starts again once its top level is earned: the ones that count
  /// up do (the wins start from 0, the languages from those won so far), and
  /// every round is counted. The best-of ones count the games that do it
  /// again, the streaks the runs that get there; only what is capped by what
  /// there is (the languages, the playstyles) cannot go further.
  bool get cycles =>
      track == Track.metric &&
      hit == null &&
      !separate &&
      !metric.startsWith('once') &&
      !const {
        'completed',
        'mastered',
        'stylesWorn',
        'fullSet',
        'collected',
        'saved',
        'noted',
      }.contains(metric);

  /// The first win of each kind of game is earned once: its later rounds start
  /// at the second level. (Every other level, in every achievement, is earned
  /// again and again.)
  bool get firstOnce => const {
    'wins',
    'quartet_wins',
    'relay_wins',
    'lockdown_wins',
    'blind_wins',
    'equation_wins',
    'mastermind_wins',
    'largest_wins',
    'duo_wins',
    'liar_wins',
    'rescue_wins',
  }.contains(id);
}

/// The metrics that count up (they get a progress bar), and those that count
/// languages (kept once for the player, not per language).
const _counted = {
  'duoWins',
  'duoLast',
  'duoTwin',
  'rescueWins',
  'liarWins',
  'liarQuick',
  'liarCaught',
  'blitzWords',
  'blitzQuick',
  'blitzClean',
  'streakDuo',
  'streakLiar',
  'streakRescue',
  'streakBlitz',
  'winStreakDuo',
  'winStreakBlitz',
  'catchStreakLiar',
  'beatMedian',
  'hintFree',
  'streakThemed',
  'streakMastermind',
  'winStreakQuartet',
  'winStreakRelay',
  'winStreakLockdown',
  'winStreakGeo',
  'winStreakBlind',
  'winStreakEquation',
  'winStreakMastermind',
  'collected',
  'saved',
  'noted',
  'wins',
  'played',
  'streak',
  'lastTry',
  'every95',
  'lengths',
  'langs',
  'mastered',
  'completed',
  'fullSet',
  'dailies',
  'modesWon',
  'dailyFullDays',
  'streakClassic',
  'streakQuartet',
  'streakRelay',
  'doubles',
  'quartetWins',
  'quartetLast',
  'oneEach',
  'relayChain',
  'quartetChain',
  'relayWins',
  'relayLast',
  'relayFree',
  'lockdownWins',
  'lockdownFlawless',
  'lockdownLastHeart',
  'lockdownSudden',
  'blindWins',
  'blindQuick',
  'blindLast',
  'blindBrutal',
  'streakLockdown',
  'streakBlind',
  'stylesWorn',
  'learnWords',
  'learnFlawless',
  'learnUnaided',
  'learnRounds',
  'learnPerfect',
  'learnClosing',
  'learnClosingPerfect',
  'learnSequences',
  'learnSequenceSharp',
  'learnSequenceBest',
};

/// The metrics that count runs: the streaks of wins, and of dailies without a
/// hint, whose levels are each an icon and count the runs that get there.
const _runMetrics = {
  'winStreakDuo',
  'winStreakBlitz',
  'catchStreakLiar',
  'streak',
  'hintFree',
  'winStreakQuartet',
  'winStreakRelay',
  'winStreakLockdown',
  'winStreakGeo',
  'winStreakBlind',
  'winStreakEquation',
  'winStreakMastermind',
};
const _globalMetrics = {'langs', 'mastered', 'completed', 'fullSet'};

/// The counts the app keeps for the player, whatever the language, which the
/// achievements read as they stand: the words saved, and the notes written.
const _globalCounts = {'saved', 'noted'};

/// The counts the personal dictionary moves ([advanceCounted]); the first is
/// the player's own in each language.
const _dictionaryCounts = {'collected', 'saved', 'noted'};

/// The target of the top level of "word collector": every word of the language
/// (see [Achievement.targetAt]).
const allWords = 1 << 30;

const _classicOnly = {GameMode.classic};
const _anyMode = {
  GameMode.classic,
  GameMode.quartet,
  GameMode.relay,
  GameMode.lockdown,
  GameMode.blind,
  GameMode.duo,
};
const _quartetOnly = {GameMode.quartet};
const _relayOnly = {GameMode.relay};
const _lockdownOnly = {GameMode.lockdown};
const _blindOnly = {GameMode.blind};
const _equationsOnly = {GameMode.equations};
const _mastermindOnly = {GameMode.mastermind};
const _duoOnly = {GameMode.duo};
const _liarOnly = {GameMode.liar};
const _rescueOnly = {GameMode.rescue};
const _blitzOnly = {GameMode.blitz};
const _themedOnly = {GameMode.themed};
final _allModes = GameMode.values.toSet();

/// Every game counts as a game played and won, the later modes too. The other
/// achievements that read a word's length or its skill stay with [_anyMode].
const _everyMode = {
  ..._anyMode,
  GameMode.equations,
  GameMode.mastermind,
  GameMode.liar,
  GameMode.blitz,
  GameMode.rescue,
};

/// The achievements taken out of the list: a state kept for one is dropped
/// when the achievements are read, and the lex it paid stays paid.
/// `learn_lengths` went when learn was fixed at one length (#261).
/// The 63 learn ones went with the drills that alone fed them (the twelve of
/// quartet, relay, lockdown, equations and geography, and the learning streak,
/// languages and full lesson), and mastermind's 12 with its lessons. What they had opened of the tile styles stays
/// open (see tiles/legacy.dart).
final retiredAchievements = <String>{
  'learn_lengths',
  'learn_streak',
  'learn_languages',
  'learn_all_three',
  for (final m in const [
    'quartet',
    'relay',
    'lockdown',
    'equations',
    'themed',
    'mastermind',
  ])
    for (final base in const [
      'words',
      'flawless',
      'unaided',
      'rounds',
      'perfect',
      'closing',
      'closing_perfect',
      'clue',
      'clue_sharp',
      'sequences',
      'sequence_sharp',
      'sequence_best',
    ])
      'learn_${base}_$m',
};

/// The achievement with [id], or null for one this version does not have.
Achievement? achievementById(String id) {
  for (final a in allAchievements) {
    if (a.id == id) return a;
  }
  return null;
}

/// Every achievement a player sees. One for each thing to get better at, each
/// with levels from bronze to platinum; the streaks show each level as an icon.
final achievements = <Achievement>[
  Achievement.leveled(
    'wins',
    'shield-check',
    'wins',
    _lv([1, 25, 100, 500], ['first light', 'regular', 'veteran', 'dustwalker']),
  ),
  Achievement.leveled(
    'played',
    'hourglass',
    'played',
    _lv([10, 50, 250, 1000], ['persistent', 'devoted', 'diehard', 'lifer']),
  ),
  Achievement.leveled(
    'quick',
    'bolt',
    'fastest',
    _lv(
      [4, 3, 2, 1],
      ['quick draw', 'sharpshooter', 'two shot', 'one shot'],
      bases: [null, null, 10, 10],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
  ),
  Achievement.leveled(
    'last_try',
    'lungs',
    'lastTry',
    _lv(
      [1, 10, 30, 100],
      ['last breath', 'living dangerously', 'edge of the seat', 'nine lives'],
    ),
  ),
  Achievement.leveled(
    'skill_avg',
    'microscope',
    'bestSkillAvg',
    _lv(
      [70, 80, 90, 95],
      ['steady hand', 'sharp mind', 'pure skill', 'flawless'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill >= t,
  ),
  Achievement.leveled(
    'skill_every',
    'sparkles',
    'bestEvery',
    _lv(
      [60, 75, 90, 95],
      ['no slip', 'clean sheet', 'clean sweep', 'skill issue'],
      bases: [null, null, 10, 20],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.skills.reduce(min) > t,
    strict: true,
  ),
  Achievement.leveled(
    'luck',
    'clover',
    'bestLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky break', 'fortune’s child', 'charmed', 'blessed'],
      bases: [null, 5, 10, 10],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
  ),
  Achievement.leveled(
    'risk',
    'dice-5',
    'bestRisk',
    _lv(
      [25, 40, 55, 70],
      ['dabbler', 'risk taker', 'daredevil', 'all in'],
      bases: [null, null, null, 20],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
  ),
  Achievement.leveled(
    'bits',
    'apps',
    'bestBits',
    _lv(
      [6, 8, 10, 12],
      ['big bite', 'wide net', 'landslide', 'jackpot'],
      bases: [null, null, 7, 20],
    ),
    hit: (r, t) => r.maxBits >= t,
  ),
  Achievement.leveled(
    'lengths',
    'compass',
    'lengths',
    _lv([2, 3, 4, 5], ['brevity', 'long haul', 'wide range', 'full range']),
  ),
  Achievement.leveled(
    'modes_won',
    'apps',
    'modesWon',
    _lv(
      [2, 4, 6, 7],
      ['two ways in', 'well rounded', 'all but one', 'every way in'],
    ),
  ),
  Achievement.leveled(
    'daily_day',
    'sun-high',
    'dailyDay',
    _lv(
      [2, 3, 4, 6],
      ['double daily', 'triple daily', 'four-leaf day', 'full house'],
    ),
  ),
  Achievement.leveled(
    'daily_full_days',
    'laurel-wreath',
    'dailyFullDays',
    _lv(
      [1, 7, 30, 100],
      ['daily sweep', 'sweep week', 'sweep month', 'century sweep'],
    ),
  ),
  Achievement.leveled(
    'languages',
    'world',
    'langs',
    _lv([2, 3, 6, 9], ['bilingual', 'polyglot', 'six tongues', 'nine tongues']),
  ),
  Achievement.leveled(
    'language_mastery',
    'feather',
    'mastered',
    _lv([1, 3, 6, 20], ['learner', 'scholar', 'master', 'sage']),
  ),
  Achievement.leveled(
    'completionist',
    'badges',
    'completed',
    _lv(
      [1, 3, 6, 20],
      ['completionist', 'collector', 'archivist', 'tower of babel'],
    ),
  ),
  Achievement.leveled(
    'full_set',
    'trophy',
    'fullSet',
    _lv([1, 2, 3, 4], ['bronze set', 'silver set', 'gold set', 'platinum set']),
  ),
  Achievement.leveled(
    'dailies',
    'flame',
    'dailies',
    _lv(
      [5, 25, 100, 365],
      ['daily habit', 'daily ritual', 'daily devotion', 'a year of dailies'],
    ),
  ),
  Achievement.leveled(
    'double_fire',
    'flare',
    'doubles',
    _lv(
      [1, 10, 50, 200],
      ['double fire', 'twice as hot', 'blazing', 'inferno'],
    ),
  ),
  Achievement.leveled(
    'collected',
    'cards',
    'collected',
    _lv(
      [10, 50, 250, allWords],
      [
        'first trophies',
        'a shelf of words',
        'a cabinet of words',
        'every word',
      ],
    ),
  ),
  Achievement.leveled(
    'saved_words',
    'bookmark-filled',
    'saved',
    _lv(
      [5, 25, 100, 500],
      ['first entries', 'a small shelf', 'a library', 'an archive'],
    ),
  ),
  Achievement.leveled(
    'noted_words',
    'bulb',
    'noted',
    _lv(
      [1, 10, 50, 200],
      ['a note to self', 'marginalia', 'annotator', 'scribe'],
    ),
  ),
  Achievement.leveled(
    'quartet_wins',
    'layout-grid',
    'quartetWins',
    _lv(
      [1, 10, 50, 200],
      ['all four', 'quartet regular', 'quartet veteran', 'quartet legend'],
    ),
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'quartet_last',
    'lungs',
    'quartetLast',
    _lv(
      [1, 5, 20, 50],
      ['last gasp', 'close call', 'nail biter', 'by a thread'],
    ),
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'quartet_spare',
    'clock',
    'quartetSpare',
    _lv(
      [3, 4, 5, 6],
      ['room to spare', 'comfortable', 'plenty in hand', 'walk in the park'],
    ),
    hit: (r, t) => r.won && r.tries - r.used >= t,
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'quartet_skill',
    'diamond',
    'quartetSkill',
    _lv(
      [60, 70, 80, 90],
      ['steady four', 'sharp four', 'keen four', 'flawless four'],
      bases: [null, 4, 12, 12],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'quartet_luck',
    'clover',
    'quartetLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky four', 'charmed four', 'blessed four', 'fated four'],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'one_each',
    'butterfly',
    'oneEach',
    _lv(
      [1, 3, 10, 25],
      [
        'lucky guess',
        'beginner’s luck',
        'fortune’s favourite',
        'luckiest man alive',
      ],
    ),
  ),
  Achievement.leveled(
    'relay_chain',
    'bike',
    'relayChain',
    _lv(
      [1, 5, 15, 40],
      ['hand-off', 'smooth pass', 'clean relay', 'perfect relay'],
    ),
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'quartet_chain',
    'puzzle',
    'quartetChain',
    _lv(
      [1, 5, 15, 40],
      ['first domino', 'chain reaction', 'cascade', 'avalanche'],
    ),
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'relay_wins',
    'arrow-big-right-lines',
    'relayWins',
    _lv(
      [1, 10, 50, 200],
      ['finish line', 'relay regular', 'relay veteran', 'relay legend'],
    ),
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'relay_last',
    'cards',
    'relayLast',
    _lv(
      [1, 5, 20, 50],
      ['photo finish', 'on the line', 'down to the wire', 'dead heat'],
    ),
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'relay_free',
    'flag',
    'relayFree',
    _lv([1, 5, 20, 50], ['free ride', 'easy rider', 'joyride', 'grand tour']),
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'relay_fast',
    'bolt',
    'fastestRelay',
    _lv(
      [8, 7, 6, 5],
      ['steady runner', 'good pace', 'fast legs', 'sprinter'],
      bases: [null, 6, 11, 11],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'relay_skill',
    'diamond',
    'relaySkill',
    _lv(
      [70, 80, 85, 90],
      ['steady relay', 'sharp relay', 'keen relay', 'flawless relay'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'relay_luck',
    'clover',
    'relayLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky relay', 'charmed relay', 'blessed relay', 'fated relay'],
      bases: [3, 11, 11, 11],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'lockdown_wins',
    'lock',
    'lockdownWins',
    _lv(
      [1, 10, 50, 200],
      ['locked in', 'lockdown regular', 'lockdown veteran', 'warden'],
    ),
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'lockdown_flawless',
    'award',
    'lockdownFlawless',
    _lv(
      [1, 5, 20, 50],
      ['spotless', 'clear record', 'untouchable', 'unbroken'],
    ),
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'lockdown_last_heart',
    'bomb',
    'lockdownLastHeart',
    _lv(
      [1, 5, 15, 40],
      ['last heart', 'by a heartbeat', 'heart in mouth', 'on the brink'],
    ),
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'lockdown_sudden',
    'boom',
    'lockdownSudden',
    _lv(
      [1, 5, 15, 40],
      ['one life', 'no second chances', 'nine lives short', 'immortal'],
    ),
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'lockdown_fast',
    'bolt',
    'fastestLockdown',
    _lv(
      [5, 4, 3, 2],
      ['quick lock', 'fast lock', 'speed lock', 'master key'],
      bases: [null, null, null, 11],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'lockdown_skill',
    'diamond',
    'lockdownSkill',
    _lv(
      [70, 80, 85, 90],
      ['steady lock', 'sharp lock', 'keen lock', 'flawless lock'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'lockdown_luck',
    'clover',
    'lockdownLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky lock', 'charmed lock', 'blessed lock', 'fated lock'],
      bases: [null, null, 6, 11],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'blind_wins',
    'eye-off',
    'blindWins',
    _lv(
      [1, 10, 50, 200],
      ['by counting', 'blind faith', 'sightless sage', 'oracle'],
    ),
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'blind_quick',
    'bulb',
    'blindQuick',
    _lv(
      [1, 5, 20, 50],
      ['quick study', 'sharp ear', 'second sight', 'clairvoyant'],
    ),
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'blind_last',
    'hourglass',
    'blindLast',
    _lv(
      [1, 5, 15, 40],
      ['last glimpse', 'in the dark', 'by a hair', 'against the dark'],
    ),
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'blind_brutal',
    'microscope',
    'blindBrutal',
    _lv(
      [1, 5, 15, 40],
      ['six and blind', 'no margin', 'hairline', 'unblinking'],
    ),
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'blind_fast',
    'bolt',
    'fastestBlind',
    _lv(
      [8, 6, 5, 4],
      ['quick count', 'sharp count', 'fast count', 'blink'],
      bases: [null, null, null, 10],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'blind_skill',
    'diamond',
    'blindSkill',
    _lv(
      [45, 60, 75, 90],
      ['steady count', 'sharp tally', 'keen count', 'flawless count'],
      bases: [null, null, 4, 14],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'blind_luck',
    'clover',
    'blindLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky count', 'charmed count', 'blessed count', 'fated count'],
      bases: [3, 7, 7, 14],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'equation_wins',
    'calculator',
    'equationWins',
    _lv(
      [1, 10, 50, 200],
      ['it adds up', 'number cruncher', 'mathematician', 'grand theorem'],
    ),
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'equation_quick',
    'bulb',
    'equationQuick',
    _lv(
      [1, 5, 20, 50],
      ['quick sum', 'mental maths', 'human calculator', 'prodigy'],
    ),
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'equation_last',
    'hourglass',
    'equationLast',
    _lv(
      [1, 5, 15, 40],
      ['just balanced', 'by a digit', 'last digit', 'against the sum'],
    ),
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'equation_fast',
    'bolt',
    'fastestEquation',
    _lv(
      [5, 4, 3, 2],
      ['nimble sum', 'sharp sum', 'brisk sum', 'in a flash'],
      bases: [null, null, null, 10],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'equation_skill',
    'diamond',
    'equationSkill',
    _lv(
      [70, 80, 85, 90],
      ['steady sums', 'sharp sums', 'keen sums', 'flawless sums'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'equation_luck',
    'clover',
    'equationLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky sums', 'charmed sums', 'blessed sums', 'fated sums'],
      bases: [null, 4, 8, 8],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'equation_brutal',
    'microscope',
    'equationBrutal',
    _lv(
      [1, 5, 15, 40],
      ['three and counting', 'close shave', 'hairline sum', 'unerring'],
    ),
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'mastermind_wins',
    'brain',
    'mastermindWins',
    _lv(
      [1, 5, 20, 50],
      ['cornered', 'ghost hunter', 'mastermind', 'unshakeable'],
    ),
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'mastermind_quick',
    'bulb',
    'mastermindQuick',
    _lv(
      [1, 5, 15, 40],
      ['no place to hide', 'short chase', 'quick catch', 'inescapable'],
    ),
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'mastermind_skill',
    'diamond',
    'mastermindSkill',
    _lv(
      [70, 80, 85, 90],
      ['steady chase', 'sharp chase', 'keen chase', 'flawless chase'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'mastermind_luck',
    'clover',
    'mastermindLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky strike', 'charmed break', 'blessed break', 'fated break'],
      bases: [null, 4, 8, 8],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'largest_wins',
    'crown',
    'largestWins',
    _lv(
      [1, 5, 20, 50],
      ['outwitted', 'the long way round', 'worked it out', 'unbeatable'],
    ),
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'largest_quick',
    'hourglass',
    'largestQuick',
    _lv(
      [1, 5, 15, 40],
      ['tight corner', 'cornered fast', 'no escape', 'checkmate'],
    ),
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'largest_fast',
    'bolt',
    'fastestLargest',
    _lv([9, 8, 7, 6], ['open chase', 'quick chase', 'swift chase', 'gambit']),
    hit: (r, t) => r.won && r.largest && r.used <= t,
    smaller: true,
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'mastermind_fast',
    'bolt',
    'fastestMastermind',
    _lv(
      [6, 5, 4, 3],
      ['swift catch', 'sharp catch', 'fast catch', 'in a blink'],
      bases: [null, null, null, 10],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'chameleon',
    'replace',
    'stylesWorn',
    _lv(
      [1, 2, 4, 6],
      ['first impression', 'chameleon', 'many faces', 'many hats'],
    ),
  ),
  // the streaks: each level is an icon of its own
  Achievement.leveled(
    'streak',
    'balloon',
    'streak',
    _lv(
      [3, 7, 15, 30],
      [
        'three in a row',
        'seven in a row',
        'fifteen in a row',
        'thirty in a row',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
  ),
  Achievement.leveled(
    'daily_streak',
    'flame',
    'streakClassic',
    _lv(
      [3, 14, 60, 365],
      ['kindling', 'bonfire', 'forge', 'eternal flame'],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily &&
        r.mode == GameMode.classic &&
        _cycle(r.dailyStreak, 365) == t,
    separate: true,
    icons: const ['candle', 'flame', 'flare', 'sparkles'],
  ),
  Achievement.leveled(
    'quartet_streak',
    'campfire',
    'streakQuartet',
    _lv(
      [3, 10, 30, 100],
      [
        'quartet kindling',
        'quartet campfire',
        'quartet furnace',
        'quartet phoenix',
      ],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily &&
        r.mode == GameMode.quartet &&
        _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'relay_streak',
    'campfire',
    'streakRelay',
    _lv(
      [3, 10, 30, 100],
      ['relay kindling', 'relay campfire', 'relay furnace', 'relay phoenix'],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily && r.mode == GameMode.relay && _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'lockdown_streak',
    'campfire',
    'streakLockdown',
    _lv(
      [3, 10, 30, 100],
      [
        'lockdown kindling',
        'lockdown campfire',
        'lockdown furnace',
        'lockdown phoenix',
      ],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily &&
        r.mode == GameMode.lockdown &&
        _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'blind_streak',
    'campfire',
    'streakBlind',
    _lv(
      [3, 10, 30, 100],
      ['blind kindling', 'blind campfire', 'blind furnace', 'blind phoenix'],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily && r.mode == GameMode.blind && _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'equations_streak',
    'campfire',
    'streakEquations',
    _lv(
      [3, 10, 30, 100],
      [
        'equations kindling',
        'equations campfire',
        'equations furnace',
        'equations phoenix',
      ],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily &&
        r.mode == GameMode.equations &&
        _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.equations,
  ),
  // duo, liar, blitz and rescue
  Achievement.leveled(
    'duo_wins',
    'cards',
    'duoWins',
    _lv(
      [1, 10, 50, 200],
      ['two of a kind', 'duo regular', 'duo veteran', 'duo legend'],
    ),
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_last',
    'lungs',
    'duoLast',
    _lv(
      [1, 5, 20, 50],
      [
        'both just in time',
        'two close calls',
        'two cliffhangers',
        'two threads',
      ],
    ),
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_twin',
    'butterfly',
    'duoTwin',
    _lv(
      [1, 5, 15, 40],
      ['twin find', 'double act', 'mirror image', 'two in one breath'],
    ),
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_fast',
    'bolt',
    'fastestDuo',
    _lv(
      [6, 5, 4, 3],
      ['quick pair', 'brisk pair', 'swift pair', 'instant pair'],
      bases: [null, null, 6, 11],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_skill',
    'diamond',
    'duoSkill',
    _lv(
      [60, 70, 80, 90],
      ['steady pair', 'sharp pair', 'keen pair', 'flawless pair'],
      bases: [null, null, 4, 12],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_luck',
    'clover',
    'duoLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky pair', 'charmed pair', 'blessed pair', 'fated pair'],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_risk',
    'dice-5',
    'duoRisk',
    _lv(
      [15, 25, 35, 45],
      ['duo dabbler', 'duo risk taker', 'duo daredevil', 'duo all in'],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'duo_time',
    'clock',
    'timeDuo',
    _lv(
      [120, 90, 60, 40],
      ['two at pace', 'two at speed', 'two in a flash', 'two in a trice'],
    ),
    hit: _within,
    smaller: true,
    mode: GameMode.duo,
  ),
  Achievement.leveled(
    'liar_wins',
    'ghost',
    'liarWins',
    _lv(
      [1, 10, 50, 200],
      ['first truth', 'liar regular', 'liar veteran', 'liar legend'],
    ),
    mode: GameMode.liar,
  ),
  Achievement.leveled(
    'liar_quick',
    'bulb',
    'liarQuick',
    _lv(
      [1, 5, 20, 50],
      ['not fooled', 'sees through it', 'hard to fool', 'never taken in'],
    ),
    mode: GameMode.liar,
  ),
  Achievement.leveled(
    'liar_caught',
    'microscope',
    'liarCaught',
    _lv(
      [1, 5, 25, 100],
      ['raised eyebrow', 'cross-examiner', 'polygraph', 'human lie detector'],
    ),
    mode: GameMode.liar,
  ),
  Achievement.leveled(
    'liar_fast',
    'bolt',
    'fastestLiar',
    _lv(
      [10, 8, 6, 4],
      ['cuts to it', 'short trial', 'swift verdict', 'open and shut case'],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.liar,
  ),
  Achievement.leveled(
    'liar_time',
    'clock',
    'timeLiar',
    _lv(
      [300, 210, 150, 90],
      ['patient judge', 'quick judge', 'swift judge', 'instant judge'],
    ),
    hit: _within,
    smaller: true,
    mode: GameMode.liar,
  ),
  Achievement.leveled(
    'blitz_words',
    'bolt',
    'blitzWords',
    _lv(
      [10, 100, 500, 2000],
      ['first sparks', 'blitz regular', 'blitz veteran', 'blitz legend'],
    ),
    mode: GameMode.blitz,
  ),
  Achievement.leveled(
    'blitz_run',
    'flame',
    'blitzRun',
    _lv(
      [3, 6, 10, 15],
      ['short chain', 'long chain', 'iron chain', 'endless chain'],
      bases: [null, null, 6, 12],
    ),
    hit: (r, t) => (r.run?.solved ?? 0) >= t,
    mode: GameMode.blitz,
  ),
  Achievement.leveled(
    'blitz_quick',
    'sparkles',
    'blitzQuick',
    _lv([1, 10, 50, 200], ['snap', 'snappy', 'finger snap', 'snapped shut']),
    mode: GameMode.blitz,
  ),
  Achievement.leveled(
    'blitz_time',
    'clock',
    'timeBlitz',
    _lv([30, 20, 12, 7], ['spark', 'flash', 'thunderclap', 'lightning strike']),
    hit: (r, t) => (r.run?.fastest ?? _never) <= t * 1000,
    smaller: true,
    mode: GameMode.blitz,
  ),
  Achievement.leveled(
    'blitz_clean',
    'shield-check',
    'blitzClean',
    _lv(
      [1, 5, 20, 50],
      ['no loose ends', 'tidy work', 'none left behind', 'not one missed'],
    ),
    mode: GameMode.blitz,
  ),
  Achievement.leveled(
    'rescue_wins',
    'lifebuoy',
    'rescueWins',
    _lv(
      [1, 10, 50, 200],
      ['first rescue', 'rescue regular', 'rescue veteran', 'rescue legend'],
    ),
    mode: GameMode.rescue,
  ),
  Achievement.leveled(
    'rescue_fast',
    'bolt',
    'fastestRescue',
    _lv(
      [5, 4, 3, 2],
      ['quick rescue', 'brisk rescue', 'swift rescue', 'instant rescue'],
      bases: [null, null, 3, 6],
    ),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.rescue,
  ),
  Achievement.leveled(
    'rescue_skill',
    'diamond',
    'rescueSkill',
    _lv(
      [60, 70, 80, 90],
      ['steady rescue', 'sharp rescue', 'keen rescue', 'flawless rescue'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.rescue,
  ),
  Achievement.leveled(
    'rescue_time',
    'clock',
    'timeRescue',
    _lv(
      [240, 150, 90, 45],
      ['help is coming', 'help at pace', 'help at speed', 'help in a flash'],
    ),
    hit: _within,
    smaller: true,
    mode: GameMode.rescue,
  ),
  // their streaks: days of the daily, and games in a row
  for (final (mode, metric) in [
    (GameMode.duo, 'streakDuo'),
    (GameMode.liar, 'streakLiar'),
    (GameMode.blitz, 'streakBlitz'),
    (GameMode.rescue, 'streakRescue'),
  ])
    Achievement.leveled(
      '${mode.name}_streak',
      'campfire',
      metric,
      _lv(
        [3, 10, 30, 100],
        [
          for (final fire in ['kindling', 'campfire', 'furnace', 'phoenix'])
            '${mode.name} $fire',
        ],
        bases: [5, 15, 20, 25],
      ),
      hit: (r, t) =>
          r.daily && r.mode == mode && _cycle(r.dailyStreak, 100) == t,
      separate: true,
      icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
      mode: mode,
    ),
  for (final (mode, id, metric) in [
    (GameMode.duo, 'duo_win_streak', 'winStreakDuo'),
    (GameMode.liar, 'liar_catch_streak', 'catchStreakLiar'),
    (GameMode.blitz, 'blitz_win_streak', 'winStreakBlitz'),
  ])
    Achievement.leveled(
      id,
      'balloon',
      metric,
      _lv(
        [3, 7, 15, 30],
        [
          for (final n in ['three', 'seven', 'fifteen', 'thirty'])
            '${mode.name} $n straight',
        ],
        bases: [5, 15, 20, 25],
      ),
      separate: true,
      icons: const [
        'square-number-3',
        'square-number-7',
        'balloon',
        'diamonds',
      ],
      mode: mode,
    ),
  // Learn mode (see learnMetrics): kept once for the player, whatever the
  // language. Free practice shows the answer, so what it counts has to be about
  // the quality of the guesses; the drills hide it.
  for (final m in _learnModes) ..._learnOf(m),
  Achievement.leveled(
    'quartet_risk',
    'dice-5',
    'quartetRisk',
    _lv(
      [25, 40, 55, 70],
      [
        'quartet dabbler',
        'quartet risk taker',
        'quartet daredevil',
        'quartet all in',
      ],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'relay_risk',
    'dice-5',
    'relayRisk',
    _lv(
      [25, 40, 55, 70],
      ['relay dabbler', 'relay risk taker', 'relay daredevil', 'relay all in'],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'lockdown_risk',
    'dice-5',
    'lockdownRisk',
    _lv(
      [25, 35, 45, 60],
      [
        'lockdown dabbler',
        'lockdown risk taker',
        'lockdown daredevil',
        'lockdown all in',
      ],
      bases: [null, null, null, 6],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'geography_risk',
    'dice-5',
    'geoRisk',
    _lv(
      [35, 45, 55, 65],
      [
        'geography dabbler',
        'geography risk taker',
        'geography daredevil',
        'geography all in',
      ],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'blind_risk',
    'dice-5',
    'blindRisk',
    _lv(
      [35, 45, 55, 65],
      ['blind dabbler', 'blind risk taker', 'blind daredevil', 'blind all in'],
      bases: [null, null, 4, 14],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'equation_risk',
    'dice-5',
    'equationRisk',
    _lv(
      [15, 25, 35, 50],
      [
        'equation dabbler',
        'equation risk taker',
        'equation daredevil',
        'equation all in',
      ],
      bases: [null, null, null, 8],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'mastermind_risk',
    'dice-5',
    'mastermindRisk',
    _lv(
      [15, 25, 35, 45],
      [
        'mastermind dabbler',
        'mastermind risk taker',
        'mastermind daredevil',
        'mastermind all in',
      ],
      bases: [null, null, 4, 8],
    ),
    hit: (r, t) => r.won && r.risk != null && r.risk! >= t,
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'quartet_win_streak',
    'balloon',
    'winStreakQuartet',
    _lv(
      [3, 7, 15, 30],
      [
        'quartet three straight',
        'quartet seven straight',
        'quartet fifteen straight',
        'quartet thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'relay_win_streak',
    'balloon',
    'winStreakRelay',
    _lv(
      [3, 7, 15, 30],
      [
        'relay three straight',
        'relay seven straight',
        'relay fifteen straight',
        'relay thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'lockdown_win_streak',
    'balloon',
    'winStreakLockdown',
    _lv(
      [3, 7, 15, 30],
      [
        'lockdown three straight',
        'lockdown seven straight',
        'lockdown fifteen straight',
        'lockdown thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'geography_win_streak',
    'balloon',
    'winStreakGeo',
    _lv(
      [3, 7, 15, 30],
      [
        'geography three straight',
        'geography seven straight',
        'geography fifteen straight',
        'geography thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'blind_win_streak',
    'balloon',
    'winStreakBlind',
    _lv(
      [3, 7, 15, 30],
      [
        'blind three straight',
        'blind seven straight',
        'blind fifteen straight',
        'blind thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'equation_win_streak',
    'balloon',
    'winStreakEquation',
    _lv(
      [3, 7, 15, 30],
      [
        'equation three straight',
        'equation seven straight',
        'equation fifteen straight',
        'equation thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'mastermind_win_streak',
    'balloon',
    'winStreakMastermind',
    _lv(
      [3, 7, 15, 30],
      [
        'mastermind three straight',
        'mastermind seven straight',
        'mastermind fifteen straight',
        'mastermind thirty straight',
      ],
      bases: [5, 15, 20, 25],
    ),
    separate: true,
    icons: const ['square-number-3', 'square-number-7', 'balloon', 'diamonds'],
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'classic_time',
    'clock',
    'timeClassic',
    _lv(
      [60, 40, 30, 20],
      ['brisk', 'swift', 'speedster', 'split second'],
      bases: [null, null, null, 10],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
  ),
  Achievement.leveled(
    'quartet_time',
    'clock',
    'timeQuartet',
    _lv(
      [180, 135, 100, 70],
      ['four at pace', 'four at speed', 'four in a flash', 'four in a trice'],
      bases: [null, null, null, 6],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.quartet,
  ),
  Achievement.leveled(
    'relay_time',
    'clock',
    'timeRelay',
    _lv(
      [165, 110, 90, 60],
      ['jogger', 'pacer', 'dash', 'anchor leg'],
      bases: [null, null, null, 6],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.relay,
  ),
  Achievement.leveled(
    'lockdown_time',
    'clock',
    'timeLockdown',
    _lv(
      [60, 40, 30, 20],
      ['on the clock', 'brisk lock', 'swift lock', 'lightning lock'],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.lockdown,
  ),
  Achievement.leveled(
    'geography_time',
    'clock',
    'timeGeo',
    _lv(
      [120, 90, 60, 40],
      ['wayfinder', 'trailblazer', 'navigator', 'jet-setter'],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'blind_time',
    'clock',
    'timeBlind',
    _lv(
      [300, 210, 150, 100],
      ['patient ear', 'quick ear', 'swift ear', 'instant ear'],
      bases: [null, null, null, 7],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.blind,
  ),
  Achievement.leveled(
    'equation_time',
    'clock',
    'timeEquation',
    _lv(
      [150, 95, 70, 50],
      ['timed sum', 'speedy sum', 'rapid sum', 'instant sum'],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.equations,
  ),
  Achievement.leveled(
    'mastermind_time',
    'clock',
    'timeMastermind',
    _lv(
      [95, 60, 40, 25],
      ['quick mind', 'fast mind', 'rapid mind', 'instant mind'],
    ),
    hit: (r, t) => r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= t,
    smaller: true,
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'geography_streak',
    'campfire',
    'streakThemed',
    _lv(
      [3, 10, 30, 100],
      [
        'geography kindling',
        'geography campfire',
        'geography furnace',
        'geography phoenix',
      ],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily && r.mode == GameMode.themed && _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'mastermind_streak',
    'campfire',
    'streakMastermind',
    _lv(
      [3, 10, 30, 100],
      [
        'mastermind kindling',
        'mastermind campfire',
        'mastermind furnace',
        'mastermind phoenix',
      ],
      bases: [5, 15, 20, 25],
    ),
    hit: (r, t) =>
        r.daily &&
        r.mode == GameMode.mastermind &&
        _cycle(r.dailyStreak, 100) == t,
    separate: true,
    icons: const ['candle', 'campfire', 'temperature-plus', 'butterfly'],
    mode: GameMode.mastermind,
  ),
  Achievement.leveled(
    'geography_luck',
    'clover',
    'geoLuck',
    _lv(
      [20, 40, 60, 80],
      ['lucky find', 'charmed find', 'blessed find', 'fated find'],
    ),
    hit: (r, t) => r.won && r.luck != null && r.luck! >= t,
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'geography_skill',
    'diamond',
    'geoSkill',
    _lv(
      [70, 80, 85, 90],
      ['steady map', 'sharp map', 'keen map', 'flawless map'],
    ),
    hit: (r, t) => r.won && r.skills.isNotEmpty && r.avgSkill > t,
    strict: true,
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'geography_fast',
    'bolt',
    'fastestGeo',
    _lv([5, 4, 3, 2], ['steady steps', 'good stride', 'long legs', 'teleport']),
    hit: (r, t) => r.won && r.used <= t,
    smaller: true,
    mode: GameMode.themed,
  ),
  Achievement.leveled(
    'beat_median',
    'flag',
    'beatMedian',
    _lv(
      [1, 10, 40, 100],
      ['ahead of pace', 'pace setter', 'record chaser', 'a league of one'],
    ),
  ),
  Achievement.leveled(
    'hint_free',
    'bulb',
    'hintFree',
    _lv(
      [5, 15, 40, 100],
      ['on my own', 'self reliant', 'unaided', 'no lamp needed'],
    ),
    separate: true,
    icons: const ['bulb', 'sparkles', 'flare', 'butterfly'],
  ),
  Achievement.leveled('once_flawless', 'award', 'onceFlawless', const [
    Level(Medal.platinum, 1, 'a perfect run', lex: 10),
  ]),
  Achievement.leveled('once_unlucky', 'dice-5', 'onceUnlucky', const [
    Level(Medal.platinum, 1, 'rotten luck', lex: 10),
  ]),
  Achievement.leveled('once_roller', 'dice-5', 'onceRoller', const [
    Level(Medal.platinum, 1, 'high roller', lex: 15),
  ]),
  Achievement.leveled('once_four', 'crown', 'onceFour', const [
    Level(Medal.platinum, 1, 'four in six', lex: 15),
  ], mode: GameMode.quartet),
  Achievement.leveled('once_baton', 'trophy', 'onceBaton', const [
    Level(Medal.platinum, 1, 'home stretch', lex: 15),
  ], mode: GameMode.relay),
];

/// The modes with learn achievements: the other modes' drills are gone.
const _learnModes = [GameMode.classic, GameMode.blind];

/// The learn achievements of [m]: the same for every mode, each counted on its
/// own. Classic's keep their old ids and metrics, so what was earned stays.
List<Achievement> _learnOf(GameMode m) {
  final things = thingOf(m);
  String id(String base) => m == GameMode.classic ? base : '${base}_${m.name}';
  String metric(String base) => learnMetricOf(base, m);
  return [
    Achievement.leveled(
      id('learn_words'),
      'microscope',
      metric('learnWords'),
      _lv(
        [1, 10, 50, 200],
        ['first lesson', 'a good start', 'on track', 'long practice'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_flawless'),
      'sparkles',
      metric('learnFlawless'),
      _lv(
        [1, 5, 25, 100],
        ['faultless', 'clean run', 'perfect form', 'never a miss'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_unaided'),
      'shield-check',
      metric('learnUnaided'),
      _lv(
        [1, 10, 50, 200],
        ['no crutches', 'no help needed', 'own judgement', 'sure instinct'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_rounds'),
      'dice-5',
      metric('learnRounds'),
      _lv(
        [1, 5, 25, 100],
        ['first round', 'routine player', 'dedicated', 'a hundred rounds'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_perfect'),
      'award',
      metric('learnPerfect'),
      _lv(
        [1, 5, 25, 100],
        ['ten of ten', 'sharp eye', 'keen eye', 'eagle eye'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_closing'),
      'flag',
      metric('learnClosing'),
      _lv(
        [1, 5, 25, 100],
        ['last tries', 'closer', 'finisher', 'endgame master'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_closing_perfect'),
      'trophy',
      metric('learnClosingPerfect'),
      _lv(
        [1, 5, 25, 100],
        ['clean finish', 'sure finish', 'cold finish', 'never fails'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_clue'),
      'zoom-question',
      metric('learnClue'),
      _lv(
        [1, 5, 25, 100],
        ['first read', 'careful reader', 'close reader', 'never misread'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_clue_sharp'),
      'sparkles',
      metric('learnClueSharp'),
      _lv(
        [1, 5, 25, 100],
        ['ten of ten read', 'sharp reader', 'keen reader', 'misses nothing'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_sequences'),
      'cards',
      metric('learnSequences'),
      _lv(
        [1, 10, 50, 200],
        ['three $things', 'good sets', 'many sets', 'a library of sets'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_sequence_sharp'),
      'bolt',
      metric('learnSequenceSharp'),
      _lv(
        [1, 5, 25, 100],
        ['sharp three', 'keen three', 'fine three', 'master three'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
    Achievement.leveled(
      id('learn_sequence_best'),
      'diamond',
      metric('learnSequenceBest'),
      _lv(
        [1, 3, 10, 50],
        ['the best three', 'best again', 'a habit of best', 'always best'],
      ),
      mode: m,
      tagIcon: 'bulb',
    ),
  ];
}

/// Bronze, silver, gold and platinum levels at these targets.
/// A streak counted for the achievements, which start again once the top level
/// is reached (the streak shown stays as it is): day [top] is the top, the
/// next day the first of a new run.
int _cycle(int streak, int top) =>
    streak <= 0 ? streak : (streak - 1) % top + 1;

List<Level> _lv(List<int> targets, List<String> names, {List<int?>? bases}) => [
  for (final (i, t) in targets.indexed)
    Level(Medal.values[i], t, names[i], base: bases?[i]),
];

/// How many levels there are to earn in all.
int get levelCount => achievements.fold(0, (n, a) => n + a.count);

/// The achievements a player sees (for code where `achievements` is a field).
List<Achievement> get shownAchievements => achievements;

/// What collects the badges of the languages mastered and completed. They are
/// kept for the families that count languages, and are not shown.
const collectors = <Achievement>[
  Achievement('mastery_badges', 'badges', track: Track.badges, modes: _anyMode),
  Achievement(
    completionistId,
    'laurel-wreath',
    track: Track.badges,
    modes: _anyMode,
  ),
];

/// The lex each level a game row kept paid (`id:level:lex`; a level with no
/// third part paid nothing), by achievement id.
Map<String, int> paidFrom(List<String> kept) => {
  for (final k in kept)
    if (k.split(':') case [final id, _, final lex])
      if (int.tryParse(lex) case final v? when v > 0) id: v,
};

/// The achievements a game row kept as paying nothing for a full balance.
Set<String> fullFrom(List<String> kept) => {
  for (final k in kept)
    if (k.split(':') case [final id, _, '0']) id,
};

/// The achievement levels a game row kept (`id:level`), as achievements: one
/// that is no longer there is left out.
List<Achievement> earnedFrom(List<String> kept) => topLevels([
  for (final k in kept)
    if (k.split(':') case [final id, final level, ...])
      if (achievementById(id) case final a?)
        if (int.tryParse(level) case final i? when i >= 0 && i < a.count)
          a.atLevel(i),
]);

/// Of the levels of one achievement a game earned, only the highest, in the
/// order the achievements first appear.
List<Achievement> topLevels(List<Achievement> earned) {
  final top = <String, Achievement>{};
  for (final a in earned) {
    final t = top[a.id];
    if (t == null || a.level > t.level) top[a.id] = a;
  }
  return top.values.toList();
}

/// Every achievement there is, and the collectors.
final allAchievements = <Achievement>[...achievements, ...collectors];

/// The two achievements of completing a language, and all of them.
const completionistId = 'completionist_badges';

/// What one achievement has done so far.
class AchState {
  AchState({
    this.times = 0,
    List<String>? dates,
    this.progress = 0,
    Set<String>? seen,
    this.value = 0,
    List<int>? hits,
    int? cycle,
    this.rounds = 0,
    this.base = 0,
  }) : dates = dates ?? [],
       seen = seen ?? {},
       hits = hits ?? [],
       cycle = cycle ?? times;

  /// How many times it has been earned, and on which days.
  int times;
  final List<String> dates;

  /// Progress towards the next earning (numbered achievements).
  int progress;

  /// The languages or lengths counted so far, for those tracks.
  final Set<String> seen;

  /// The number a metric achievement reads: a count, or a best so far.
  double value;

  /// How many games did what each level asks (the first one earned it), for
  /// the achievements that can be earned again.
  final List<int> hits;

  /// For the ones that count up and start again once they are done: how many
  /// levels of the round now are earned, how many rounds are done, and where
  /// the count of the languages stood when this round began.
  int cycle;
  int rounds;
  double base;

  String? get first => dates.isEmpty ? null : dates.first;
  String? get latest => dates.isEmpty ? null : dates.last;

  Map<String, dynamic> toJson() => {
    'times': times,
    'dates': dates,
    'progress': progress,
    'seen': seen.toList(),
    if (value != 0) 'value': value,
    if (hits.any((h) => h != 0)) 'hits': hits,
    if (cycle != times) 'cycle': cycle,
    if (rounds != 0) 'rounds': rounds,
    if (base != 0) 'base': base,
  };

  static AchState fromJson(Map<String, dynamic> j) => AchState(
    times: j['times'] ?? 0,
    dates: [for (final d in j['dates'] ?? []) d as String],
    progress: j['progress'] ?? 0,
    seen: {for (final x in j['seen'] ?? []) x as String},
    value: (j['value'] ?? 0).toDouble(),
    hits: [for (final h in j['hits'] ?? []) h as int],
    cycle: j['cycle'],
    rounds: j['rounds'] ?? 0,
    base: (j['base'] ?? 0).toDouble(),
  );
}

/// How a metric reads a game: the modes it looks at, and what the game does to
/// the number [AchState.value] (a count, or a best so far). A streak also keeps
/// its run so far in [AchState.progress].
class Metric {
  const Metric(this.modes, this.step);
  final Set<GameMode> modes;
  final double Function(AchState st, GameResult r) step;
}

double _best(double v, double x) => x > v ? x : v;

Metric _count(Set<GameMode> modes, bool Function(GameResult r) when) =>
    Metric(modes, (st, r) => when(r) ? st.value + 1 : st.value);

Metric _most(Set<GameMode> modes, double? Function(GameResult r) of) =>
    Metric(modes, (st, r) {
      final x = of(r);
      return x == null ? st.value : _best(st.value, x);
    });

/// The fewest guesses a win took, in [modes].
Metric _fastest(Set<GameMode> modes) => Metric(
  modes,
  (st, r) => !r.won || r.used <= 0
      ? st.value
      : (st.value == 0 || r.used < st.value ? r.used.toDouble() : st.value),
);

Metric _dailyStreak(GameMode mode) => Metric({
  mode,
}, (st, r) => r.daily ? _best(st.value, r.dailyStreak.toDouble()) : st.value);

/// What the game [r] did to the streak of [a] (a [Achievement.separate] one),
/// last seen at [mark] days when it is a daily streak; null when it neither
/// raised nor broke it.
StreakMove? streakMove(Achievement a, GameResult r, int mark) {
  final m = metrics[a.metric];
  if (!a.separate || m == null || !m.modes.contains(r.mode)) return null;
  if (a.metric == 'hintFree') {
    return r.daily ? (broke: !r.won || r.hinted, mark: 0) : null;
  }
  if (a.metric == 'streak' || a.metric.startsWith('winStreak')) {
    return (broke: a.metric == 'winStreakBlitz' ? !r.hotRun : !r.won, mark: 0);
  }
  if (a.metric == 'catchStreakLiar') return (broke: !r.liesCaught, mark: 0);
  if (!r.daily) return null;
  // lost, or a new run after a day missed
  if (r.dailyStreak <= 1) return (broke: true, mark: 0);
  // (a daily of an earlier day finished late says nothing about the run now)
  // (the daily log keeps 400 days, so a run longer than that stops counting up:
  // it is still going on)
  return r.dailyStreak > mark || r.dailyStreak > 400
      ? (broke: false, mark: r.dailyStreak)
      : null;
}

/// Wins in a row in [modes]; a loss starts again. [holds] is what a game has to
/// do, where that is not to be won.
Metric _winStreak(Set<GameMode> modes, [bool Function(GameResult r)? holds]) =>
    Metric(modes, (st, r) {
      st.progress = (holds?.call(r) ?? r.won) ? st.progress + 1 : 0;
      return _best(st.value, st.progress.toDouble());
    });

/// Longer than any word took, for a run that solved none.
const _never = 1 << 30;

/// Whether [r] was won within [secs] seconds.
bool _within(GameResult r, int secs) =>
    r.won && r.ms != null && r.ms! > 0 && r.ms! / 1000 <= secs;

/// The fewest seconds a win took, in [modes].
Metric _fastestTime(Set<GameMode> modes) => Metric(modes, (st, r) {
  final ms = r.ms;
  if (!r.won || ms == null || ms <= 0) return st.value;
  final secs = ms / 1000;
  return st.value == 0 || secs < st.value ? secs : st.value;
});

/// Wins faster than the median of the last [_medianWindow] wins in the same
/// mode (at least [_medianNeeds] of them to compare with): `seen` keeps those
/// times as `mode:n:seconds`.
const _medianWindow = 20;
const _medianNeeds = 5;
final _beatMedian = Metric(_allModes, (st, r) {
  final ms = r.ms;
  // (how long a blitz run lasted is no time to beat)
  if (r.mode == GameMode.blitz) return st.value;
  if (!r.won || ms == null || ms <= 0) return st.value;
  final secs = ms / 1000;
  final tag = '${r.mode.name}:';
  final mine = <(int, double)>[];
  for (final e in st.seen) {
    if (!e.startsWith(tag)) continue;
    final p = e.substring(tag.length).split(':');
    final n = int.tryParse(p.first),
        t = p.length > 1 ? double.tryParse(p[1]) : null;
    if (n != null && t != null) mine.add((n, t));
  }
  mine.sort((a, b) => a.$1.compareTo(b.$1));
  var value = st.value;
  if (mine.length >= _medianNeeds) {
    final times = [for (final e in mine) e.$2]..sort();
    final mid = times.length ~/ 2;
    final median = times.length.isOdd
        ? times[mid]
        : (times[mid - 1] + times[mid]) / 2;
    if (secs < median) value += 1;
  }
  final next = mine.isEmpty ? 0 : mine.last.$1 + 1;
  st.seen.add('$tag$next:${secs.toStringAsFixed(1)}');
  if (mine.length + 1 > _medianWindow) {
    st.seen.remove('$tag${mine.first.$1}:${mine.first.$2.toStringAsFixed(1)}');
  }
  return value;
});

/// The modes whose games a count of dailies looks at: every mode has a daily
/// (the rescue's starts on a date, so which of them count is asked of each
/// day, see [GameMode.hasDailyOn]).
final _dailyModes = GameMode.values.toSet();

/// Notes a solved daily of [r] in [st]'s day (a new day starts it afresh).
/// False when the game is not a solved daily, or is of an earlier day.
bool _dailyDaySeen(AchState st, GameResult r) {
  if (!r.daily || !r.won || r.date.isEmpty) return false;
  final day = st.seen.isEmpty ? null : st.seen.first;
  if (day != null && r.date.compareTo(day) < 0) return false;
  if (day != r.date) {
    st.seen
      ..clear()
      ..add(r.date);
  }
  st.seen.add(r.mode.name);
  return true;
}

Metric _style(String id) =>
    Metric(_anyMode, (st, r) => r.style == id ? 1 : st.value);

/// Every metric an achievement reads. The ones that count languages are not
/// here: they are given to [advanceAchievements] (see [_globalMetrics]).
final metrics = <String, Metric>{
  'wins': _count(_everyMode, (r) => r.won),
  'played': _count(_everyMode, (r) => true),
  'streak': Metric(_everyMode, (st, r) {
    st.progress = r.won ? st.progress + 1 : 0;
    return _best(st.value, st.progress.toDouble());
  }),
  'fastest': Metric(
    _classicOnly,
    (st, r) => !r.won || r.used <= 0
        ? st.value
        : (st.value == 0 || r.used < st.value ? r.used.toDouble() : st.value),
  ),
  'lastTry': _count(
    _classicOnly,
    (r) => r.won && r.used == r.tries && r.tries >= 4,
  ),
  'bestSkillAvg': _most(
    _classicOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'bestEvery': _most(
    _classicOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.skills.reduce(min) : null,
  ),
  'every95': _count(_classicOnly, (r) => r.wonAllAbove(95)),
  'bestLuck': _most(_classicOnly, (r) => r.won ? r.luck : null),
  'bestRisk': _most(_classicOnly, (r) => r.won ? r.risk : null),
  'bestBits': _most(_classicOnly, (r) => r.maxBits > 0 ? r.maxBits : null),
  // the modes won in, all of them counting
  'modesWon': Metric(GameMode.values.toSet(), (st, r) {
    if (r.won) st.seen.add(r.mode.name);
    return st.seen.length.toDouble();
  }),
  // the dailies solved on one day: seen holds the day first, then the modes
  // solved on it
  'dailyDay': Metric(_dailyModes, (st, r) {
    if (!_dailyDaySeen(st, r)) return st.value;
    return _best(st.value, (st.seen.length - 1).toDouble());
  }),
  // the days on which every daily was solved ('done' marks the day counted)
  'dailyFullDays': Metric(_dailyModes, (st, r) {
    if (!_dailyDaySeen(st, r)) return st.value;
    // (the themed wordle is English only: elsewhere it is not one to solve;
    // the added modes are from [dailyAddedFrom] on)
    if (st.seen.contains('done') ||
        !GameMode.loopFor(r.lang)
            .where(
              (m) =>
                  m.hasDailyOn(r.date) &&
                  (!m.added || r.date.compareTo(dailyAddedFrom) >= 0),
            )
            .every((m) => st.seen.contains(m.name))) {
      return st.value;
    }
    st.seen.add('done');
    return st.value + 1;
  }),
  'lengths': Metric(_anyMode, (st, r) {
    if (r.won) st.seen.add('${r.length}');
    return st.seen.length.toDouble();
  }),
  'won4': _count(_anyMode, (r) => r.won && r.length == 4),
  'won8': _count(_anyMode, (r) => r.won && r.length == 8),
  'dailies': _count(_everyMode, (r) => r.daily && r.won),
  'streakClassic': _dailyStreak(GameMode.classic),
  'streakQuartet': _dailyStreak(GameMode.quartet),
  'streakRelay': _dailyStreak(GameMode.relay),
  'doubles': _count(_everyMode, (r) => r.daily && r.isDouble),
  'quartetWins': _count(_quartetOnly, (r) => r.won),
  'quartetLast': _count(_quartetOnly, (r) => r.won && r.used == r.tries),
  'quartetSpare': _most(
    _quartetOnly,
    (r) => r.won ? (r.tries - r.used).toDouble() : null,
  ),
  'quartetSkill': _most(
    _quartetOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'oneEach': _count({
    GameMode.quartet,
    GameMode.relay,
  }, (r) => r.won && r.used <= 4),
  'relayChain': _count(_relayOnly, (r) => r.won && r.lateSingles),
  'quartetChain': _count(_quartetOnly, (r) => r.won && r.lateSingles),
  'relayWins': _count(_relayOnly, (r) => r.won),
  'relayLast': _count(_relayOnly, (r) => r.won && r.used == r.tries),
  'relayFree': _count(_relayOnly, (r) => r.won && r.freeRides > 0),
  'lockdownWins': _count(_lockdownOnly, (r) => r.won),
  'lockdownFlawless': _count(
    _lockdownOnly,
    (r) => r.won && r.hearts >= 3 && r.heartsLeft == r.hearts,
  ),
  'lockdownLastHeart': _count(
    _lockdownOnly,
    (r) => r.won && r.hearts >= 3 && r.heartsLeft == 1,
  ),
  'lockdownSudden': _count(_lockdownOnly, (r) => r.won && r.hearts == 1),
  'blindWins': _count(_blindOnly, (r) => r.won),
  'blindQuick': _count(_blindOnly, (r) => r.won && r.used <= 5),
  'blindLast': _count(_blindOnly, (r) => r.won && r.used == r.tries),
  'blindBrutal': _count(_blindOnly, (r) => r.won && r.tries <= 6),
  'quartetLuck': _most(_quartetOnly, (r) => r.won ? r.luck : null),
  'fastestRelay': _fastest(_relayOnly),
  'relaySkill': _most(
    _relayOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'relayLuck': _most(_relayOnly, (r) => r.won ? r.luck : null),
  'fastestLockdown': _fastest(_lockdownOnly),
  'lockdownSkill': _most(
    _lockdownOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'lockdownLuck': _most(_lockdownOnly, (r) => r.won ? r.luck : null),
  'fastestBlind': _fastest(_blindOnly),
  'blindSkill': _most(
    _blindOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'blindLuck': _most(_blindOnly, (r) => r.won ? r.luck : null),
  'streakLockdown': _dailyStreak(GameMode.lockdown),
  'streakBlind': _dailyStreak(GameMode.blind),
  'streakEquations': _dailyStreak(GameMode.equations),
  'equationWins': _count(_equationsOnly, (r) => r.won),
  'equationQuick': _count(_equationsOnly, (r) => r.won && r.used <= 4),
  'equationLast': _count(
    _equationsOnly,
    (r) => r.won && r.used == r.tries && r.tries >= 4,
  ),
  'fastestEquation': _fastest(_equationsOnly),
  'equationSkill': _most(
    _equationsOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'equationLuck': _most(_equationsOnly, (r) => r.won ? r.luck : null),
  'mastermindWins': _count(_mastermindOnly, (r) => r.won),
  'mastermindQuick': _count(_mastermindOnly, (r) => r.won && r.used <= 4),
  'fastestMastermind': _fastest(_mastermindOnly),
  'mastermindSkill': _most(
    _mastermindOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  // (a largest-pool game has no luck: its result carries none)
  'mastermindLuck': _most(_mastermindOnly, (r) => r.won ? r.luck : null),
  'equationBrutal': _count(_equationsOnly, (r) => r.won && r.tries <= 3),
  'largestWins': _count(_mastermindOnly, (r) => r.won && r.largest),
  'largestQuick': _count(
    _mastermindOnly,
    (r) => r.won && r.largest && r.used <= 7,
  ),
  'fastestLargest': Metric(
    _mastermindOnly,
    (st, r) => !r.won || !r.largest || r.used <= 0
        ? st.value
        : (st.value == 0 || r.used < st.value ? r.used.toDouble() : st.value),
  ),
  'quartetRisk': _most(_quartetOnly, (r) => r.won ? r.risk : null),
  'winStreakQuartet': _winStreak(_quartetOnly),
  'relayRisk': _most(_relayOnly, (r) => r.won ? r.risk : null),
  'winStreakRelay': _winStreak(_relayOnly),
  'lockdownRisk': _most(_lockdownOnly, (r) => r.won ? r.risk : null),
  'winStreakLockdown': _winStreak(_lockdownOnly),
  'geoRisk': _most(_themedOnly, (r) => r.won ? r.risk : null),
  'winStreakGeo': _winStreak(_themedOnly),
  'blindRisk': _most(_blindOnly, (r) => r.won ? r.risk : null),
  'winStreakBlind': _winStreak(_blindOnly),
  'equationRisk': _most(_equationsOnly, (r) => r.won ? r.risk : null),
  'winStreakEquation': _winStreak(_equationsOnly),
  'mastermindRisk': _most(_mastermindOnly, (r) => r.won ? r.risk : null),
  'winStreakMastermind': _winStreak(_mastermindOnly),
  'timeClassic': _fastestTime(_classicOnly),
  'timeQuartet': _fastestTime(_quartetOnly),
  'timeRelay': _fastestTime(_relayOnly),
  'timeLockdown': _fastestTime(_lockdownOnly),
  'timeGeo': _fastestTime(_themedOnly),
  'timeBlind': _fastestTime(_blindOnly),
  'timeEquation': _fastestTime(_equationsOnly),
  'timeMastermind': _fastestTime(_mastermindOnly),
  'streakThemed': _dailyStreak(GameMode.themed),
  'streakMastermind': _dailyStreak(GameMode.mastermind),
  'geoLuck': _most(_themedOnly, (r) => r.won ? r.luck : null),
  'geoSkill': _most(
    _themedOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'fastestGeo': _fastest(_themedOnly),
  'beatMedian': _beatMedian,
  'hintFree': Metric(_dailyModes, (st, r) {
    if (!r.daily) return st.value;
    st.progress = r.won && !r.hinted ? st.progress + 1 : 0;
    return _best(st.value, st.progress.toDouble());
  }),
  // the one-time ones: counted once, never again (see Achievement.cycles)
  'onceFlawless': _count(
    _allModes,
    (r) => r.won && r.skills.length >= 3 && r.skills.every((s) => s >= 99),
  ),
  'onceUnlucky': _count(_allModes, (r) => r.won && (r.luck ?? 0) <= -60),
  'onceRoller': _count(_allModes, (r) => r.won && (r.risk ?? 0) >= 75),
  'onceFour': _count(_quartetOnly, (r) => r.won && r.used <= 6),
  'onceBaton': _count(_relayOnly, (r) => r.won && r.used <= 6),
  'duoWins': _count(_duoOnly, (r) => r.won),
  'duoLast': _count(_duoOnly, (r) => r.won && r.used == r.tries),
  'duoTwin': _count(_duoOnly, (r) => r.won && r.used <= 4),
  'fastestDuo': _fastest(_duoOnly),
  'duoSkill': _most(
    _duoOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'duoLuck': _most(_duoOnly, (r) => r.won ? r.luck : null),
  'duoRisk': _most(_duoOnly, (r) => r.won ? r.risk : null),
  'timeDuo': _fastestTime(_duoOnly),
  'streakDuo': _dailyStreak(GameMode.duo),
  'winStreakDuo': _winStreak(_duoOnly),
  'liarWins': _count(_liarOnly, (r) => r.won),
  'liarQuick': _count(_liarOnly, (r) => r.won && r.used <= 6),
  'liarCaught': _count(_liarOnly, (r) => r.won && r.liesCaught),
  'fastestLiar': _fastest(_liarOnly),
  'timeLiar': _fastestTime(_liarOnly),
  'streakLiar': _dailyStreak(GameMode.liar),
  'rescueWins': _count(_rescueOnly, (r) => r.won),
  'fastestRescue': _fastest(_rescueOnly),
  'rescueSkill': _most(
    _rescueOnly,
    (r) => r.won && r.skills.isNotEmpty ? r.avgSkill : null,
  ),
  'timeRescue': _fastestTime(_rescueOnly),
  'streakRescue': _dailyStreak(GameMode.rescue),
  'catchStreakLiar': _winStreak(_liarOnly, (r) => r.liesCaught),
  'blitzWords': Metric(_blitzOnly, (st, r) => st.value + (r.run?.solved ?? 0)),
  'blitzRun': _most(_blitzOnly, (r) => r.run?.solved.toDouble()),
  'blitzQuick': Metric(_blitzOnly, (st, r) => st.value + (r.run?.quick ?? 0)),
  'timeBlitz': Metric(_blitzOnly, (st, r) {
    final secs = (r.run?.fastest ?? 0) / 1000;
    return secs > 0 && (st.value == 0 || secs < st.value) ? secs : st.value;
  }),
  'blitzClean': _count(
    _blitzOnly,
    (r) => r.run != null && r.run!.solved >= 3 && r.run!.missed == 0,
  ),
  'streakBlitz': _dailyStreak(GameMode.blitz),
  'winStreakBlitz': _winStreak(_blitzOnly, (r) => r.hotRun),
  for (final p in playstyles) 'style_${p.id}': _style(p.id),
  'styleChanges': _count(_anyMode, (r) => r.styleChanged),
  'stylesWorn': Metric(
    _anyMode,
    (st, r) => _best(st.value, r.stylesHeld.toDouble()),
  ),
};

void _ensureHits(Achievement a, AchState st) {
  while (st.hits.length < a.count) {
    st.hits.add(0);
  }
}

/// Earns every level [st]'s number has now reached, in order (one game can earn
/// several), adding them to [earned].
void _earnLevels(
  List<Achievement> earned,
  Achievement a,
  AchState st,
  String today,
  int languages, {
  double? count,
  int words = 0,
}) {
  if (!a.cycles) {
    while (st.times < a.count &&
        a.reached(st.times, st.value, languages: languages, words: words)) {
      earned.add(a.atLevel(st.times));
      st.times++;
      st.cycle = st.times;
      st.dates.add(today);
    }
    return;
  }
  // it counts up and starts again: each level is counted every round, and the
  // medal stays once earned
  _ensureHits(a, st);
  while (st.cycle < a.count &&
      a.reached(st.cycle, st.value, languages: languages, words: words)) {
    // (the first win of a later round is not earned again)
    if (!(a.firstOnce && st.cycle == 0 && st.rounds > 0)) {
      earned.add(a.atLevel(st.cycle));
      st.hits[st.cycle]++;
    }
    if (st.cycle >= st.times) {
      st.times = st.cycle + 1;
      st.dates.add(today);
    }
    st.cycle++;
  }
  if (st.cycle >= a.count) {
    st.rounds++;
    st.cycle = 0;
    st.value = 0;
    st.progress = 0;
    st.seen.clear();
    if (count != null) st.base = count;
  }
}

/// How a learn event moves a number: what it does to [AchState.value].
typedef LearnStep = double Function(AchState st, LearnEvent e);

/// The metrics of a learn achievement that each mode has for itself. Practice
/// shows the answer, so what it counts is the quality of the guesses (a word
/// typed straight in does not count); the drills hide it.
final _perModeLearn = <String, LearnStep>{
  'learnWords': (st, e) =>
      e.kind == LearnKind.free && e.questions >= 2 && e.avgSkill >= 80
      ? st.value + 1
      : st.value,
  'learnFlawless': (st, e) =>
      e.kind == LearnKind.free && e.questions >= 3 && e.flawless
      ? st.value + 1
      : st.value,
  'learnUnaided': (st, e) =>
      e.kind == LearnKind.free &&
          e.questions >= 2 &&
          e.hints == 0 &&
          e.avgSkill >= 90
      ? st.value + 1
      : st.value,
  'learnRounds': (st, e) =>
      e.kind == LearnKind.choose ? st.value + 1 : st.value,
  'learnPerfect': (st, e) =>
      e.kind == LearnKind.choose &&
          e.flawless &&
          e.questions >= drillRoundLength
      ? st.value + 1
      : st.value,
  'learnClosing': (st, e) =>
      e.kind == LearnKind.closing ? st.value + 1 : st.value,
  'learnClosingPerfect': (st, e) =>
      e.kind == LearnKind.closing &&
          e.flawless &&
          e.questions >= drillRoundLength
      ? st.value + 1
      : st.value,
  'learnClue': (st, e) => e.kind == LearnKind.clue ? st.value + 1 : st.value,
  'learnClueSharp': (st, e) =>
      e.kind == LearnKind.clue && e.flawless && e.questions >= clueRoundLength
      ? st.value + 1
      : st.value,
  // a sequence is one event: its skill against the best found is avgSkill
  'learnSequences': (st, e) => e.kind == LearnKind.sequence && e.avgSkill >= 70
      ? st.value + 1
      : st.value,
  'learnSequenceSharp': (st, e) =>
      e.kind == LearnKind.sequence && e.avgSkill >= 90
      ? st.value + 1
      : st.value,
  'learnSequenceBest': (st, e) =>
      e.kind == LearnKind.sequence && e.avgSkill >= 99
      ? st.value + 1
      : st.value,
};

/// The metric of [base] for [mode]: classic's keep their names, the others'
/// are suffixed with the mode.
String learnMetricOf(String base, GameMode mode) =>
    mode == GameMode.classic ? base : '${base}_${mode.name}';

/// Every metric a learn achievement reads, each of its own mode.
final learnMetrics = <String, LearnStep>{
  for (final m in _learnModes)
    for (final r in _perModeLearn.entries)
      learnMetricOf(r.key, m): (st, e) =>
          e.mode == m ? r.value(st, e) : st.value,
};

/// Applies one finished piece of learning to the learn achievements in
/// [states] and returns the levels it earned. Pure, like [advanceAchievements];
/// the events are applied oldest first, so the log can be replayed.
List<Achievement> advanceLearnAchievements(
  Map<String, AchState> states,
  LearnEvent e,
) {
  final earned = <Achievement>[];
  for (final a in allAchievements.where((a) => a.learn)) {
    final st = states.putIfAbsent(a.id, AchState.new);
    st.value = learnMetrics[a.metric]!(st, e);
    _earnLevels(earned, a, st, e.date, 0);
  }
  return earned;
}

/// Moves the achievements that read a count the personal dictionary keeps (see
/// [_dictionaryCounts]) to [counts], and returns the levels that earned. [words]
/// is how many words the language has, for "every word". Pure, like
/// [advanceAchievements].
List<Achievement> advanceCounted(
  Map<String, AchState> states,
  String today, {
  required Map<String, int> counts,
  int words = 0,
}) {
  final earned = <Achievement>[];
  for (final a in achievements) {
    if (!_dictionaryCounts.contains(a.metric)) continue;
    final st = states.putIfAbsent(a.id, AchState.new);
    st.value = (counts[a.metric] ?? 0).toDouble();
    _earnLevels(earned, a, st, today, 0, words: words);
  }
  return earned;
}

/// Applies one finished game to every achievement's state and returns the
/// ones it earned. Pure, so it is tested without any storage.
///
/// [mastered] is the codes of the languages whose mastery is complete now; the
/// badges are collected from it and never taken away. [counts] are the numbers
/// of the metrics that count languages (`langs`, `mastered`, `completed`) and
/// [languages] how many there are.
List<Achievement> advanceAchievements(
  Map<String, AchState> states,
  GameResult r,
  String today, {
  Set<String> mastered = const {},
  Map<String, int> counts = const {},
  int languages = 0,
  int words = 0,
}) {
  final earned = <Achievement>[];
  void ensureHits(Achievement a, AchState st) => _ensureHits(a, st);
  void earnLevels(Achievement a, AchState st, {double? count}) =>
      _earnLevels(earned, a, st, today, languages, count: count, words: words);

  for (final a in allAchievements) {
    final st = states.putIfAbsent(a.id, AchState.new);
    // earned by the app itself, from everything kept: see AppState.recordGame
    if (a.id == completionistId || a.metric == 'fullSet') continue;
    if (a.track == Track.badges) {
      final fresh = mastered.difference(st.seen);
      if (fresh.isNotEmpty) {
        st.seen.addAll(fresh);
        st.progress = st.seen.length;
        for (final _ in fresh) {
          st.times++;
          st.dates.add(today);
        }
        earned.add(a);
      }
      continue;
    }
    if (a.track != Track.metric) continue;
    // learn mode's are advanced by advanceLearnAchievements
    if (a.learn) continue;
    final m = metrics[a.metric];
    if (m == null) {
      // a metric that counts languages: the languages now, less those when the
      // round began
      final now = (counts[a.metric] ?? 0).toDouble();
      st.value = now - st.base;
      earnLevels(a, st, count: now);
      continue;
    }
    // a game played in a mode the metric is not about leaves it alone: it
    // neither counts nor breaks a streak
    if (!m.modes.contains(r.mode)) continue;
    st.value = m.step(st, r);
    final before = st.times;
    earnLevels(a, st);
    // a game that does what a level asks counts again, once it is earned, and
    // is an unlock again; a streak counts the runs that get to each level
    final hit = a.hit;
    final run = _runMetrics.contains(a.metric);
    if (hit != null || run) {
      ensureHits(a, st);
      for (var i = 0; i < st.times && i < a.count; i++) {
        final t = a.levels[i].target;
        if (run ? st.progress == t : hit!(r, t)) {
          st.hits[i]++;
          // (a level earned for the first time was added by earnLevels)
          if (i < before) earned.add(a.atLevel(i));
        }
      }
    }
    // a run that has got to the top level starts again, for these (the streak
    // shown is another count)
    if (run && a.metric != 'hintFree' && st.progress >= a.levels.last.target) {
      st.progress = 0;
    }
  }
  return earned;
}

/// How far a player has got with one daily word: the guesses so far (so that
/// leaving and coming back resumes it, and cannot reroll it) and, once it is
/// over, whether it was won.
class DailyEntry {
  const DailyEntry(this.guesses, [this.won, this.hearts]);
  final List<String> guesses;

  /// The hearts a lockdown daily has left, so that closing the page does not
  /// give them back; null for the other modes.
  final int? hearts;

  /// Null while the daily is still being played.
  final bool? won;

  bool get over => won != null;

  Map<String, dynamic> toJson() => {
    'g': guesses,
    if (won != null) 'w': won! ? 1 : 0,
    if (hearts != null) 'h': hearts,
  };

  static DailyEntry fromJson(Map<String, dynamic> j) => DailyEntry(
    [for (final g in j['g'] ?? []) g as String],
    j['w'] == null ? null : j['w'] == 1,
    j['h'] is int ? j['h'] as int : null,
  );
}

/// Settings, stats and achievements, kept in shared_preferences
/// (localStorage on the web). Every read and write tolerates failure: the
/// game must still play with storage blocked.
class AppState extends ChangeNotifier {
  String lang = 'en';
  int length = 5;
  int tries = 6;
  Helper helper = Helper.full;
  GameMode mode = GameMode.classic;

  /// Light, dark, or whichever the device is set to.
  ThemeMode themeMode = ThemeMode.system;

  /// True black: the dark theme on #000000, whenever the app is dark, chosen
  /// or following the device. A setting of its own, kept whatever the theme.
  bool blackTheme = false;

  /// The theme as stored: 0 system, 1 light, 2 dark, 3 dark on true black.
  /// Under system and light, true black is stored apart, as `black`.
  int get themeIndex => blackTheme && themeMode == ThemeMode.dark
      ? maxThemeIndex
      : themeMode.index;

  /// The highest stored theme index (black).
  static const maxThemeIndex = 3;

  /// Reads a stored theme [i] with the stored `black` [flag] (null when none
  /// was kept). Black is a theme of its own: true black kept under "system",
  /// from when it was a switch, becomes the black theme, and under light it is
  /// dropped. A plain dark (2) never has true black.
  void _setThemeIndex(int i, bool? flag) {
    final three = i == maxThemeIndex;
    final followed = i == ThemeMode.system.index && (flag ?? false);
    themeMode = three || followed ? ThemeMode.dark : ThemeMode.values[i];
    blackTheme = three || followed;
  }

  /// The theme as chosen in settings.
  ThemeChoice get themeChoice => switch (themeMode) {
    ThemeMode.light => ThemeChoice.light,
    ThemeMode.dark => blackTheme ? ThemeChoice.black : ThemeChoice.dark,
    ThemeMode.system => ThemeChoice.system,
  };

  void setThemeChoice(ThemeChoice t) => setup(
    themeMode: switch (t) {
      ThemeChoice.light => ThemeMode.light,
      ThemeChoice.dark || ThemeChoice.black => ThemeMode.dark,
      ThemeChoice.system => ThemeMode.system,
    },
    black: t == ThemeChoice.black,
  );

  /// Quartet and relay race: the chance, in percent, that answers share a letter.
  int share = 10;

  /// How the answer of an ordinary game is drawn: see [Draw]. A daily has its
  /// own rule (the sigmoid curve, from [dailyCurveFrom]). Each mode keeps its
  /// own; one that has not been chosen yet has [_drawDefault], which is what
  /// the single setting of an earlier version was.
  Draw _drawDefault = Draw.sigmoid;
  final Map<GameMode, Draw> _draws = {};

  /// The draw of [m]. The themed wordle draws by the curve or every place
  /// alike: there is no frequency of use for a place.
  Draw drawOf(GameMode m) {
    final d = _draws[m] ?? _drawDefault;
    return m == GameMode.themed && d == Draw.frequency ? Draw.sigmoid : d;
  }

  /// The draw of the mode in view.
  Draw get draw => drawOf(mode);
  set draw(Draw d) => _draws[mode] = d;

  /// Sets the draw of [m] without changing the mode in view (the mode settings
  /// page edits the free play settings of any mode).
  void setDrawOf(GameMode m, Draw d) {
    _draws[m] = d;
    try {
      _w('draws', _prefs?.setString('draws', jsonEncode(_drawsJson)));
    } catch (e) {
      appLog.w('store', 'could not save the draws: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// The draws that were chosen, by mode name, as they are saved.
  Map<String, int> get _drawsJson => {
    for (final e in _draws.entries) e.key.name: e.value.index,
  };

  void _readDraws(Object? j) {
    if (j is! Map) return;
    for (final e in j.entries) {
      final m = GameMode.values.where((x) => x.name == e.key).firstOrNull;
      final i = e.value;
      if (m != null && i is int && i >= 0 && i < Draw.values.length) {
        _draws[m] = Draw.values[i];
      }
    }
  }

  bool seenHowTo = false;

  /// Whether an update also saves its backup in the Downloads folder (it always
  /// saves one in the app's own storage). On until turned off.
  bool downloadsBackup = true;

  void setDownloadsBackup(bool on) {
    downloadsBackup = on;
    try {
      _w('downloadsBackup', _prefs?.setBool('downloadsBackup', on));
    } catch (e) {
      appLog.w(
        'store',
        'could not save downloads backup setting: ${e.runtimeType}',
      );
    }
    notifyListeners();
  }

  /// The version of the app that last ran, to notice the first start of a new one.
  String? lastRunVersion;

  void noteRunVersion(String v) {
    lastRunVersion = v;
    try {
      _w('lastRunVersion', _prefs?.setString('lastRunVersion', v));
    } catch (e) {
      appLog.w('store', 'could not save run version: ${e.runtimeType}');
    }
  }

  /// The version whose changes the player has been shown (see changelog.dart).
  String? changelogSeen;

  void noteChangelogSeen(String v) {
    changelogSeen = v;
    try {
      _w('changelogSeen', _prefs?.setString('changelogSeen', v));
    } catch (e) {
      appLog.w('store', 'could not save changelog seen: ${e.runtimeType}');
    }
  }

  /// Whether sounds play (the crack of a heart in lockdown). On until turned off.
  bool sound = true;

  void setSound(bool on) {
    sound = on;
    try {
      _w('sound', _prefs?.setBool('sound', on));
    } catch (e) {
      appLog.w('store', 'could not save sound setting: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// The look of the tiles (see lib/tiles/): the design by number (0 plain),
  /// the plain tile's texture and the letter font. What is not open is kept but
  /// not drawn. [tileLookChanges] ticks when the tiles must be redrawn.
  int tileStyle = 0;
  String tileTexture = noTexture;
  String tileFont = defaultTileFont;
  final tileLookChanges = ValueNotifier(0);

  /// The Play version's one-time purchase (see lib/tiles/supporter.dart); not
  /// part of a backup.
  bool supporter = false;

  void setTileStyle(int n) {
    if (n < 0 || n >= tileStyleNames.length) return;
    tileStyle = n;
    _saveSetting('tileStyle', () => _prefs?.setInt('tileStyle', n));
    _tilesChanged();
  }

  void setTileTexture(String name) {
    if (!tileTextureNames.contains(name)) return;
    tileTexture = name;
    _saveSetting('tileTexture', () => _prefs?.setString('tileTexture', name));
    _tilesChanged();
  }

  void setTileFont(String id) {
    if (!tileFonts.containsKey(id)) return;
    tileFont = id;
    _saveSetting('tileFont', () => _prefs?.setString('tileFont', id));
    _tilesChanged();
  }

  /// The styles and textures that were open when last looked at (`s7`,
  /// `tdenim`): what is open and not here is new.
  Set<String> tilesSeen = {};

  void markTilesSeen(Iterable<String> keys) {
    if (_addTiles(tilesSeen, 'tilesSeen', keys)) notifyListeners();
  }

  /// The styles and textures that need no end panel card any more: shown on
  /// one, or earned before there were cards (those wait in settings).
  Set<String> tilesAnnounced = {};

  void markTilesAnnounced(Iterable<String> keys) =>
      _addTiles(tilesAnnounced, 'tilesAnnounced', keys);

  bool _addTiles(Set<String> set, String key, Iterable<String> keys) {
    final before = set.length;
    set.addAll(keys);
    if (set.length == before) return false;
    _saveSetting(key, () => _prefs?.setStringList(key, set.toList()));
    return true;
  }

  /// The styles and textures that are the player's for good (`s7`, `tdenim`):
  /// every one that was ever open, so that a change of what opens what takes
  /// nothing away.
  Set<String> tilesOwned = {};

  /// Whether [tilesOwned] has been read or worked out, so it may be written:
  /// false when storage could not be read, to try again next time.
  bool _tilesOwnedReady = false;

  /// Reads [tilesOwned]. The first time, it is worked out from what is stored
  /// by the earlier rules (see [legacyTiles]), before the retired
  /// achievements are dropped from it.
  void _readTilesOwned(SharedPreferences p) {
    try {
      final kept = p.get('tilesOwned');
      if (kept is List) {
        tilesOwned = kept.whereType<String>().where(isTileKey).toSet();
      } else {
        Object? read(String key) {
          final s = p.getString(key);
          return s == null ? null : jsonDecode(s);
        }

        final byLang = read('achLang');
        final seen = p.get('tilesSeen'), told = p.get('tilesAnnounced');
        tilesOwned = legacyTiles(
          achievements: [
            read('ach') ?? read('unlocked'),
            if (byLang is Map) ...byLang.values,
          ],
          style: p.get('tileStyle'),
          texture: p.get('tileTexture'),
          seen: [if (seen is List) ...seen, if (told is List) ...told],
        );
      }
      _tilesOwnedReady = true;
      _saveTilesOwned();
    } catch (e) {
      appLog.w('store', 'could not read the owned tiles: ${e.runtimeType}');
      tilesOwned = {};
      _tilesOwnedReady = false;
    }
  }

  void _saveTilesOwned() {
    if (!_tilesOwnedReady) return;
    _saveSetting(
      'tilesOwned',
      () => _prefs?.setStringList('tilesOwned', tilesOwned.toList()..sort()),
    );
  }

  /// Adds what is open now to [tilesOwned].
  void _keepTiles() {
    final before = tilesOwned.length;
    tilesOwned.addAll(_earnedTiles());
    if (tilesOwned.length != before) _saveTilesOwned();
  }

  Set<String> _earnedTiles() => {
    for (final e in styleUnlocks.entries)
      if (earnedAnywhere(e.value.$1, e.value.$2)) 's${e.key}',
    for (final e in textureUnlocks.entries)
      if (earnedAnywhere(e.value.$1, e.value.$2)) 't${e.key}',
  };

  void setSupporter(bool owned) {
    supporter = owned;
    _saveSetting('supporter', () => _prefs?.setBool('supporter', owned));
    _tilesChanged();
  }

  void _tilesChanged() {
    tileLookChanges.value++;
    notifyListeners();
  }

  /// The choices as read from preferences or a backup: what this version does
  /// not know is left as it is.
  void _setTileLook(Object? style, Object? texture, Object? font) {
    if (style is int && style >= 0 && style < tileStyleNames.length) {
      tileStyle = style;
    }
    if (tileTextureNames.contains(texture)) tileTexture = texture! as String;
    if (tileFonts.containsKey(font)) tileFont = font! as String;
    tileLookChanges.value++;
  }

  /// Whether level [level] of achievement [id] has been earned, in any language.
  bool earnedAnywhere(String id, int level) =>
      (_globalAch[id]?.times ?? 0) > level ||
      _langAch.values.any((m) => (m[id]?.times ?? 0) > level);

  /// The hearts of an ordinary lockdown game: one of [lockdownHearts].
  int hearts = 5;

  /// The tries of a blind game: one of [blindTriesLevels].
  int blindTries = 10;

  /// The length of an equation, in tiles: one of [equationLengths].
  int eqLength = 8;

  /// The tries of a free-play equations game: one of [equationTriesLevels]. Its
  /// own setting, so it never moves [tries], which the word modes share.
  int eqTries = 5;

  /// The mode browsed in learn, if one was chosen there (see [learnMode]).
  GameMode? _learnMode;

  /// The mode the learn tab's how to play bar shows, when the learner turned it
  /// (else free play's). Not saved.
  GameMode? _learnBar;
  GameMode get learnBarMode => _learnBar ?? mode;
  void setLearnBarMode(GameMode m) {
    if (_learnBar == m) return;
    _learnBar = m;
    notifyListeners();
  }

  /// The mode the learn pages are about. Browsing a mode in learn changes only
  /// this, never the free play [mode], so the streak card, the playstyle, the
  /// solver and the free play bar stay on the mode being played. Until a mode
  /// is browsed (and again once a free play mode is chosen) it is the free play
  /// mode; geography outside English falls back to it too.
  GameMode get learnMode {
    final m = _learnMode ?? mode;
    return m == GameMode.themed && lang != 'en' ? mode : m;
  }

  /// Browses [m] in learn, leaving the free play mode as it is.
  void setLearnMode(GameMode m) {
    if (_learnMode == m) return;
    _learnMode = m;
    notifyListeners();
  }

  /// The chances the learn pages weigh the words by: as the game does, every
  /// equation and every word of the mastermind is as likely as the next.
  Draw get learnDraw =>
      learnMode == GameMode.equations || learnMode == GameMode.mastermind
      ? Draw.equal
      : drawOf(learnMode);

  /// The length the learn pages work at, whatever free play is set to: every
  /// word mode learns at [learnWordLength] letters, the equations at
  /// [learnEquationLength] tiles (#261).
  int get learnLength => learnLengthOf(learnMode);

  /// The length learn works at in [m].
  static int learnLengthOf(GameMode m) =>
      m == GameMode.equations ? learnEquationLength : learnWordLength;

  /// The one length every word mode is learnt at.
  static const learnWordLength = 5;

  /// The one length the equations are learnt at.
  static const learnEquationLength = 8;

  /// Whether the mastermind always keeps the largest pool, not a random one.
  bool mastermindLargest = false;

  /// Whether a blind game marks what its counts settle and keeps the colours
  /// the player pencils possible. Off, the player marks whatever they like.
  bool blindAssist = true;

  /// The interface language chosen ("es"), or null to follow the phone's. Apart
  /// from [lang], the language of the words.
  String? uiLang;

  /// What a backup holds when [uiLang] is null.
  static const followPhone = 'system';

  void setUiLang(String? code) {
    uiLang = code;
    _saveUiLang();
    applyUiLang(uiLang);
    notifyListeners();
  }

  void _saveUiLang() {
    final code = uiLang;
    _saveSetting(
      'uiLang',
      () => code == null
          ? _prefs?.remove('uiLang')
          : _prefs?.setString('uiLang', code),
    );
  }

  /// High contrast: pure ground and text, full-strength edges.
  bool contrast = false;

  /// The colour vision the tiles are coloured for. Anything but
  /// [ColourVision.off] also puts a mark (a bar or a ring) on each coloured
  /// tile and key.
  ColourVision colourVision = ColourVision.off;

  /// Whether the colour-blind tiles are on, of whichever kind.
  bool get colourBlind => colourVision != ColourVision.off;

  /// The text size steps: small, normal, large, huge.
  static const textScales = [.85, 1.0, 1.15, 1.35];

  /// The text size step chosen (an index of [textScales]); 1 is normal.
  int textSize = 1;

  /// The factor the text is drawn at.
  double get textScale => textScales[textSize.clamp(0, textScales.length - 1)];

  /// The modes whose guessed rows shrink to thin strips. Each mode keeps its
  /// own; a pinch on a board changes the one being played.
  final Set<GameMode> squishModes = {GameMode.quartet, GameMode.relay};

  bool squishIn(GameMode m) => squishModes.contains(m);

  /// Whether the app's language and the puzzles' are one choice: the language
  /// switched to for puzzles is then the app's too.
  bool langsLinked = true;

  /// Links or parts the two languages. Linking puts the app in the puzzles'.
  void setLangsLinked(bool on) {
    langsLinked = on;
    _saveSetting('langsLinked', () => _prefs?.setBool('langsLinked', on));
    if (on && enabledUiLangs.contains(lang)) {
      setUiLang(lang);
    } else {
      notifyListeners();
    }
  }

  void setContrast(bool on) {
    contrast = on;
    _saveSetting('contrast', () => _prefs?.setBool('contrast', on));
    notifyListeners();
  }

  void setColourVision(ColourVision v) {
    colourVision = v;
    _saveSetting(
      'colourVision',
      () => _prefs?.setString('colourVision', v.name),
    );
    // (kept for an older version of the app reading a backup)
    _saveSetting(
      'colourBlind',
      () => _prefs?.setBool('colourBlind', colourBlind),
    );
    notifyListeners();
  }

  void setTextSize(int i) {
    textSize = i.clamp(0, textScales.length - 1);
    _saveSetting('textSize', () => _prefs?.setInt('textSize', textSize));
    notifyListeners();
  }

  void setSquishIn(GameMode m, bool on) {
    if (!(on ? squishModes.add(m) : squishModes.remove(m))) return;
    _saveSquish();
    notifyListeners();
  }

  void _saveSquish() => _saveSetting(
    'squishModes',
    () => _prefs?.setStringList('squishModes', [
      for (final m in squishModes) m.name,
    ]),
  );

  void _setSquishNames(Iterable<Object?> names) => squishModes
    ..clear()
    ..addAll(GameMode.values.where((m) => names.contains(m.name)));

  void _saveSetting(String key, Future<bool>? Function() write) {
    try {
      _w(key, write());
    } catch (e) {
      appLog.w('store', 'could not save $key setting: ${e.runtimeType}');
    }
  }

  /// Whether presses give a short vibration (on a phone). On until turned off.
  bool haptics = true;

  void setHaptics(bool on) {
    haptics = on;
    try {
      _w('haptics', _prefs?.setBool('haptics', on));
    } catch (e) {
      appLog.w('store', 'could not save haptics setting: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// The reminders of each language: on or off, the times and the weekdays
  /// (see reminders.dart). A language not in the map has them off.
  final Map<String, ReminderSettings> remindersByLang = {};

  ReminderSettings remindersOf(String lang) =>
      remindersByLang[lang] ?? const ReminderSettings();

  void setRemindersOf(String lang, ReminderSettings r) {
    if (r == remindersOf(lang)) return;
    remindersByLang[lang] = r;
    _saveReminders();
    notifyListeners();
  }

  /// The reminders of the language in use.
  ReminderSettings get reminders => remindersOf(lang);

  void setReminders(ReminderSettings r) => setRemindersOf(lang, r);

  void _saveReminders() {
    try {
      _w(
        'remindersByLang',
        _prefs?.setString('remindersByLang', jsonEncode(_remindersJson())),
      );
    } catch (e) {
      appLog.w('store', 'reminders not saved ${e.runtimeType}');
    }
  }

  Map<String, Object> _remindersJson() => {
    for (final e in remindersByLang.entries) e.key: e.value.toJson(),
  };

  /// Reads the reminders of every language from [byLang] (what
  /// [_remindersJson] wrote). Settings saved before they were per language
  /// ([legacy], one set) become those of [lang], the language they were for.
  void _readReminders(Object? byLang, Object? legacy, String lang) {
    try {
      final raw = byLang is String ? jsonDecode(byLang) : byLang;
      if (raw is Map) {
        remindersByLang
          ..clear()
          ..addAll({
            for (final e in raw.entries)
              if (e.key is String)
                e.key as String: ReminderSettings.fromJson(e.value),
          });
      } else if (legacy != null) {
        remindersByLang
          ..clear()
          ..[lang] = ReminderSettings.fromJson(
            legacy is String ? jsonDecode(legacy) : legacy,
          );
      }
    } catch (e) {
      appLog.w('store', 'reminders not read ${e.runtimeType}');
    }
  }

  /// Whether the app looks for a newer version by itself each time it opens,
  /// and says so in a toast when there is one. On unless switched off: each
  /// check is one request to GitHub.
  bool autoUpdateCheck = true;

  /// When the last check that got an answer was, and the newest version it found
  /// (null when it found none newer).
  DateTime? lastUpdateCheck;
  String? latestRelease;

  void setAutoUpdateCheck(bool on) {
    autoUpdateCheck = on;
    try {
      _w('autoUpdateCheck', _prefs?.setBool('autoUpdateCheck', on));
    } catch (e) {
      appLog.w(
        'store',
        'could not save auto update check setting: ${e.runtimeType}',
      );
    }
    notifyListeners();
  }

  /// Remembers a check that got an answer, and the version it found.
  void noteUpdateCheck({required String? latest}) {
    lastUpdateCheck = DateTime.now();
    latestRelease = latest;
    try {
      _w(
        'lastUpdateCheck',
        _prefs?.setInt(
          'lastUpdateCheck',
          lastUpdateCheck!.millisecondsSinceEpoch,
        ),
      );
      _w('latestRelease', _prefs?.setString('latestRelease', latest ?? ''));
    } catch (e) {
      appLog.w('store', 'could not save latest release: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// Whether settings have been read, so first-run decisions wait for them.
  bool loaded = false;

  /// Whether this browser can remember anything; first-run help is shown only
  /// when it can, or it would reappear on every visit.
  bool get canRemember => _prefs != null;
  Stats stats = Stats();

  // Achievements: the global ones (see [Achievement.global]) in one map, and the
  // rest in a map for each language.
  final Map<String, AchState> _globalAch = {};
  final Map<String, Map<String, AchState>> _langAch = {};

  /// The achievement states in view for [l]: the global ones and that
  /// language's. It is a live view: a state put into it is kept where it
  /// belongs (a global achievement with the global ones, any other with [l]).
  Map<String, AchState> achOf(String l) => _AchView(this, l);

  /// The achievements in view for the language being played.
  Map<String, AchState> get ach => achOf(lang);
  set ach(Map<String, AchState> all) => setAch(lang, all);

  /// Replaces the achievements: the global ones, and those of [l].
  void setAch(String l, Map<String, AchState> all) {
    final ids = {for (final a in allAchievements.where((a) => a.global)) a.id};
    _globalAch
      ..clear()
      ..addAll({
        for (final e in all.entries)
          if (ids.contains(e.key)) e.key: e.value,
      });
    _langAch[l] = {
      for (final e in all.entries)
        if (!ids.contains(e.key)) e.key: e.value,
    };
  }

  /// The languages that have achievements of their own.
  Iterable<String> get achLanguages => _langAch.keys;

  /// The languages the player has played, from the history and what is kept.
  Set<String> get playedLanguages => {
    for (final g in history.scoredGames) g.lang,
    ..._langAch.keys,
    ..._styles.keys.where((k) => !k.contains('|')),
    ..._dailyLogs.keys.where((k) => !k.contains('|')),
    lang,
  };

  /// The languages whose mastery the last recorded game completed.
  List<Language> lastMastered = const [];

  /// Whether every achievement that belongs to one language (the global ones,
  /// which count languages, aside) has been earned in [l].
  bool completedIn(String l) {
    final mine = achOf(l);
    return achievements
        .where((a) => !a.global)
        .every((a) => (mine[a.id]?.times ?? 0) >= a.count);
  }

  /// The languages every one of whose own achievements has been earned.
  Set<String> completedLanguages() => {
    for (final l in playedLanguages)
      if (completedIn(l)) l,
  };

  /// Adds the badge of each language newly completed to the completionist, and
  /// moves the achievements that count completed languages. Returns what was
  /// earned.
  List<Achievement> _grantCompletion(String today) {
    final earned = <Achievement>[];
    final done = completedLanguages();
    final badges = _globalAch.putIfAbsent(completionistId, AchState.new);
    final fresh = done.difference(badges.seen);
    if (fresh.isNotEmpty) {
      badges.seen.addAll(fresh);
      badges.progress = badges.seen.length;
      for (final _ in fresh) {
        badges.times++;
        badges.dates.add(today);
      }
      earned.add(achievementById(completionistId)!);
    }
    final languages = (WordBank.loadedLanguages ?? const <Language>[]).length;
    for (final a in achievements.where((a) => a.metric == 'completed')) {
      final st = _globalAch.putIfAbsent(a.id, AchState.new);
      st.value = badges.seen.length.toDouble();
      while (st.times < a.count &&
          a.reached(st.times, st.value, languages: languages)) {
        earned.add(a.atLevel(st.times));
        st.times++;
        st.dates.add(today);
      }
    }
    // the full set: a level is earned once that level of every other
    // achievement has been, in any language
    final set = achievements.firstWhere((a) => a.metric == 'fullSet');
    final full = _globalAch.putIfAbsent(set.id, AchState.new);
    final tiers = fullSetTiers();
    full.value = tiers.toDouble();
    while (full.times < set.count && tiers > full.times) {
      earned.add(set.atLevel(full.times));
      full.times++;
      full.dates.add(today);
    }
    return earned;
  }

  /// How many levels, from the first, of every other achievement have been
  /// earned (one with fewer levels is not asked for the rest), each in the
  /// language that has it furthest.
  int fullSetTiers() {
    int timesOf(Achievement a) {
      if (a.global) return _globalAch[a.id]?.times ?? 0;
      var best = 0;
      for (final l in playedLanguages) {
        final t = _langAch[l]?[a.id]?.times ?? 0;
        if (t > best) best = t;
      }
      return best;
    }

    final others = achievements.where((a) => a.metric != 'fullSet').toList();
    final top = others.fold(0, (m, a) => a.count > m ? a.count : m);
    var tiers = 0;
    while (tiers < top &&
        others.every((a) => a.count <= tiers || timesOf(a) > tiers)) {
      tiers++;
    }
    return tiers;
  }

  /// The languages mastered so far: every length at every difficulty won once.
  List<Language> masteredLanguages() => [
    for (final l in WordBank.loadedLanguages ?? const <Language>[])
      if (masteryWon(l, stats.mastery[l.code]) >= masteryTarget(l)) l,
  ];

  /// How many levels of the achievements have been earned (of [levelCount]).
  int get unlockedCount =>
      achievements.fold(0, (n, a) => n + (ach[a.id]?.times ?? 0));

  /// How many levels of the achievements have been earned, in every language
  /// (the global ones once), as the backup counts them.
  int get unlockedCountAll {
    int count(Map<String, AchState> m) =>
        achievements.fold(0, (n, a) => n + (m[a.id]?.times ?? 0));
    return count(_globalAch) + _langAch.values.fold(0, (n, m) => n + count(m));
  }

  /// Progress on the daily words, keyed `<language>|<date>`. Only the last few
  /// days are kept.
  Map<String, DailyEntry> daily = {};

  /// The progress of [lang]'s daily of [mode] on [date]: `language|date` for a
  /// classic game, with `|mode` added for the others.
  static String _dailyEntryKey(String lang, String date, GameMode mode) =>
      mode == GameMode.classic ? '$lang|$date' : '$lang|$date|${mode.name}';

  DailyEntry? dailyFor(
    String lang,
    String date, [
    GameMode mode = GameMode.classic,
  ]) => daily[_dailyEntryKey(lang, date, mode)];

  /// Saves the progress of the daily [lang] has on [date], and forgets the
  /// unfinished days more than a week older than it.
  void saveDaily(
    String lang,
    String date,
    List<String> guesses, {
    bool? won,
    GameMode mode = GameMode.classic,
    int? hearts,
  }) {
    daily[_dailyEntryKey(lang, date, mode)] = DailyEntry(
      List.of(guesses),
      won,
      hearts,
    );
    // a day left unfinished is forgotten after a week; a finished one is kept,
    // to open again as it ended
    final oldest = dailyShift(date, -7);
    daily.removeWhere(
      (k, e) =>
          !e.over && k.substring(k.indexOf('|') + 1).compareTo(oldest) < 0,
    );
    try {
      _w(
        'daily',
        _prefs?.setString(
          'daily',
          jsonEncode({for (final e in daily.entries) e.key: e.value.toJson()}),
        ),
      );
    } catch (e) {
      appLog.w('store', 'could not save daily entries: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// Games left half played, by [progressKey]: everything needed to put one
  /// back as it was (the answers, the guesses, the hearts, the typed row with
  /// its locks and cursor, a blind game's colours). Gone once the game is over.
  Map<String, Map<String, dynamic>> progress = {};

  /// A daily's key is `d|language|date[|mode]`; a past day's daily played from
  /// a link as an ordinary game `f|language|date|mode`, any other game from a
  /// link `f|` and its identity (see wordsGameKey); any other game's
  /// `p|language|mode|length|tries`.
  Map<String, dynamic>? progressFor(String key) => progress[key];

  /// The time already played of the game kept under [key], in milliseconds
  /// (0 when none was kept, as in a game saved before the time was).
  int savedElapsedMs(String key) {
    final v = progress[key]?['ms'];
    return v is int && v > 0 ? v : 0;
  }

  /// Keeps [state] under [key]; [ms] is the time played so far, kept with it
  /// (read back by [savedElapsedMs]).
  void saveProgress(String key, Map<String, dynamic> state, {int? ms}) {
    progress[key] = ms == null ? state : {...state, 'ms': ms};
    if (key.startsWith('d|')) {
      final oldest = dailyShift(dailyDate(), -7);
      // (a finished blind daily keeps its colours: it has no guesses kept)
      progress.removeWhere(
        (k, v) =>
            k.startsWith('d|') &&
            v.containsKey('g') &&
            k.split('|')[2].compareTo(oldest) < 0,
      );
    }
    _writeProgress();
  }

  void clearProgress(String key) {
    if (progress.remove(key) != null) _writeProgress();
  }

  /// Takes the answers an older version kept in plain (`a`) out of [games]:
  /// a daily needs none (it is drawn from the date), and a game that is not a
  /// daily keeps them hashed (`ah`, see [savedAnswerHash]). Whether any was.
  @visibleForTesting
  static bool hideSavedAnswers(Map<String, Map<String, dynamic>> games) {
    var changed = false;
    for (final e in games.entries) {
      try {
        final v = e.value;
        if (!v.containsKey('a')) continue;
        final a = v.remove('a');
        changed = true;
        if (!e.key.startsWith('p|') || v.containsKey('ah')) continue;
        if (a is String && a.isNotEmpty) {
          v['ah'] = savedAnswerHash(a);
        } else if (a is List && a.every((w) => w is String && w.isNotEmpty)) {
          v['ah'] = [for (final w in a) savedAnswerHash(w as String)];
        }
      } catch (err) {
        appLog.w('store', 'could not hide a saved answer: ${err.runtimeType}');
      }
    }
    return changed;
  }

  void _writeProgress() {
    try {
      _w('progress', _prefs?.setString('progress', jsonEncode(progress)));
    } catch (e) {
      appLog.w('store', 'could not save progress: ${e.runtimeType}');
    }
  }

  /// How each day's daily went in a language (date -> [dailyMissed],
  /// [dailySolved] or [dailyDouble]): each language has its own streak and its
  /// own calendar, and so has each mode (the quartet and the relay race have a
  /// daily of their own). A year is kept; the best is the longest streak ever.
  final Map<String, Map<String, int>> _dailyLogs = {};
  final Map<String, int> _dailyBests = {};

  /// The key of a language's daily log in [mode]: the language itself for a
  /// classic game, `language|mode` for the others.
  static String dailyKey(String l, GameMode mode) =>
      mode == GameMode.classic ? l : '$l|${mode.name}';

  Map<String, int> dailyLogOf(String l, [GameMode mode = GameMode.classic]) =>
      _dailyLogs[dailyKey(l, mode)] ??= {};
  int dailyBestOf(String l, [GameMode mode = GameMode.classic]) =>
      _dailyBests[dailyKey(l, mode)] ?? 0;

  /// The log and the best streak of the language being played (classic).
  Map<String, int> get dailyLog => dailyLogOf(lang);
  set dailyLog(Map<String, int> v) => _dailyLogs[lang] = v;
  int get dailyBest => dailyBestOf(lang);
  set dailyBest(int v) => _dailyBests[lang] = v;

  /// The daily streak in [l] now, in [mode] (see [dailyStreakOf]).
  int dailyStreakFor(String l, [GameMode mode = GameMode.classic]) =>
      dailyStreakOf(dailyLogOf(l, mode), dailyDate());

  /// The daily streak in [l] and [mode] as the daily of [date] left it: 0 when
  /// that daily was lost. A daily with no date is counted as of today.
  int dailyStreakAt(String l, GameMode mode, String date) => date.isEmpty
      ? dailyStreakFor(l, mode)
      : dailyStreakOf(dailyLogOf(l, mode), date);

  /// The classic daily streak of the language being played.
  int get dailyStreak => dailyStreakFor(lang);

  /// Logs how [date]'s daily went in [l] (the language being played when not
  /// given) in [mode], and returns the streak it leaves there.
  int recordDaily(
    String date,
    int tier, {
    String? lang,
    GameMode mode = GameMode.classic,
  }) {
    final l = lang ?? this.lang;
    final key = dailyKey(l, mode);
    final log = dailyLogOf(l, mode);
    final old = log[date];
    if (old == null || tier > old) log[date] = tier;
    final oldest = dailyShift(date, -400);
    log.removeWhere((k, _) => k.compareTo(oldest) < 0);
    final streak = dailyStreakOf(log, date);
    if (streak > (_dailyBests[key] ?? 0)) _dailyBests[key] = streak;
    _saveDailyLog();
    notifyListeners();
    return streak;
  }

  /// The broken streaks the player said no to reigniting: [dailyKey] to the
  /// last day of that streak, so a later one is offered again.
  final Map<String, String> _reigniteDeclined = {};

  /// The offer to reignite the streak of [l]'s daily of [mode] today (see
  /// [reigniteOfferOf]); null when there is none, the lex is short, the offer
  /// was turned down or today's daily is already under way.
  ReigniteOffer? reigniteOffer(String l, GameMode mode) {
    try {
      if (lex.balance < reignitePrice) return null;
      final today = dailyDate();
      final offer = reigniteOfferOf(dailyLogOf(l, mode), today);
      if (offer == null) return null;
      if (_reigniteDeclined[dailyKey(l, mode)] == offer.last) return null;
      if (dailyFor(l, today, mode)?.guesses.isNotEmpty ?? false) return null;
      return offer;
    } catch (e) {
      appLog.w('reignite', 'could not read the offer: ${e.runtimeType}');
      return null;
    }
  }

  /// Takes the lex and marks the missed days skipped, so the streak goes on;
  /// false when there was nothing to reignite.
  bool reignite(String l, GameMode mode) {
    try {
      final offer = reigniteOffer(l, mode);
      if (offer == null) return false;
      if (!lex.spendReignite(reignitePrice, lang: l)) return false;
      final log = dailyLogOf(l, mode);
      for (final d in offer.days) {
        log[d] = dailySkipped;
      }
      _saveLex();
      _saveDailyLog();
      notifyListeners();
      return true;
    } catch (e) {
      appLog.w('reignite', 'could not reignite: ${e.runtimeType}');
      return false;
    }
  }

  /// Turns the offer down until a streak fails again.
  void declineReignite(String l, GameMode mode) {
    try {
      final offer = reigniteOffer(l, mode);
      if (offer == null) return;
      _reigniteDeclined[dailyKey(l, mode)] = offer.last;
      _w(
        'reigniteDeclined',
        _prefs?.setString('reigniteDeclined', jsonEncode(_reigniteDeclined)),
      );
      notifyListeners();
    } catch (e) {
      appLog.w('reignite', 'could not turn the offer down: ${e.runtimeType}');
    }
  }

  /// Every game played, as tables (see history.dart): kept so skill, luck and
  /// daring can be worked out again, games reviewed, and a playstyle read from
  /// the last 100.
  History history = History();

  /// What learn mode has done: the progress it shows and the learn
  /// achievements come from it (see [recordLearn]).
  LearnLog learnLog = LearnLog();

  /// Records a finished word or round of learn mode; returns the achievement
  /// levels it earned.
  List<Achievement> recordLearn(LearnEvent e) {
    learnLog.add(e);
    final earned = advanceLearnAchievements(_globalAch, e);
    _saveLearn();
    _saveAchievements();
    notifyListeners();
    return earned;
  }

  /// Works the learn achievements out again from the log, oldest first.
  void _replayLearn() {
    _globalAch.removeWhere((id, _) => achievementById(id)?.learn ?? false);
    for (final e in learnLog.events) {
      advanceLearnAchievements(_globalAch, e);
    }
  }

  void _saveLearn() {
    onProgress?.call(null);
    try {
      _w(
        'learnLog',
        _prefs?.setString('learnLog', jsonEncode(learnLog.toJson())),
      );
    } catch (e) {
      appLog.w('store', 'could not save learn log: ${e.runtimeType}');
    }
  }

  void _readLearn(SharedPreferences p) {
    final raw = p.getString('learnLog');
    if (raw == null) return;
    try {
      learnLog = LearnLog.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('store', 'the learn log could not be read: ${e.runtimeType}');
    }
  }

  /// The player's personal dictionary: the words saved from the end of a game,
  /// with the entry as it was and a note of their own (see saved_words.dart).
  SavedWords savedWords = SavedWords();

  /// Whether [word] of [lang] is saved.
  bool isWordSaved(String lang, String word) => savedWords.contains(lang, word);

  /// Saves [word] of [lang] with a copy of its [info] (null when it could not
  /// be had); [today] is the day to record, the local date by default. Returns
  /// the achievement levels it earned.
  List<Achievement> saveWord(
    String lang,
    String word,
    WordInfo? info, {
    String? today,
  }) {
    if (savedWords.contains(lang, word)) return const [];
    final d = today ?? DateTime.now().toIso8601String().substring(0, 10);
    savedWords.add(SavedWord(lang: lang, word: word, date: d, info: info));
    _saveWords();
    final earned = refreshCounted(today: d);
    notifyListeners();
    return earned;
  }

  /// Keeps [info] as the entry of a saved word that has none (or replaces it),
  /// leaving its note. True when there was such a word.
  bool setWordInfo(String lang, String word, WordInfo info) {
    final w = savedWords.find(lang, word);
    if (w == null) return false;
    w.info = info;
    _saveWords();
    notifyListeners();
    return true;
  }

  /// Removes a saved word.
  void unsaveWord(String lang, String word) {
    if (!savedWords.remove(lang, word)) return;
    _saveWords();
    refreshCounted();
    notifyListeners();
  }

  /// Sets the note of a saved word. It does not notify: the page that types it
  /// is the one showing it. Returns the achievement levels it earned (the first
  /// note on a word, and so on).
  List<Achievement> setWordNote(String lang, String word, String note) {
    final before = savedWords.notedCount;
    if (!savedWords.setNote(lang, word, note)) return const [];
    _saveWords();
    return savedWords.notedCount == before ? const [] : refreshCounted();
  }

  /// The words won, kept like trophies (see collection.dart): every answer of
  /// a won game, and the places of won geography games.
  Collection collection = Collection();

  /// Collects the answers of a won game of [mode] in [lang]: words, or places
  /// for geography; an equation is not a word. True when one was new.
  bool _collect(String lang, GameMode mode, Iterable<String> answers) {
    if (mode.isEquations) return false;
    var fresh = false;
    for (final a in answers) {
      final isNew = mode == GameMode.themed
          ? collection.addPlace(a)
          : collection.addWord(lang, a);
      fresh = fresh || isNew;
    }
    return fresh;
  }

  void _saveCollection() {
    try {
      _w(
        'collection',
        _prefs?.setString('collection', jsonEncode(collection.toJson())),
      );
    } catch (e) {
      appLog.w('store', 'could not save collection: ${e.runtimeType}');
    }
  }

  void _readCollection(SharedPreferences p) {
    final raw = p.getString('collection');
    if (raw == null) return;
    try {
      collection = Collection.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('store', 'the collection could not be read: ${e.runtimeType}');
    }
  }

  /// How many words [lang] has, in every length: what "every word" asks for. 0
  /// when the languages are not loaded.
  int wordsOf(String lang) {
    for (final l in WordBank.loadedLanguages ?? const <Language>[]) {
      if (l.code == lang) return l.counts.values.fold(0, (n, c) => n + c);
    }
    return 0;
  }

  /// The counts the personal dictionary moves, for [lang].
  Map<String, int> _dictionaryCountsOf(String lang) => {
    'collected': collection.countOf(lang),
    'saved': savedWords.length,
    'noted': savedWords.notedCount,
  };

  /// Moves the achievements that read the personal dictionary's counts (words
  /// collected in each language, saved, noted), after one of them changed, and
  /// the completion that depends on them. Returns the levels it earned.
  List<Achievement> refreshCounted({String? today}) {
    final d = today ?? DateTime.now().toIso8601String().substring(0, 10);
    final earned = <Achievement>[];
    final langs = {...collection.languages, ...playedLanguages, lang};
    for (final l in langs) {
      earned.addAll(
        advanceCounted(
          achOf(l),
          d,
          counts: _dictionaryCountsOf(l),
          words: wordsOf(l),
        ),
      );
    }
    earned.addAll(_grantCompletion(d));
    _saveAchievements();
    return earned;
  }

  void _saveWords() {
    try {
      _w(
        'savedWords',
        _prefs?.setString('savedWords', jsonEncode(savedWords.toJson())),
      );
    } catch (e) {
      appLog.w('store', 'could not save saved words: ${e.runtimeType}');
    }
  }

  void _readWords(SharedPreferences p) {
    final raw = p.getString('savedWords');
    if (raw == null) return;
    try {
      savedWords = SavedWords.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('store', 'the saved words could not be read: ${e.runtimeType}');
    }
  }

  /// The playstyle in each language and mode (a [Playstyle.id]; none until
  /// rated), every one the player has been rated there, and how many times it
  /// has changed. Keyed by [styleKey]. See playstyle.dart.
  final Map<String, String> _styles = {};
  final Map<String, Set<String>> _stylesHeld = {};
  final Map<String, int> _styleChanges = {};

  /// The key of a language's playstyle in [mode]: the language itself for a
  /// classic game, `language|mode` for the others.
  static String styleKey(String l, [GameMode mode = GameMode.classic]) =>
      mode == GameMode.classic ? l : '$l|${mode.name}';

  String? styleIdOf(String l, [GameMode mode = GameMode.classic]) =>
      _styles[styleKey(l, mode)];
  Playstyle? styleOf(String l, [GameMode mode = GameMode.classic]) =>
      playstyleById(styleIdOf(l, mode));
  Set<String> stylesHeldOf(String l, [GameMode mode = GameMode.classic]) =>
      _stylesHeld[styleKey(l, mode)] ??= {};
  int styleChangesOf(String l, [GameMode mode = GameMode.classic]) =>
      _styleChanges[styleKey(l, mode)] ?? 0;

  /// The playstyle, and those held, of the language and mode being played.
  String? get styleId => styleIdOf(lang, mode);
  set styleId(String? v) => v == null
      ? _styles.remove(styleKey(lang, mode))
      : _styles[styleKey(lang, mode)] = v;
  Set<String> get stylesHeld => stylesHeldOf(lang, mode);
  set stylesHeld(Set<String> v) => _stylesHeld[styleKey(lang, mode)] = v;
  int get styleChanges => styleChangesOf(lang, mode);
  set styleChanges(int v) => _styleChanges[styleKey(lang, mode)] = v;
  Playstyle? get style => styleOf(lang, mode);

  /// The lex, the hint currency (see lex.dart).
  Lex lex = Lex();

  /// What the last recorded game paid in lex, for the end screen.
  int lastLex = 0;

  int get lexBalance => lex.balance;
  int get freeHints => lex.freeHints;

  /// Whether the player sees lex: a veteran from the start, a new player once
  /// the first game has taught it. It is earned from the first achievement
  /// either way.
  bool get lexUnlocked => stepOpen('lex and hints');

  /// The teaching level: the games played, or the step of the furthest mode the
  /// player was taught early, whichever is larger. A veteran, or a player who
  /// asked to see everything, has everything.
  int get level {
    if (lex.veteran || showEverything) return 1 << 20;
    return earnedLevel;
  }

  /// The teaching level from play alone, whatever [showEverything] says.
  int get earnedLevel {
    var l = stats.played;
    for (final m in modesTaught) {
      final g = ladder.gamesToOpen(m);
      if (g > l) l = g;
    }
    return l;
  }

  /// Whether the ladder step [name] is open at the teaching [level].
  bool stepOpen(String name) => ladder.stepOpen(name, level);

  /// Whether every mode of the language in play is open.
  bool get allModesOpen {
    final open = ladder.openModes(level);
    return GameMode.loopFor(lang).every(open.contains);
  }

  /// Once, at the first start with lex: the veteran's starting grant from the
  /// achievements already held (see [veteranGrant]; history is never replayed).
  void _activateLex() {
    if (lex.activated) return;
    try {
      lex.activate(
        veteranGrant([_globalAch, ..._langAch.values]),
        veteran: stats.played >= lexUnlockGames,
      );
      _saveLex();
    } catch (e) {
      appLog.w('lex', 'could not give the starting grant: ${e.runtimeType}');
    }
  }

  /// Takes a hint of [kind] into [game] (with a free hint when [free]); null
  /// when the player cannot pay. [guesses] is how many the game has made.
  HintPurchase? buyHint(
    GameHints game,
    HintKind kind, {
    required int guesses,
    bool free = false,
  }) {
    try {
      final p = lex.spend(game, kind, guesses: guesses, free: free);
      if (p != null) {
        _saveLex();
        notifyListeners();
      }
      return p;
    } catch (e) {
      appLog.w('lex', 'could not take a hint: ${e.runtimeType}');
      return null;
    }
  }

  void _saveLex() {
    onProgress?.call(null);
    try {
      _w('lex', _prefs?.setString('lex', jsonEncode(lex.toJson())));
    } catch (e) {
      appLog.w('lex', 'could not save the lex: ${e.runtimeType}');
    }
  }

  void _readLex(SharedPreferences p) {
    final raw = p.getString('lex');
    if (raw == null) return;
    try {
      lex = Lex.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('lex', 'the lex could not be read: ${e.runtimeType}');
    }
  }

  /// The new look: today, words, learn and you as four tabs. Always on in the
  /// app; the tests turn it off to drive the old home.
  bool newUi = newUiDefault;

  /// What a player who never chose gets: the new look. The tests set it to false
  /// (test/flutter_test_config.dart) so that they drive the old home unless one asks.
  static bool newUiDefault = true;

  // ---- the first run ----

  /// How far the player is through the first run: 0 not started, 1 the first
  /// game is over (the gateway, the modes overview and the tour remain), 2 done.
  /// Someone who already plays (history, or a veteran of lex) is done from the
  /// start, and so is anyone who restores a backup.
  int firstRunStage = 0;

  /// The stage that means the first run is over.
  static const firstRunDoneStage = 2;

  bool get firstRunDone => firstRunStage >= firstRunDoneStage;

  void setFirstRunStage(int stage) {
    firstRunStage = stage.clamp(0, firstRunDoneStage);
    try {
      _w('firstRunStage', _prefs?.setInt('firstRunStage', firstRunStage));
    } catch (e) {
      appLog.w('store', 'could not save the first run: ${e.runtimeType}');
    }
    // the first run over, its pick of words may differ from the app's language
    if (firstRunDone) _chooseLangsLink();
    notifyListeners();
  }

  void _readFirstRun(SharedPreferences p) {
    try {
      signInSkipped = p.getBool('signInSkipped') ?? false;
      final s = p.getInt('firstRunStage');
      firstRunStage = s != null && s >= 0 && s <= firstRunDoneStage
          ? s
          : (stats.played > 0 || lex.veteran ? firstRunDoneStage : 0);
    } catch (e) {
      appLog.w('store', 'could not read the first run: ${e.runtimeType}');
      firstRunStage = firstRunDoneStage;
    }
  }

  /// The first run asked to sign in and the player went on without: it does not
  /// ask again.
  bool signInSkipped = false;

  void markSignInSkipped() {
    signInSkipped = true;
    _saveSetting('signInSkipped', () => _prefs?.setBool('signInSkipped', true));
  }

  /// Set when the first run ends by "i know how lexodle works": Today then
  /// shows what opens as the player plays (issue #253).
  bool skippedFirstRun = false;

  /// Set when the player finishes the first-run tour (issue #415): the same
  /// "more opens as you play" card on Today as for a skip.
  bool firstRunToured = false;

  /// The player's "show everything now": every ladder step open at once, as
  /// for a veteran.
  bool showEverything = false;

  void markFirstRunSkipped() {
    if (skippedFirstRun) return;
    skippedFirstRun = true;
    _saveUnlocks();
    notifyListeners();
  }

  void markFirstRunToured() {
    if (firstRunToured) return;
    firstRunToured = true;
    _saveUnlocks();
    notifyListeners();
  }

  void setShowEverything(bool on) {
    if (showEverything == on) return;
    showEverything = on;
    _saveUnlocks();
    notifyListeners();
  }

  void _saveUnlocks() {
    try {
      _w(
        'skippedFirstRun',
        _prefs?.setBool('skippedFirstRun', skippedFirstRun),
      );
      _w('firstRunToured', _prefs?.setBool('firstRunToured', firstRunToured));
      _w('showEverything', _prefs?.setBool('showEverything', showEverything));
    } catch (e) {
      appLog.w('store', 'could not save the unlocks: ${e.runtimeType}');
    }
  }

  void _readUnlocks(SharedPreferences p) {
    try {
      skippedFirstRun = p.getBool('skippedFirstRun') ?? false;
      firstRunToured = p.getBool('firstRunToured') ?? false;
      showEverything = p.getBool('showEverything') ?? false;
    } catch (e) {
      appLog.w('store', 'could not read the unlocks: ${e.runtimeType}');
      skippedFirstRun = false;
      firstRunToured = false;
      showEverything = false;
    }
  }

  // ---- the mode lessons ----

  /// The modes whose lesson the player finished (see
  /// first_run/mode_lesson_page.dart): a taught mode skips its intro card.
  final Set<GameMode> modesTaught = {};

  bool isTaught(GameMode m) => modesTaught.contains(m);

  void markTaught(GameMode m) {
    if (!modesTaught.add(m)) return;
    _saveTaught();
    notifyListeners();
  }

  void _saveTaught() {
    try {
      _w(
        'modesTaught',
        _prefs?.setStringList('modesTaught', [
          for (final m in modesTaught) m.name,
        ]),
      );
    } catch (e) {
      appLog.w('store', 'could not save the lessons: ${e.runtimeType}');
    }
  }

  void _readTaught(SharedPreferences p) {
    try {
      _setTaught(p.getStringList('modesTaught') ?? const []);
    } catch (e) {
      appLog.w('store', 'could not read the lessons: ${e.runtimeType}');
    }
  }

  void _setTaught(Iterable<Object?> names) {
    modesTaught
      ..clear()
      ..addAll([
        for (final m in GameMode.values)
          if (names.contains(m.name)) m,
      ]);
  }

  // ---- the gesture tips ----

  /// When the tips that teach the hidden gestures show (see gesture_tips.dart).
  GestureTips gestureTips = GestureTips();

  /// The tip to show under the tries left, of the gestures [available] in the
  /// game; a new one is counted and kept.
  Gesture? gestureTip(Set<Gesture> available) {
    try {
      final r = gestureTips.pick(available);
      if (r.changed) _saveGestureTips();
      return r.tip;
    } catch (e) {
      appLog.w('tips', 'could not pick a tip: ${e.runtimeType}');
      return null;
    }
  }

  /// [g] was used in the game being played: its tip rests.
  void gestureUsed(Gesture g) {
    try {
      if (gestureTips.counts[g]!.lastUsed == gestureTips.games) return;
      gestureTips.used(g);
      _saveGestureTips();
    } catch (e) {
      appLog.w('tips', 'could not count a gesture: ${e.runtimeType}');
    }
  }

  /// The tip of [g] was dismissed ("got it").
  void gestureTipDismissed(Gesture g) {
    try {
      gestureTips.dismissed(g);
      _saveGestureTips();
    } catch (e) {
      appLog.w('tips', 'could not dismiss a tip: ${e.runtimeType}');
    }
  }

  void _saveGestureTips() {
    try {
      _w(
        'gestureTips',
        _prefs?.setString('gestureTips', jsonEncode(gestureTips.toJson())),
      );
    } catch (e) {
      appLog.w('store', 'could not save the tips: ${e.runtimeType}');
    }
  }

  void _readGestureTips(SharedPreferences p) {
    try {
      final raw = p.getString('gestureTips');
      gestureTips = raw == null
          ? GestureTips()
          : GestureTips.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('store', 'could not read the tips: ${e.runtimeType}');
      gestureTips = GestureTips();
    }
  }

  // ---- the daily introduction ----

  /// Whether the one-time introduction to the daily was seen (or is not needed:
  /// a veteran, or anyone who already finished a daily, never sees it).
  bool dailyIntroSeen = false;

  /// The introduction cards of Today the player handled (by step name): a
  /// handled card never comes back.
  final Set<String> introCardsDone = {};

  void markIntroCardDone(String name) {
    if (!introCardsDone.add(name)) return;
    _saveIntroCards();
    notifyListeners();
  }

  void _saveIntroCards() {
    try {
      _w(
        'introCardsDone',
        _prefs?.setStringList('introCardsDone', introCardsDone.toList()),
      );
    } catch (e) {
      appLog.w('store', 'could not save the cards: ${e.runtimeType}');
    }
  }

  void markDailyIntroSeen() {
    if (dailyIntroSeen) return;
    dailyIntroSeen = true;
    _saveDailyIntro();
  }

  void _saveDailyIntro() {
    try {
      _w('dailyIntroSeen', _prefs?.setBool('dailyIntroSeen', dailyIntroSeen));
    } catch (e) {
      appLog.w('store', 'could not save the intro: ${e.runtimeType}');
    }
  }

  void _readDailyIntro(SharedPreferences p) {
    try {
      introCardsDone
        ..clear()
        ..addAll(p.getStringList('introCardsDone') ?? const []);
    } catch (e) {
      appLog.w('store', 'could not read the cards: ${e.runtimeType}');
    }
    try {
      dailyIntroSeen =
          p.getBool('dailyIntroSeen') ??
          (lex.veteran ||
              history.games.any((g) => g.isDaily) ||
              _dailyLogs.values.any((l) => l.isNotEmpty));
    } catch (e) {
      appLog.w('store', 'could not read the intro: ${e.runtimeType}');
      dailyIntroSeen = true;
    }
  }

  /// Whether spot the lie was ever opened: its row says new until then.
  bool spotSeen = false;

  void markSpotSeen() {
    if (spotSeen) return;
    spotSeen = true;
    try {
      _w('spotSeen', _prefs?.setBool('spotSeen', true));
    } catch (e) {
      appLog.w('store', 'could not save the drill flag: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// Whether the one-time note at the top of the mode settings was shown.
  bool modeSettingsNoteSeen = false;

  void markModeSettingsNoteSeen() {
    if (modeSettingsNoteSeen) return;
    modeSettingsNoteSeen = true;
    try {
      _w('modeSettingsNote', _prefs?.setBool('modeSettingsNote', true));
    } catch (e) {
      appLog.w('store', 'could not save the note: ${e.runtimeType}');
    }
  }

  void _readModeSettingsNote(SharedPreferences p) {
    try {
      modeSettingsNoteSeen = p.getBool('modeSettingsNote') ?? false;
      spotSeen = p.getBool('spotSeen') ?? false;
    } catch (e) {
      appLog.w('store', 'could not read the note: ${e.runtimeType}');
    }
  }

  /// The trophy banners of the words page the player dismissed, as
  /// `list:target` (`saved:5`): a banner hides for that target only.
  final Set<String> dismissedWordBanners = {};

  void dismissWordBanner(String list, int target) {
    dismissedWordBanners.add('$list:$target');
    try {
      _w(
        'wordBanners',
        _prefs?.setStringList('wordBanners', dismissedWordBanners.toList()),
      );
    } catch (e) {
      appLog.w('store', 'could not save the banners: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// The languages the player ticked in the You tab: the stops of every
  /// language slider. The language in use is always one of them.
  final List<String> _playLangs = [];
  List<String> get playLangs => [
    ..._playLangs,
    if (!_playLangs.contains(lang)) lang,
  ];

  /// Ticks or unticks a language. At least one stays ticked (false is returned
  /// when this would leave none).
  bool setPlayLang(String code, bool on) {
    final now = playLangs;
    if (on == now.contains(code)) return true;
    if (!on && now.length <= 1) return false;
    _playLangs
      ..clear()
      ..addAll(now);
    if (on) {
      _playLangs.add(code);
    } else {
      _playLangs.remove(code);
    }
    try {
      _w('playLangs', _prefs?.setStringList('playLangs', _playLangs));
    } catch (e) {
      appLog.w('store', 'could not save the languages: ${e.runtimeType}');
    }
    notifyListeners();
    return true;
  }

  /// The custom modes, as [CustomMode.code]: always [customSlots] of them, each
  /// changed in its place.
  final List<String> _customModes = [];
  CustomMode customMode(int slot) =>
      CustomMode.fromCode(_customModes.elementAtOrNull(slot)) ??
      CustomMode.starters[slot];

  void setCustomMode(int slot, CustomMode mode) {
    final codes = [
      for (var i = 0; i < customSlots; i++)
        i == slot ? mode.code : customMode(i).code,
    ];
    _customModes
      ..clear()
      ..addAll(codes);
    try {
      _w('customModes', _prefs?.setStringList('customModes', codes));
    } catch (e) {
      appLog.w('store', 'could not save a custom mode: ${e.runtimeType}');
    }
    notifyListeners();
  }

  void _readCustomModes(SharedPreferences p) {
    try {
      _customModes
        ..clear()
        ..addAll(p.getStringList('customModes') ?? const []);
    } catch (e) {
      appLog.w('store', 'could not read the custom modes: ${e.runtimeType}');
    }
  }

  void _readPlayLangs(SharedPreferences p) {
    try {
      _playLangs
        ..clear()
        ..addAll(p.getStringList('playLangs') ?? const []);
    } catch (e) {
      appLog.w('store', 'could not read the languages: ${e.runtimeType}');
    }
  }

  void _readWordBanners(SharedPreferences p) {
    try {
      dismissedWordBanners
        ..clear()
        ..addAll(p.getStringList('wordBanners') ?? const []);
    } catch (e) {
      appLog.w('store', 'could not read the banners: ${e.runtimeType}');
    }
  }

  /// The dailies the player chose to play, per language (see my_dailies.dart):
  /// Today shows these, and "done for the day" means all of them.
  MyDailies myDailies = MyDailies();

  List<GameMode> dailiesOf(String l) => myDailies.of(l);

  /// Adds or drops [m] from the dailies of [l]; false when it is the last one
  /// (one always stays).
  bool chooseDaily(String l, GameMode m, {required bool on}) {
    try {
      final changed = on ? myDailies.add(l, m) : myDailies.remove(l, m);
      if (changed) {
        _saveMyDailies();
        notifyListeners();
      }
      return on ? true : changed;
    } catch (e) {
      appLog.w('dailies', 'could not change the dailies: ${e.runtimeType}');
      return false;
    }
  }

  /// A veteran meeting the choice for the first time: each language they played
  /// starts from the dailies that have a streak.
  void _startMyDailies() {
    try {
      if (stats.played == 0) return;
      var changed = false;
      for (final l in playedLanguages) {
        if (myDailies.decided(l)) continue;
        myDailies.startFrom(l, [
          for (final m in GameMode.values)
            if (m.hasDaily && dailyLogOf(l, m).isNotEmpty) m,
        ]);
        changed = true;
      }
      if (changed) _saveMyDailies();
    } catch (e) {
      appLog.w('dailies', 'could not start the dailies: ${e.runtimeType}');
    }
  }

  /// The player's name and avatar (see profile.dart).
  Profile profile = Profile();

  void setProfile(Profile p) {
    profile = p;
    _saveProfile();
    notifyListeners();
  }

  void _saveProfile() {
    try {
      _w('profile', _prefs?.setString('profile', jsonEncode(profile.toJson())));
    } catch (e) {
      appLog.w('profile', 'could not save the profile: ${e.runtimeType}');
    }
  }

  /// The id this install signs the links it shares with (#284): made once,
  /// at the first share, and kept. Not backed up, never logged.
  String get senderId {
    final kept = _senderId;
    if (kept != null) return kept;
    final id = _senderId = newSenderId();
    try {
      _w('senderId', _prefs?.setString('senderId', id));
    } catch (e) {
      appLog.w('share', 'could not save the sender id: ${e.runtimeType}');
    }
    return id;
  }

  String? _senderId;

  /// The senders of the shared links opened on this phone, by game (see
  /// share_link.dart). Not backed up, never logged.
  LinkSenders linkSenders = LinkSenders();

  /// Keeps [sender] as one who sent the game [key] (a link was opened).
  void addLinkSender(String key, LinkSender sender) {
    try {
      linkSenders.add(key, sender, DateTime.now().millisecondsSinceEpoch);
      _w(
        'linkSenders',
        _prefs?.setString('linkSenders', jsonEncode(linkSenders.toJson())),
      );
    } catch (e) {
      appLog.w('share', 'could not keep a sender: ${e.runtimeType}');
    }
  }

  /// The games opened from a link that counted here, each once, and the
  /// puzzles made here (see [LinkGames]). In a backup, never logged.
  LinkGames linkGames = LinkGames();

  /// Notes that the shared game [key] counted; [gameId] is its history row, or
  /// null when it has none.
  void countLinkGame(String key, int? gameId) {
    linkGames.counted[key] = gameId ?? LinkGames.noRow;
    _saveLinkGames();
  }

  /// Notes that the puzzle [key] was made here: it is not scored here.
  void addMadePuzzle(String key) {
    if (linkGames.made.add(key)) _saveLinkGames();
  }

  void _saveLinkGames() {
    try {
      _w(
        'linkGames',
        _prefs?.setString('linkGames', jsonEncode(linkGames.toJson())),
      );
    } catch (e) {
      appLog.w('share', 'could not keep the link games: ${e.runtimeType}');
    }
  }

  void _readLinkGames(SharedPreferences p) {
    linkGames = LinkGames();
    try {
      final raw = p.getString('linkGames');
      if (raw != null) linkGames = LinkGames.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('share', 'the link games could not be read: ${e.runtimeType}');
    }
  }

  void _readLinkSenders(SharedPreferences p) {
    _senderId = null;
    linkSenders = LinkSenders();
    try {
      final id = p.getString('senderId');
      if (id != null && id.length == senderIdLength) _senderId = id;
      final raw = p.getString('linkSenders');
      if (raw == null) return;
      linkSenders = LinkSenders.fromJson(jsonDecode(raw))
        ..prune(DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      appLog.w('share', 'the senders could not be read: ${e.runtimeType}');
      linkSenders = LinkSenders();
    }
  }

  void _readProfile(SharedPreferences p) {
    final raw = p.getString('profile');
    if (raw == null) return;
    try {
      profile = Profile.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('profile', 'the profile could not be read: ${e.runtimeType}');
    }
  }

  void _saveMyDailies() {
    try {
      _w(
        'myDailies',
        _prefs?.setString('myDailies', jsonEncode(myDailies.toJson())),
      );
    } catch (e) {
      appLog.w('dailies', 'could not save the dailies: ${e.runtimeType}');
    }
  }

  /// How Today shows the dailies: as rows or as tiles, in which sort, and the
  /// player's own order (see today_prefs.dart). All three are kept.
  bool todayTiles = false;

  /// Whether the end panel's plain line was left open to the numbers (#470).
  bool endNumbersOpen = false;

  void setEndNumbersOpen(bool open) {
    if (endNumbersOpen == open) return;
    endNumbersOpen = open;
    try {
      _w('endNumbersOpen', _prefs?.setBool('endNumbersOpen', open));
    } catch (e) {
      appLog.w('endpanel', 'could not keep the choice: ${e.runtimeType}');
    }
  }

  /// The range of the history chart, as the index of days (0), weeks (1) or
  /// months (2); kept so that it opens as the player left it.
  int historyRange = 1;

  void setHistoryRange(int range) {
    final r = range.clamp(0, 2);
    if (historyRange == r) return;
    historyRange = r;
    try {
      _w('historyRange', _prefs?.setInt('historyRange', r));
    } catch (e) {
      appLog.w('history', 'could not save the range: ${e.runtimeType}');
    }
  }

  TodaySort todaySort = TodaySort.status;
  List<GameMode> dailyOrder = [];

  void setTodayTiles(bool on) {
    if (todayTiles == on) return;
    todayTiles = on;
    _saveTodayView();
    notifyListeners();
  }

  void setTodaySort(TodaySort s) {
    if (todaySort == s) return;
    todaySort = s;
    _saveTodayView();
    notifyListeners();
  }

  /// Keeps [order] as the player's own order and sorts Today by it.
  void setDailyOrder(List<GameMode> order) {
    dailyOrder = [...order];
    todaySort = TodaySort.mine;
    _saveTodayView();
    notifyListeners();
  }

  void _saveTodayView() {
    try {
      _w('todayTiles', _prefs?.setBool('todayTiles', todayTiles));
      _w('todaySort', _prefs?.setInt('todaySort', todaySort.index));
      _w(
        'dailyOrder',
        _prefs?.setString(
          'dailyOrder',
          jsonEncode([for (final m in dailyOrder) m.index]),
        ),
      );
    } catch (e) {
      appLog.w('dailies', 'could not save the view: ${e.runtimeType}');
    }
  }

  void _readTodayView(SharedPreferences p) {
    try {
      todayTiles = p.getBool('todayTiles') ?? false;
      endNumbersOpen = p.getBool('endNumbersOpen') ?? false;
      historyRange = (p.getInt('historyRange') ?? 1).clamp(0, 2);
      todaySort = TodaySort.fromIndex(p.getInt('todaySort'));
      final raw = p.getString('dailyOrder');
      if (raw != null) dailyOrder = dailyOrderFromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('dailies', 'the view could not be read: ${e.runtimeType}');
    }
  }

  void _readMyDailies(SharedPreferences p) {
    final raw = p.getString('myDailies');
    if (raw == null) return;
    try {
      myDailies = MyDailies.fromJson(jsonDecode(raw));
    } catch (e) {
      appLog.w('dailies', 'the dailies could not be read: ${e.runtimeType}');
    }
  }

  /// Reads the playstyle in [lang] (the language being played when not given)
  /// and [mode] (the mode being played) again from its last 100 games, after a
  /// game was saved to the [history]. A player not yet rated keeps none; one who
  /// has been rated keeps their style while the numbers stay near it (see
  /// [classify]). Returns the style and whether this moved them from one to
  /// another.
  ({Playstyle? style, bool changed}) updateStyle({
    String? lang,
    GameMode? mode,
  }) {
    final l = lang ?? this.lang;
    final m = mode ?? this.mode;
    if (!hasPlaystyle(m)) return (style: null, changed: false);
    final k = styleKey(l, m);
    final current = styleOf(l, m);
    final next = classify(
      habitsOf(history, mode: m, lang: l),
      current: current,
    );
    if (next == null) return (style: current, changed: false);
    final changed = _styles[k] != null && _styles[k] != next.id;
    if (changed) _styleChanges[k] = styleChangesOf(l, m) + 1;
    _styles[k] = next.id;
    stylesHeldOf(l, m).add(next.id);
    _saveStyle();
    notifyListeners();
    return (style: next, changed: changed);
  }

  void _saveStyle() {
    try {
      final p = _prefs;
      if (p == null) return;
      _w('styles', p.setString('styles', jsonEncode(_styles)));
      _w(
        'stylesHeldBy',
        p.setString(
          'stylesHeldBy',
          jsonEncode({
            for (final e in _stylesHeld.entries) e.key: e.value.toList(),
          }),
        ),
      );
      _w(
        'styleChangesBy',
        p.setString('styleChangesBy', jsonEncode(_styleChanges)),
      );
      _w('style', p.remove('style'));
      _w('stylesHeld', p.remove('stylesHeld'));
      _w('styleChanges', p.remove('styleChanges'));
    } catch (e) {
      appLog.w('store', 'could not remove old style keys: ${e.runtimeType}');
    }
  }

  /// Called when playing changed something that is synced (see sync.dart): with
  /// the end time of the game that was saved, or null for anything else.
  void Function(int? at)? onProgress;

  /// Tells the screens to redraw (the clock they show a date from changed).
  void refresh() => notifyListeners();

  /// Saves a finished game and its guesses to the [history]; returns its id. A
  /// game that is [unscored] (a practice game) is only listed: its words are
  /// not collected.
  int recordHistory({
    required String lang,
    required GameMode mode,
    required int length,
    required int tries,
    required int pool,
    required List<String> answers,
    required bool won,
    required List<GuessRow> guesses,
    String daily = '',
    Draw draw = Draw.frequency,
    bool largest = false,
    int? ms,
    bool unscored = false,
    bool hinted = false,
    bool past = false,
    List<String> given = const [],
    DateTime? now,
  }) {
    appLog.i(
      'game',
      'recorded: ${mode.name}, $length letters, $tries tries, '
          '${won ? 'won' : 'lost'}${daily.isEmpty ? '' : (past ? ', past daily' : ', daily')}'
          '${unscored ? ', not scored' : ''}',
    );
    final row = history.add(
      at: (now ?? dailyClock()).toUtc().millisecondsSinceEpoch,
      lang: lang,
      mode: mode,
      length: length,
      tries: tries,
      pool: pool,
      answers: answers,
      won: won,
      guesses: guesses,
      daily: daily,
      draw: draw,
      largest: largest,
      ms: ms,
      unscored: unscored,
      hinted: hinted,
      past: past,
      given: given,
    );
    saveHistory();
    // a won game's words are collected like trophies
    final found = mode == GameMode.blitz
        ? blitzSolvedWords(answers, [for (final g in guesses) g.word], tries)
        : answers;
    if (won && !unscored && _collect(lang, mode, found)) _saveCollection();
    onProgress?.call(row.at);
    notifyListeners();
    return row.id;
  }

  /// Keeps with the game [gameId] the achievement levels it [earned] (they are
  /// known after the game was saved), for the history to show.
  void markEarned(int gameId, List<Achievement> earned) {
    if (earned.isEmpty) return;
    // (with the lex it paid, so the game can say so when it is opened again)
    final ids = [
      for (final a in earned)
        if ((lex.lastPaid[a.id] ?? 0) > 0)
          '${a.id}:${a.level}:${lex.lastPaid[a.id]}'
        else if (lex.lastFull.contains(a.id))
          '${a.id}:${a.level}:0' // nothing paid, the balance was full
        else
          '${a.id}:${a.level}',
    ];
    if (history.setEarned(gameId, ids)) {
      saveHistory();
      onProgress?.call(history.byId(gameId)?.at);
      notifyListeners();
    }
  }

  /// Where the history is kept: a list of the months that have games, and one
  /// string of rows per month (`history:2026-10`). There can be thousands of
  /// games, so finishing one rewrites a month, not the whole record.
  static const historyIndexKey = 'history:months';
  static String historyChunkKey(String month) => 'history:$month';

  /// Writes out the months of the history that have changed (also after the
  /// numbers of games were worked out again). A month that could not be written
  /// stays changed, and is tried again next time.
  void saveHistory() {
    try {
      final p = _prefs;
      if (p == null) return;
      for (final m in history.dirtyMonths.toList()) {
        final chunk = history.chunk(m);
        if ((chunk['games'] as List).isEmpty) {
          _w(historyChunkKey(m), p.remove(historyChunkKey(m)));
        } else {
          _w(
            historyChunkKey(m),
            p.setString(historyChunkKey(m), jsonEncode(chunk)),
          );
        }
      }
      _w(historyIndexKey, p.setStringList(historyIndexKey, history.months()));
      _w('history', p.remove('history')); // the one string of earlier versions
      history.dirtyMonths.clear();
    } catch (e) {
      appLog.w('store', 'could not save history: ${e.runtimeType}');
    }
  }

  /// Reads the history back: month by month, skipping one that is damaged
  /// without losing the rest; or, from an earlier version, the one string.
  History _readHistory(SharedPreferences p) {
    final months = p.getStringList(historyIndexKey);
    if (months != null) {
      final good = <Object?>[];
      // where each chunk of [good] was read from (null for an unread copy
      // that was added back, checked whole already)
      final from = <(String, String)?>[];
      for (final m in months) {
        final key = historyChunkKey(m);
        _recoverUnread(p, key, good);
        while (from.length < good.length) {
          from.add(null);
        }
        final s = p.getString(key);
        if (s == null) continue;
        try {
          good.add(jsonDecode(s));
          from.add((key, s));
        } catch (_) {
          _keepUnread(p, key, s); // not even readable as JSON
        }
      }
      // read once: the months with a bad row are told by the same pass
      final refused = <int>{};
      final (h, dropped) = History.recover(good, refused: refused);
      for (final i in refused.toList()..sort()) {
        // a row is bad: what could be read was, and this is kept
        if (from[i] case (final key, final s)) _keepUnread(p, key, s);
      }
      skippedRows += dropped;
      if (recoveredHistory) {
        recoveredHistory = false;
        h.markAllDirty();
      }
      return h;
    }
    final old = p.getString('history');
    if (old == null) return History();
    Object? whole;
    try {
      whole = jsonDecode(old);
    } catch (_) {
      _keepUnread(p, 'history', old);
      return History();
    }
    final refused = <int>{};
    final (h, dropped) = History.recover([whole], refused: refused);
    if (refused.isNotEmpty) _keepUnread(p, 'history', old);
    skippedRows += dropped;
    h.markAllDirty(); // moved to months on the next save
    return h;
  }

  /// A month kept as `:unread` because its rows were refused (the lex paid by a
  /// game was once not allowed in a row, so such rows were dropped when the app
  /// was opened again): read now, its rows are added back to [good] (a row
  /// already read is not added twice), and the copy is removed once it reads
  /// whole.
  void _recoverUnread(SharedPreferences p, String key, List<Object?> good) {
    try {
      final k = '$key:unread';
      final raw = p.getString(k);
      if (raw == null) return;
      final chunk = jsonDecode(raw);
      History.fromJson(chunk); // whole, or it stays where it is
      good.add(chunk);
      _w(k, p.remove(k));
      recoveredHistory = true;
    } catch (e) {
      appLog.w('store', 'unread history stays unread: ${e.runtimeType}');
    }
  }

  /// Set when [_readHistory] added back rows from an unread copy: they are
  /// saved again.
  bool recoveredHistory = false;

  /// Keeps a copy of stored text that could not be read whole, under the same
  /// key with `:unread` added, so that saving what was read does not overwrite
  /// the only copy. Not done twice for one key.
  void _keepUnread(SharedPreferences p, String key, String raw) {
    try {
      final k = '$key:unread';
      if (p.getString(k) == null) p.setString(k, raw);
    } catch (e) {
      appLog.w('store', 'could not keep the unread copy: ${e.runtimeType}');
    }
  }

  /// Replaces the history (a restored backup), removing the months that are no
  /// longer in it.
  void _replaceHistory(History h) {
    final p = _prefs;
    final before = p?.getStringList(historyIndexKey) ?? const <String>[];
    history = h;
    h.markAllDirty();
    try {
      for (final m in before) {
        if (!h.months().contains(m)) p?.remove(historyChunkKey(m));
      }
    } catch (e) {
      appLog.w(
        'store',
        'could not remove old history chunks: ${e.runtimeType}',
      );
    }
    saveHistory();
  }

  void _saveDailyLog() {
    try {
      _w('dailyLogs', _prefs?.setString('dailyLogs', jsonEncode(_dailyLogs)));
      _w(
        'dailyBests',
        _prefs?.setString('dailyBests', jsonEncode(_dailyBests)),
      );
      _w('dailyLog', _prefs?.remove('dailyLog'));
      _w('dailyBest', _prefs?.remove('dailyBest'));
    } catch (e) {
      appLog.w('store', 'could not save daily bests: ${e.runtimeType}');
    }
  }

  SharedPreferences? _prefs;

  /// How many saves failed since the start (see [_w]).
  int saveFailures = 0;

  /// Logs a save that failed: the store answered no, or threw. Saves are not
  /// waited for, so without this a failure would pass unseen.
  void _w(Object what, Future<bool>? f) {
    if (f == null) {
      // there is no store (it could not be opened), so this was not kept
      saveFailures++;
      // (the first twenty are written: the rest would only fill the log)
      if (saveFailures <= 20) {
        appLog.e('save', '$what was not saved: storage is not available');
      }
      return;
    }
    f.then(
      (ok) {
        if (!ok) {
          saveFailures++;
          appLog.e('save', '$what was not saved (the store answered no)');
        }
      },
      onError: (Object e) {
        saveFailures++;
        appLog.e('save', '$what failed: ${e.runtimeType}');
      },
    );
  }

  /// How many stored history rows could not be read on the last start.
  int skippedRows = 0;

  Future<void> load() async {
    try {
      final p = _prefs = await SharedPreferences.getInstance();
      try {
        lang = p.getString('lang') ?? lang;
        length = p.getInt('length') ?? length;
        tries = p.getInt('tries') ?? tries;
        final d = p.getInt('draw');
        if (d != null && d >= 0 && d < Draw.values.length) {
          _drawDefault = Draw.values[d];
        } else if (p.getBool('useFrequency') case final f?) {
          // the old on / off switch: on was by frequency, off every word
          _drawDefault = f ? Draw.frequency : Draw.equal;
        }
        final ds = p.getString('draws');
        if (ds != null) {
          try {
            _readDraws(jsonDecode(ds));
          } catch (e) {
            appLog.w('store', 'could not read the draws: ${e.runtimeType}');
          }
        }
        final h = p.getInt('helper');
        if (h != null && h >= 0 && h < Helper.values.length) {
          helper = Helper.values[h];
        } else if (p.getBool('showWordsLeft') == false) {
          helper = Helper.off; // the setting this replaced
        }
        final mi = p.getInt('mode');
        if (mi != null && mi >= 0 && mi < GameMode.values.length) {
          mode = GameMode.values[mi];
        }
        share = (p.getInt('share') ?? share).clamp(0, maxShare);
        final ti = p.getInt('theme');
        if (ti != null && ti >= 0 && ti <= maxThemeIndex) {
          _setThemeIndex(ti, p.getBool('black'));
        }
        seenHowTo = p.getBool('seenHowTo') ?? false;
        haptics = p.getBool('haptics') ?? true;
        contrast = p.getBool('contrast') ?? false;
        colourVision =
            ColourVision.named(p.getString('colourVision')) ??
            ((p.getBool('colourBlind') ?? false)
                ? ColourVision.deuteranopia
                : ColourVision.off);
        uiLang = p.getString('uiLang');
        final tsz = p.getInt('textSize');
        if (tsz != null && tsz >= 0 && tsz < textScales.length) textSize = tsz;
        final sq = p.getStringList('squishModes');
        if (sq != null) {
          _setSquishNames(sq);
        } else if (p.getBool('squish') == false) {
          squishModes.clear(); // the switch this replaced
        }
        sound = p.getBool('sound') ?? true;
        _setTileLook(
          p.get('tileStyle'),
          p.get('tileTexture'),
          p.get('tileFont'),
        );
        final seen = p.get('tilesSeen');
        tilesSeen = seen is List ? seen.whereType<String>().toSet() : {};
        supporter = p.getBool('supporter') ?? false;
        final hs = p.getInt('hearts');
        if (hs != null && lockdownHearts.any((h) => h.$2 == hs)) hearts = hs;
        final bt = p.getInt('blindTries');
        if (bt != null && blindTriesLevels.any((b) => b.$2 == bt))
          blindTries = bt;
        final el = p.getInt('eqLength');
        if (el != null && equationLengths.contains(el)) eqLength = el;
        final et = p.getInt('eqTries');
        if (et != null && equationTriesLevels.any((e) => e.$2 == et)) {
          eqTries = et;
        }
        mastermindLargest = p.getBool('mastermindLargest') ?? false;
        blindAssist = p.getBool('blindAssist') ?? true;
        downloadsBackup = p.getBool('downloadsBackup') ?? true;
        lastRunVersion = p.getString('lastRunVersion');
        changelogSeen = p.getString('changelogSeen');
        autoUpdateCheck = p.getBool('autoUpdateCheck') ?? true;
        _readReminders(
          p.getString('remindersByLang'),
          p.getString('reminders'),
          p.getString('lang') ?? 'en',
        );
        final last = p.getInt('lastUpdateCheck');
        if (last != null) {
          lastUpdateCheck = DateTime.fromMillisecondsSinceEpoch(last);
        }
        final found = p.getString('latestRelease');
        latestRelease = found == null || found.isEmpty ? null : found;
      } catch (e) {
        appLog.w('store', 'could not read a setting: ${e.runtimeType}');
        // a setting of an unexpected kind must not stop the progress being read
      }
      final s = p.getString('stats');
      if (s != null) {
        try {
          stats = Stats.fromJson(jsonDecode(s));
        } catch (e) {
          appLog.w('store', 'could not read the statistics: ${e.runtimeType}');
          _keepUnread(p, 'stats', s); // the rest is still read
        }
      }
      progress = {};
      try {
        final pr = p.getString('progress');
        if (pr != null) {
          progress = {
            for (final e in (jsonDecode(pr) as Map).entries)
              e.key as String: (e.value as Map).cast<String, dynamic>(),
          };
        }
      } catch (e) {
        appLog.w(
          'store',
          'could not read the games in progress: ${e.runtimeType}',
        );
        progress = {};
      }
      if (hideSavedAnswers(progress)) _writeProgress();
      try {
        // its own guard: a damaged daily must not stop the rest being read
        final dl = p.getString('daily');
        if (dl != null) {
          daily = {
            for (final e in (jsonDecode(dl) as Map).entries)
              e.key as String: DailyEntry.fromJson(
                (e.value as Map).cast<String, dynamic>(),
              ),
          };
        }
      } catch (e) {
        appLog.w('store', 'could not read the daily entries: ${e.runtimeType}');
        daily = {};
      }
      try {
        history = _readHistory(p);
        if (history.dirtyMonths.isNotEmpty) saveHistory(); // from the old form
      } catch (e) {
        appLog.w('store', 'could not read the history: ${e.runtimeType}');
        history = History(); // damaged: start the record again
      }
      try {
        _readStyles(p);
      } catch (e) {
        appLog.w('store', 'could not read the playstyles: ${e.runtimeType}');
        _styles.clear();
        _stylesHeld.clear();
        _styleChanges.clear();
      }
      try {
        _readDaily(p);
      } catch (e) {
        appLog.w('store', 'could not read the daily log: ${e.runtimeType}');
        _dailyLogs.clear();
        _dailyBests.clear();
      }
      _readAchievements(p);
      _readTilesOwned(p);
      _readLearn(p);
      _readWords(p);
      _readWordBanners(p);
      _readPlayLangs(p);
      _readCustomModes(p);
      _readTaught(p);
      _readGestureTips(p);
      _readUnlocks(p);
      _readModeSettingsNote(p);
      _readCollection(p);
      _readLex(p);
      _readDailyIntro(p);
      _readMyDailies(p);
      _readTodayView(p);
      _readProfile(p);
      _readLinkSenders(p);
      _readLinkGames(p);
      // the achievements were changed to levels: once, work them all out again
      // from the games kept. The flag is kept with the rest; without it (a
      // first start of this version, or it was lost) it is done again.
      final keptVersion = p.getInt('achievementsVersion') ?? 0;
      if (keptVersion < achievementsVersion) {
        try {
          // a player with lex already has what their games earned under the
          // new rules (new achievements, new levels, the modes that pay more)
          // given, once, less what the old rules paid for the levels held
          final paidBefore = lex.activated && keptVersion >= 4
              ? heldMedalValue([_globalAch, ..._langAch.values])
              : null;
          rebuildAchievements();
          if (paidBefore != null) {
            final now = veteranGrant([_globalAch, ..._langAch.values]);
            lex.backfill(now - paidBefore);
            _saveLex();
          }
          _w(
            'achievementsVersion',
            p.setInt('achievementsVersion', achievementsVersion),
          );
        } catch (e) {
          appLog.w(
            'store',
            'could not rebuild the achievements: ${e.runtimeType}',
          );
        }
      }
      _activateLex();
      _keepTiles();
      final told = p.get('tilesAnnounced');
      tilesAnnounced = told is List ? told.whereType<String>().toSet() : {};
      if (told is! List) {
        tilesAnnounced = _earnedTiles();
        _saveSetting(
          'tilesAnnounced',
          () => _prefs?.setStringList('tilesAnnounced', [...tilesAnnounced]),
        );
      }
      _readFirstRun(p);
      _startMyDailies();
      appLog.i(
        'store',
        'load ends: version ${p.getString('lastRunVersion')}, '
            '${p.getKeys().length} keys, ${history.games.length} games, '
            '${stats.played} played, $skippedRows rows skipped',
      );
    } catch (e) {
      appLog.e('store', 'storage could not be read at all: ${e.runtimeType}');
    }
    applyUiLang(uiLang);
    _chooseLangsLink();
    loaded = true;
    notifyListeners();
  }

  /// The link between the two languages as kept, or, where none was chosen:
  /// linked for a new player, and for one whose two languages already match. A
  /// player who is past the first run (or saw how to play) is not new, and the
  /// link is then kept.
  void _chooseLangsLink() {
    try {
      final kept = _prefs?.getBool('langsLinked');
      final known = seenHowTo || firstRunDone;
      langsLinked = kept ?? (!known || uiLocale.value.languageCode == lang);
      if (kept == null && known) {
        _saveSetting(
          'langsLinked',
          () => _prefs?.setBool('langsLinked', langsLinked),
        );
      }
    } catch (e) {
      appLog.w('store', 'could not read the language link: ${e.runtimeType}');
    }
  }

  // What is kept for each language is read as it was saved; the forms from
  // before each language had its own go to the language that was being played.
  void _readStyles(SharedPreferences p) {
    final by = p.getString('styles');
    if (by != null) {
      for (final e in (jsonDecode(by) as Map).entries) {
        final id = playstyleById(e.value as String?)?.id;
        if (id != null) _styles[e.key as String] = id;
      }
      final held = p.getString('stylesHeldBy');
      if (held != null) {
        for (final e in (jsonDecode(held) as Map).entries) {
          _stylesHeld[e.key as String] = {
            for (final id in e.value as List)
              if (playstyleById(id as String) != null) id,
          };
        }
      }
      final changes = p.getString('styleChangesBy');
      if (changes != null) {
        for (final e in (jsonDecode(changes) as Map).entries) {
          _styleChanges[e.key as String] = (e.value as int).clamp(0, 1000000);
        }
      }
      return;
    }
    final id = playstyleById(p.getString('style'))?.id;
    if (id != null) _styles[lang] = id;
    _stylesHeld[lang] = {
      for (final id in p.getStringList('stylesHeld') ?? const <String>[])
        if (playstyleById(id) != null) id,
    };
    _styleChanges[lang] = (p.getInt('styleChanges') ?? 0).clamp(0, 1000000);
  }

  void _readDaily(SharedPreferences p) {
    Map<String, int> day(Object? raw) => {
      for (final e in (raw as Map).entries)
        e.key as String: (e.value as int).clamp(dailySkipped, dailyDouble),
    };
    _reigniteDeclined.clear();
    try {
      final no = p.getString('reigniteDeclined');
      if (no != null) {
        for (final e in (jsonDecode(no) as Map).entries) {
          _reigniteDeclined[e.key as String] = e.value as String;
        }
      }
    } catch (e) {
      appLog.w('reignite', 'could not read the refusals: ${e.runtimeType}');
    }
    final logs = p.getString('dailyLogs');
    if (logs != null) {
      for (final e in (jsonDecode(logs) as Map).entries) {
        _dailyLogs[e.key as String] = day(e.value);
      }
      final bests = p.getString('dailyBests');
      if (bests != null) {
        for (final e in (jsonDecode(bests) as Map).entries) {
          _dailyBests[e.key as String] = e.value as int;
        }
      }
      return;
    }
    final log = p.getString('dailyLog');
    if (log != null) _dailyLogs[lang] = day(jsonDecode(log));
    final best = p.getInt('dailyBest');
    if (best != null) _dailyBests[lang] = best;
  }

  void _readAchievements(SharedPreferences p) {
    try {
      // a retired achievement's state is left out (see retiredAchievements)
      Map<String, AchState> states(Object? raw) => {
        for (final e in (raw as Map).entries)
          if (!retiredAchievements.contains(e.key))
            e.key as String: AchState.fromJson(
              (e.value as Map).cast<String, dynamic>(),
            ),
      };
      final ids = {
        for (final a in allAchievements.where((a) => a.global)) a.id,
      };
      final a = p.getString('ach');
      if (a != null) {
        final all = states(jsonDecode(a));
        for (final e in all.entries) {
          if (ids.contains(e.key)) {
            _globalAch[e.key] = e.value;
          } else {
            // from before each language had its own
            (_langAch[lang] ??= {})[e.key] = e.value;
          }
        }
        final by = p.getString('achLang');
        if (by != null) {
          for (final e in (jsonDecode(by) as Map).entries) {
            _langAch[e.key as String] = states(e.value);
          }
        }
      } else {
        // the earliest format: achievement id -> the day it was earned, once
        final u = p.getString('unlocked');
        if (u != null) {
          for (final e in (jsonDecode(u) as Map).entries) {
            if (retiredAchievements.contains(e.key)) continue;
            final st = AchState(times: 1, dates: [e.value as String]);
            if (ids.contains(e.key)) {
              _globalAch[e.key as String] = st;
            } else {
              (_langAch[lang] ??= {})[e.key as String] = st;
            }
          }
        }
      }
    } catch (e) {
      appLog.w('store', 'a migration step failed: ${e.runtimeType}');
    }
  }

  /// The version of the achievements kept: when it is older than this, they are
  /// worked out again from the games kept (see [rebuildAchievements]).
  static const achievementsVersion = 5;

  /// Works every achievement out again from the games kept, oldest first, as
  /// if each had just been played: what was earned, on which day, and how far
  /// each number has got. What cannot be known from a game (a relay's free
  /// rides, the style it was played in) is taken from what is kept now.
  void rebuildAchievements() {
    _globalAch.clear();
    _langAch.clear();
    final games = [...history.scoredGames]
      ..sort((a, b) => a.at.compareTo(b.at));
    final temp = Stats();
    final logs = <String, Map<String, int>>{};
    final langs = WordBank.loadedLanguages ?? const <Language>[];
    final lastOf = {for (final g in games) g.lang: g.id};
    // the words won are collected again from the games kept, as they go
    final held = collection;
    collection = Collection();
    for (final g in games) {
      if (g.won) _collect(g.lang, g.mode, history.foundAnswers(g));
      final rows = history.guessesOf(g.id);
      var luck = 0.0, risk = 0.0, n = 0, rn = 0, bits = 0.0;
      for (final r in rows) {
        if (r.gain > bits) bits = r.gain;
        // luck is the mean of every guess (as the end screen shows it); a guess
        // with one word left has no risk, and a quartet or relay race keeps no
        // word counts, so every step counts
        luck += r.luck;
        n++;
        if (r.before <= 1 && !g.mode.multi) continue;
        final k = r.risk;
        if (k != null) {
          risk += k;
          rn++;
        }
      }
      final last = lastOf[g.lang] == g.id;
      GameResult result({int streak = 0}) => GameResult(
        lang: g.lang,
        length: g.length,
        tries: g.tries,
        used: rows.length,
        won: g.won,
        pool: g.pool,
        mode: g.mode,
        skills: [for (final r in rows) r.skill],
        luck: n == 0 ? null : luck / n,
        risk: rn == 0 ? null : risk / rn,
        maxBits: bits,
        // (a past day's puzzle from a link counts as any other game)
        daily: g.countsAsDaily,
        date: g.countsAsDaily ? g.daily : '',
        dailyStreak: streak,
        style: last ? styleIdOf(g.lang, g.mode) : null,
        stylesHeld: last ? stylesHeldOf(g.lang, g.mode).length : 0,
        ms: g.ms,
        hints: g.hinted ? const [HintKind.grey] : const [],
        // (a row of liar says whether its lie was caught)
        liesCaught:
            g.mode == GameMode.liar &&
            rows.length > 1 &&
            rows.take(rows.length - 1).every((r) => r.fits),
        run: history.blitzRunOf(g),
      );
      var played = result();
      if (g.countsAsDaily) {
        // (the skipped days are in no game: they come from the log kept)
        final log = logs.putIfAbsent(
          dailyKey(g.lang, g.mode),
          () => {
            for (final e in dailyLogOf(g.lang, g.mode).entries)
              if (e.value == dailySkipped) e.key: e.value,
          },
        );
        final old = log[g.daily];
        if (old == null || played.dailyTier > old) {
          log[g.daily] = played.dailyTier;
        }
        played = result(streak: dailyStreakOf(log, g.daily));
      }
      temp.record(played);
      final mastered = {
        for (final l in langs)
          if (masteryWon(l, temp.mastery[l.code]) >= masteryTarget(l)) l.code,
      };
      final day = DateTime.fromMillisecondsSinceEpoch(
        g.at,
        isUtc: true,
      ).toLocal().toIso8601String().substring(0, 10);
      advanceAchievements(
        achOf(g.lang),
        played,
        day,
        mastered: mastered,
        counts: {
          'langs': temp.langsWon.length,
          'mastered': mastered.length,
          'completed': 0,
          ..._dictionaryCountsOf(g.lang),
        },
        languages: langs.length,
        words: wordsOf(g.lang),
      );
    }
    // a collection with more than the games kept (a backup, a history that was
    // trimmed) keeps what it has
    for (final l in held.languages) {
      for (final w in held.wordsOf(l).reversed) {
        collection.addWord(l, w);
      }
    }
    for (final p in held.places.reversed) {
      collection.addPlace(p);
    }
    _saveCollection();
    _replayLearn();
    refreshCounted();
  }

  /// The achievements kept: the global ones, and those of each language.
  (Map<String, AchState>, Map<String, Map<String, AchState>>)
  get achievementsKept => (
    Map.of(_globalAch),
    {for (final e in _langAch.entries) e.key: Map.of(e.value)},
  );

  /// Puts the achievements [global] and [byLang] in the place of those kept.
  void setAchievements(
    Map<String, AchState> global,
    Map<String, Map<String, AchState>> byLang,
  ) {
    _globalAch
      ..clear()
      ..addAll(global);
    _langAch
      ..clear()
      ..addAll(byLang);
    _saveAchievements();
    notifyListeners();
  }

  /// Empties everything that is synced, as on a device nobody has played on (a
  /// player signed out and took the games along). The settings, the saved words
  /// and the profile stay.
  void forgetProgress() {
    appLog.i('store', 'games and progress are cleared');
    stats = Stats();
    _globalAch.clear();
    _langAch.clear();
    tilesOwned = {};
    _saveTilesOwned();
    _styles.clear();
    _stylesHeld.clear();
    _styleChanges.clear();
    _dailyLogs.clear();
    _dailyBests.clear();
    _reigniteDeclined.clear();
    daily = {};
    progress = {};
    collection = Collection();
    learnLog = LearnLog();
    linkGames = LinkGames();
    lex = Lex();
    _replaceHistory(History());
    _saveStyle();
    _saveDailyLog();
    _saveCollection();
    _saveLearn();
    _saveLinkGames();
    _saveAchievements();
    _writeProgress();
    try {
      _w('stats', _prefs?.setString('stats', jsonEncode(stats.toJson())));
      _w('daily', _prefs?.setString('daily', jsonEncode(daily)));
      _w('reigniteDeclined', _prefs?.remove('reigniteDeclined'));
    } catch (e) {
      appLog.w('store', 'could not clear the totals: ${e.runtimeType}');
    }
    // (saved with it: a player with no games is no veteran)
    _activateLex();
    notifyListeners();
  }

  /// The achievements as they are saved: the global ones, then each language's.
  void _saveAchievements() {
    _keepTiles();
    try {
      _w(
        'ach',
        _prefs?.setString(
          'ach',
          jsonEncode({
            for (final e in _globalAch.entries) e.key: e.value.toJson(),
          }),
        ),
      );
      _w(
        'achLang',
        _prefs?.setString(
          'achLang',
          jsonEncode({
            for (final l in _langAch.entries)
              l.key: {for (final e in l.value.entries) e.key: e.value.toJson()},
          }),
        ),
      );
    } catch (e) {
      appLog.w('store', 'could not save the daily log: ${e.runtimeType}');
    }
  }

  /// The settings as they are saved (and as a backup keeps them).
  Map<String, Object> settingsJson() => {
    'lang': lang,
    'length': length,
    'tries': tries,
    'draw': _drawDefault.index,
    'draws': _drawsJson,
    'hearts': hearts,
    'blindTries': blindTries,
    'eqTries': eqTries,
    'blindAssist': blindAssist,
    'helper': helper.index,
    'mode': mode.index,
    'share': share,
    'theme': themeIndex,
    'black': blackTheme,
    'colourBlind': colourBlind,
    'colourVision': colourVision.name,
    'tileStyle': tileStyle,
    'tileTexture': tileTexture,
    'tileFont': tileFont,
    'tilesSeen': tilesSeen.toList()..sort(),
    'tilesAnnounced': tilesAnnounced.toList()..sort(),
    'squishModes': [for (final m in squishModes) m.name],
    'langsLinked': langsLinked,
    'uiLang': uiLang ?? followPhone,
    'seenHowTo': seenHowTo,
    'remindersByLang': _remindersJson(),
    'modesTaught': [for (final m in modesTaught) m.name],
    'dailyIntroSeen': dailyIntroSeen,
    'introCardsDone': introCardsDone.toList(),
    'skippedFirstRun': skippedFirstRun,
    'firstRunToured': firstRunToured,
    'showEverything': showEverything,
    // (only when a slot was changed: the others are as they ship)
    if (_customModes.isNotEmpty) 'customModes': [..._customModes],
  };

  /// Replaces what is kept with a checked backup (see backup.dart): the
  /// settings it has (the others stay as they are), and all of the statistics
  /// and achievements. Saved at once, like everything else.
  void restore({
    required Map<String, Object> settings,
    required Stats stats,
    required Map<String, AchState> ach,
    Map<String, LanguageKept>? languages,
    History? history,
    LearnLog? learn,
    SavedWords? words,
    Collection? collected,
    Lex? lex,
    LinkGames? linkGames,
    Set<String> tiles = const {},
  }) {
    // what is owned is never taken away by a backup
    tilesOwned.addAll(tiles.where(isTileKey));
    _tilesOwnedReady = true;
    _saveTilesOwned();
    appLog.i(
      'restore',
      'a backup is restored: ${stats.played} played'
          '${history == null ? '' : ', ${history.games.length} games'}',
    );
    // the global achievements, then what each language has: its playstyle, its
    // daily calendar and streak, and its achievements. A backup from before the
    // daily or the playstyles has none of them, and what is here stays.
    _globalAch.clear();
    final code = settings['lang'] as String? ?? lang;
    for (final e in ach.entries) {
      if (achievementById(e.key)?.global ?? false) {
        _globalAch[e.key] = e.value;
      } else if (languages == null) {
        // one that is not global, without languages to put it in: the one in use
        (_langAch[code] ??= {})[e.key] = e.value;
      }
    }
    if (languages != null) {
      _langAch.clear();
      for (final e in languages.entries) {
        final k = e.value;
        if (k.style != null) _styles[e.key] = k.style!;
        if (k.held != null) _stylesHeld[e.key] = Set.of(k.held!);
        if (k.changes != null) _styleChanges[e.key] = k.changes!;
        for (final m in k.styleModes.entries) {
          final key = '${e.key}|${m.key}';
          if (m.value.style != null) _styles[key] = m.value.style!;
          _stylesHeld[key] = Set.of(m.value.held);
          _styleChanges[key] = m.value.changes;
        }
        if (k.dailyLog != null) _dailyLogs[e.key] = Map.of(k.dailyLog!);
        if (k.dailyBest != null) _dailyBests[e.key] = k.dailyBest!;
        for (final m in k.dailyModes.entries) {
          _dailyLogs['${e.key}|${m.key}'] = Map.of(m.value.$1);
          _dailyBests['${e.key}|${m.key}'] = m.value.$2;
        }
        _langAch[e.key] = Map.of(k.achievements);
      }
    }
    _saveStyle();
    _saveDailyLog();
    // likewise a backup from before the history
    if (history != null) {
      _replaceHistory(history);
      this.linkGames = this.linkGames.restoredWith(linkGames);
      _saveLinkGames();
    }
    // a backup from before the saved words leaves what is saved alone
    if (words != null) {
      savedWords = words;
      _saveWords();
    }
    // the words won come with the backup; from before they did, they are
    // collected again from the games it kept
    if (collected != null) {
      collection = collected;
    } else {
      collection = Collection();
      for (final g in this.history.scoredGames) {
        if (g.won) _collect(g.lang, g.mode, this.history.foundAnswers(g));
      }
    }
    _saveCollection();
    // a backup from before lex gets the veterans' starting grant, once, from
    // the achievements it holds (and the others in it keep their own)
    this.lex = lex ?? Lex();
    _saveLex();
    if (learn != null) {
      // its achievements came with the backup's own
      learnLog = learn;
      _saveLearn();
    } else {
      // from before learn mode: what is kept stays, and so do its achievements
      _replayLearn();
    }
    lang = settings['lang'] as String? ?? lang;
    length = settings['length'] as int? ?? length;
    tries = settings['tries'] as int? ?? tries;
    final hs = settings['hearts'] as int?;
    if (hs != null && lockdownHearts.any((h) => h.$2 == hs)) hearts = hs;
    final bt = settings['blindTries'] as int?;
    if (bt != null && blindTriesLevels.any((b) => b.$2 == bt)) blindTries = bt;
    final et = settings['eqTries'] as int?;
    if (et != null && equationTriesLevels.any((e) => e.$2 == et)) eqTries = et;
    blindAssist = settings['blindAssist'] as bool? ?? blindAssist;
    final d = settings['draw'] as int?;
    if (d != null && d >= 0 && d < Draw.values.length) {
      _drawDefault = Draw.values[d];
    } else if (settings['useFrequency'] case final bool f) {
      _drawDefault = f ? Draw.frequency : Draw.equal;
    }
    _draws.clear();
    _readDraws(settings['draws']);
    final h = settings['helper'] as int?;
    if (h != null) helper = Helper.values[h];
    final m = settings['mode'] as int?;
    if (m != null) mode = GameMode.values[m];
    share = settings['share'] as int? ?? share;
    final t = settings['theme'] as int?;
    if (t != null && t >= 0 && t <= maxThemeIndex) {
      _setThemeIndex(t, settings['black'] as bool?);
    }
    final vision = ColourVision.named(settings['colourVision'] as String?);
    if (vision != null) {
      colourVision = vision;
    } else if (settings['colourBlind'] case final bool b) {
      colourVision = b ? ColourVision.deuteranopia : ColourVision.off;
    }
    _setTileLook(
      settings['tileStyle'],
      settings['tileTexture'],
      settings['tileFont'],
    );
    _saveSetting('tileStyle', () => _prefs?.setInt('tileStyle', tileStyle));
    _saveSetting(
      'tileTexture',
      () => _prefs?.setString('tileTexture', tileTexture),
    );
    _saveSetting('tileFont', () => _prefs?.setString('tileFont', tileFont));
    if (settings['squishModes'] case final List l) {
      _setSquishNames(l);
      _saveSquish();
    }
    if (settings['langsLinked'] case final bool b) {
      langsLinked = b;
      _saveSetting('langsLinked', () => _prefs?.setBool('langsLinked', b));
    }
    if (settings['uiLang'] case final String code) {
      uiLang = code == followPhone ? null : code;
      _saveUiLang();
      applyUiLang(uiLang);
    }
    seenHowTo = settings['seenHowTo'] as bool? ?? seenHowTo;
    if (settings['customModes'] case final List l) {
      final codes = [...l.whereType<String>().take(customSlots)];
      _customModes
        ..clear()
        ..addAll(codes);
      _saveSetting(
        'customModes',
        () => _prefs?.setStringList('customModes', codes),
      );
    }
    if (settings['modesTaught'] case final List l) {
      _setTaught(l);
      _saveTaught();
    }
    if (settings['dailyIntroSeen'] case final bool b) {
      dailyIntroSeen = b;
      _saveDailyIntro();
    }
    if (settings['introCardsDone'] case final List l) {
      introCardsDone
        ..clear()
        ..addAll(l.whereType<String>());
      _saveIntroCards();
    }
    if (settings['skippedFirstRun'] case final bool b) skippedFirstRun = b;
    if (settings['firstRunToured'] case final bool b) firstRunToured = b;
    if (settings['showEverything'] case final bool b) showEverything = b;
    _saveUnlocks();
    if (settings['remindersByLang'] != null || settings['reminders'] != null) {
      _readReminders(settings['remindersByLang'], settings['reminders'], lang);
      _saveReminders();
    }
    this.stats = stats;
    try {
      final p = _prefs;
      if (p != null) {
        _w('lang', p.setString('lang', lang));
        _w('length', p.setInt('length', length));
        _w('tries', p.setInt('tries', tries));
        _w('draw', p.setInt('draw', _drawDefault.index));
        _w('draws', p.setString('draws', jsonEncode(_drawsJson)));
        _w('hearts', p.setInt('hearts', hearts));
        _w('blindTries', p.setInt('blindTries', blindTries));
        _w('eqLength', p.setInt('eqLength', eqLength));
        _w('eqTries', p.setInt('eqTries', eqTries));
        _w(
          'mastermindLargest',
          p.setBool('mastermindLargest', mastermindLargest),
        );
        _w('blindAssist', p.setBool('blindAssist', blindAssist));
        _w('helper', p.setInt('helper', helper.index));
        _w('mode', p.setInt('mode', mode.index));
        _w('share', p.setInt('share', share));
        _w('theme', p.setInt('theme', themeIndex));
        _w('black', p.setBool('black', blackTheme));
        _w('colourBlind', p.setBool('colourBlind', colourBlind));
        _w('colourVision', p.setString('colourVision', colourVision.name));
        _w('seenHowTo', p.setBool('seenHowTo', seenHowTo));
        _w('stats', p.setString('stats', jsonEncode(stats.toJson())));
        _w(
          'unlocked',
          p.remove('unlocked'),
        ); // the earlier format, now replaced
      }
    } catch (e) {
      appLog.w(
        'store',
        'could not remove the old achievements format: ${e.runtimeType}',
      );
    }
    _activateLex(); // (a no-op when the backup brought its own lex)
    _saveAchievements();
    if (settings['tilesSeen'] case final List l) {
      markTilesSeen(l.whereType<String>());
    }
    // a backup from before the cards: what it has earned is not announced
    markTilesAnnounced(switch (settings['tilesAnnounced']) {
      final List l => l.whereType<String>(),
      _ => _earnedTiles(),
    });
    try {
      // the restored history may hold dailies: start the choice as load does
      if (!dailyIntroSeen &&
          (this.history.games.any((g) => g.isDaily) ||
              _dailyLogs.values.any((l) => l.isNotEmpty))) {
        dailyIntroSeen = true;
        _saveDailyIntro();
      }
      _startMyDailies();
    } catch (e) {
      appLog.w('store', 'could not start the dailies: ${e.runtimeType}');
    }
    // someone who restores a backup knows the game: no first run
    firstRunStage = firstRunDoneStage;
    try {
      _w('firstRunStage', _prefs?.setInt('firstRunStage', firstRunStage));
    } catch (e) {
      appLog.w('store', 'could not save the first run: ${e.runtimeType}');
    }
    notifyListeners();
  }

  void markHowToSeen() {
    seenHowTo = true;
    try {
      _w('seenHowTo', _prefs?.setBool('seenHowTo', true));
    } catch (e) {
      appLog.w('store', 'could not save the how-to flag: ${e.runtimeType}');
    }
  }

  void setup({
    String? lang,
    int? length,
    int? tries,
    Draw? draw,
    int? hearts,
    int? blindTries,
    int? eqLength,
    int? eqTries,
    bool? mastermindLargest,
    bool? blindAssist,
    Helper? helper,
    GameMode? mode,
    int? share,
    ThemeMode? themeMode,
    bool? black,
  }) {
    this.lang = lang ?? this.lang;
    this.length = length ?? this.length;
    this.tries = tries ?? this.tries;
    if (hearts != null && lockdownHearts.any((h) => h.$2 == hearts)) {
      this.hearts = hearts;
    }
    if (blindTries != null && blindTriesLevels.any((b) => b.$2 == blindTries)) {
      this.blindTries = blindTries;
    }
    if (eqLength != null && equationLengths.contains(eqLength)) {
      this.eqLength = eqLength;
    }
    if (eqTries != null && equationTriesLevels.any((e) => e.$2 == eqTries)) {
      this.eqTries = eqTries;
    }
    this.mastermindLargest = mastermindLargest ?? this.mastermindLargest;
    this.blindAssist = blindAssist ?? this.blindAssist;
    this.helper = helper ?? this.helper;
    this.mode = mode ?? this.mode;
    // choosing the free play mode brings learn back to it
    if (mode != null) _learnMode = _learnBar = null;
    // themed wordles are English only
    if (this.lang != 'en' && this.mode == GameMode.themed) {
      this.mode = GameMode.classic;
    }
    // (the draw is the mode's own, so it is set once the mode is)
    if (draw != null) _draws[this.mode] = draw;
    this.themeMode = themeMode ?? this.themeMode;
    blackTheme = black ?? blackTheme;
    this.share = (share ?? this.share).clamp(0, maxShare);
    try {
      _w('lang', _prefs?.setString('lang', this.lang));
      _w('length', _prefs?.setInt('length', this.length));
      _w('tries', _prefs?.setInt('tries', this.tries));
      _w('draw', _prefs?.setInt('draw', _drawDefault.index));
      _w('draws', _prefs?.setString('draws', jsonEncode(_drawsJson)));
      _w('hearts', _prefs?.setInt('hearts', this.hearts));
      _w('blindTries', _prefs?.setInt('blindTries', this.blindTries));
      _w('eqLength', _prefs?.setInt('eqLength', this.eqLength));
      _w('eqTries', _prefs?.setInt('eqTries', this.eqTries));
      _w(
        'mastermindLargest',
        _prefs?.setBool('mastermindLargest', this.mastermindLargest),
      );
      _w('blindAssist', _prefs?.setBool('blindAssist', this.blindAssist));
      _w('helper', _prefs?.setInt('helper', this.helper.index));
      _w('mode', _prefs?.setInt('mode', this.mode.index));
      _w('share', _prefs?.setInt('share', this.share));
      _w('theme', _prefs?.setInt('theme', themeIndex));
      _w('black', _prefs?.setBool('black', blackTheme));
    } catch (e) {
      appLog.w('store', 'could not save settings: ${e.runtimeType}');
    }
    notifyListeners();
  }

  /// Records a finished game; returns the achievements it earned.
  List<Achievement> recordGame(GameResult r) {
    stats.record(r);
    // the next game is another one for the gesture tips
    try {
      gestureTips.endGame();
      _saveGestureTips();
    } catch (e) {
      appLog.w('tips', 'could not count the game: ${e.runtimeType}');
    }
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final had = Set.of(_globalAch['mastery_badges']?.seen ?? const <String>{});
    // the achievements of this game's language, with the global ones: the
    // states are shared, so what the game changes lands in both maps
    final view = achOf(r.lang);
    final earned = advanceAchievements(
      view,
      r,
      today,
      mastered: masteredLanguages().map((l) => l.code).toSet(),
      counts: {
        'langs': stats.langsWon.length,
        'mastered': masteredLanguages().length,
        'completed': completedLanguages().length,
        ..._dictionaryCountsOf(r.lang),
      },
      languages: (WordBank.loadedLanguages ?? const <Language>[]).length,
      words: wordsOf(r.lang),
    );
    final ids = {for (final a in allAchievements.where((a) => a.global)) a.id};
    for (final e in view.entries) {
      if (ids.contains(e.key)) {
        _globalAch[e.key] = e.value;
      } else {
        (_langAch[r.lang] ??= {})[e.key] = e.value;
      }
    }
    earned.addAll(_grantCompletion(today));
    try {
      lastLex = lex.earn(
        earned,
        lang: r.lang,
        today: today,
        hinted: r.hinted,
        moved: (a, mark) => streakMove(a, r, mark),
        mark: r.dailyStreak,
      );
      // (what is owed changes even when nothing is paid)
      _saveLex();
    } catch (e) {
      lastLex = 0;
      appLog.w('lex', 'could not pay the lex: ${e.runtimeType}');
    }
    final fresh = (_globalAch['mastery_badges']?.seen ?? const <String>{})
        .difference(had);
    lastMastered = [
      for (final l in WordBank.loadedLanguages ?? const <Language>[])
        if (fresh.contains(l.code)) l,
    ];
    try {
      _w('stats', _prefs?.setString('stats', jsonEncode(stats.toJson())));
    } catch (e) {
      appLog.w('store', 'could not save statistics: ${e.runtimeType}');
    }
    _saveAchievements();
    notifyListeners();
    return earned;
  }
}

/// The achievements of one language with the global ones, as one map that
/// writes through to where each belongs.
class _AchView extends MapBase<String, AchState> {
  _AchView(this._s, this._lang);
  final AppState _s;
  final String _lang;

  bool _global(String id) => achievementById(id)?.global ?? false;

  @override
  AchState? operator [](Object? key) {
    if (key is! String) return null;
    return _global(key) ? _s._globalAch[key] : _s._langAch[_lang]?[key];
  }

  @override
  void operator []=(String key, AchState value) {
    if (_global(key)) {
      _s._globalAch[key] = value;
    } else {
      (_s._langAch[_lang] ??= {})[key] = value;
    }
  }

  @override
  void clear() {
    _s._globalAch.clear();
    _s._langAch[_lang]?.clear();
  }

  @override
  Iterable<String> get keys => [
    ..._s._globalAch.keys,
    ...?_s._langAch[_lang]?.keys,
  ];

  @override
  AchState? remove(Object? key) {
    if (key is! String) return null;
    return _global(key)
        ? _s._globalAch.remove(key)
        : _s._langAch[_lang]?.remove(key);
  }
}

/// What is kept for one language besides its games: the playstyle, the daily
/// calendar and streak, and the achievements that are its own. A field the
/// backup did not have is null and leaves what is held alone.
class LanguageKept {
  const LanguageKept({
    this.style,
    this.held,
    this.changes,
    this.styleModes = const {},
    this.dailyLog,
    this.dailyBest,
    this.dailyModes = const {},
    this.achievements = const {},
  });
  final String? style;
  final Set<String>? held;
  final int? changes;

  /// The same for the modes beside classic, by mode name.
  final Map<String, ({String? style, Set<String> held, int changes})>
  styleModes;
  final Map<String, int>? dailyLog;
  final int? dailyBest;

  /// The log and best streak of the daily quartet and relay race, by mode name.
  final Map<String, (Map<String, int>, int)> dailyModes;
  final Map<String, AchState> achievements;
}

/// The themes offered in settings.
enum ThemeChoice { light, dark, black, system }
