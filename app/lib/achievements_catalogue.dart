part of 'store.dart';

// The achievements: the tracks and the levels, the list of them all, what a
// player has of each, and the metrics that move them on as games end. A part
// of store.dart, so that what is private to the two stays so and whoever
// imports store.dart still has it all.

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
