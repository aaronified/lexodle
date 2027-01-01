import 'blitz.dart';
import 'logic.dart';
import 'modes.dart';

/// The version of the numbers cached on a guess row (skill, luck, risk, the
/// bits and what the playstyle reads). Bump it whenever the maths in logic.dart changes: every
/// game saved under an older one is then stale and is worked out again from its
/// guesses, which are the facts (see [History.stale]).
const metricsVersion = 6;

/// The most games kept. A player can have thousands; the oldest go beyond this,
/// which keeps what is saved (a browser allows about 5 MB) and what a backup
/// holds within bounds. A playstyle looks at the last 100.
const historyCap = 10000;

/// One finished game: a row of the games table. Everything but [version] is a
/// fact of the game; the numbers that are worked out from it live on its
/// [GuessRow]s.
class GameRow {
  const GameRow({
    required this.id,
    required this.at,
    required this.lang,
    required this.mode,
    required this.length,
    required this.tries,
    required this.pool,
    required this.answers,
    required this.won,
    this.daily = '',
    this.version = metricsVersion,
    this.draw = Draw.frequency,
    this.largest = false,
    this.earned = const [],
    this.ms,
    this.unscored = false,
    this.hinted = false,
    this.past = false,
    this.given = const [],
  });

  /// The words a rescue opened with. They are no guesses of the player's, so
  /// they are not among the game's [GuessRow]s.
  final List<String> given;

  /// The puzzle of a past day's daily ([daily] is that day), opened from a
  /// shared link and played as an ordinary game: it is scored like any free
  /// game, and is not that day's daily (no streak, no daily record).
  final bool past;

  /// Whether a hint was used in the game (it pays no lex; the streak is safe).
  final bool hinted;

  /// A practice game (a made puzzle, or a puzzle opened from a link):
  /// it is in the history list and can be reviewed, but it is not scored, so
  /// nothing that adds games up counts it (see [History.scoredGames]).
  final bool unscored;

  /// How long the game took, in milliseconds of active play; null for a game
  /// from before the time was kept.
  final int? ms;

  /// The achievement levels this game earned, each `id:level` (the index of
  /// the level, from 0): shown with the game in the history. A game from
  /// before they were kept has none.
  final List<String> earned;

  /// A mastermind game that always kept the largest pool: its replies had no
  /// chance in them, so its guesses have no luck.
  final bool largest;

  /// Its key in the guesses table; counts up, and is never reused.
  final int id;

  /// When it ended, in milliseconds since the epoch (UTC).
  final int at;
  final String lang;
  final GameMode mode;
  final int length;
  final int tries;

  /// How many words of that length the answer was drawn from.
  final int pool;

  /// How the answer was drawn, and so the chances the scores are worked out
  /// under. A row written before this was kept says by frequency, as it was
  /// the default then. A daily has its own rule, whatever this says: see
  /// [dailyUsesCurve].
  final Draw draw;

  /// The word or words to find: one in classic, four in quartet and relay race.
  final List<String> answers;
  final bool won;

  /// The date of the daily it was, or '' for an ordinary game (a [past] one
  /// has the day whose puzzle it was).
  final String daily;

  /// The [metricsVersion] its guess rows were worked out under.
  final int version;

  bool get isDaily => daily.isNotEmpty;

  /// Whether it was played as that day's own daily, and counts as it.
  bool get countsAsDaily => daily.isNotEmpty && !past && !unscored;

  /// Only a classic game has per-guess numbers that mean the same thing on every
  /// row, so only those are averaged in the overall numbers. Every single-board
  /// mode has its own playstyle (see hasPlaystyle).
  bool get isClassic => mode == GameMode.classic;

  /// The month it is kept under, `2026-10` (UTC): games are saved a month at a
  /// time, so finishing one rewrites only that month.
  String get month => monthOf(at);

  GameRow withVersion(int v) => GameRow(
    id: id,
    at: at,
    lang: lang,
    mode: mode,
    length: length,
    tries: tries,
    pool: pool,
    answers: answers,
    won: won,
    daily: daily,
    version: v,
    draw: draw,
    largest: largest,
    earned: earned,
    ms: ms,
    unscored: unscored,
    hinted: hinted,
    past: past,
    given: given,
  );

  /// This row with [earned] as what it earned.
  GameRow withEarned(List<String> earned) => GameRow(
    id: id,
    at: at,
    lang: lang,
    mode: mode,
    length: length,
    tries: tries,
    pool: pool,
    answers: answers,
    won: won,
    daily: daily,
    version: version,
    draw: draw,
    largest: largest,
    earned: earned,
    ms: ms,
    unscored: unscored,
    hinted: hinted,
    past: past,
    given: given,
  );

  /// The row as saved: a list, in this order, which is a good deal smaller than
  /// a map of named fields once there are thousands.
  List<Object?> toRow() => [
    id,
    at,
    lang,
    mode.index,
    length,
    tries,
    pool,
    answers,
    won ? 1 : 0,
    daily,
    version,
    draw.code,
    // (a thirteenth for the mastermind that kept the largest pool, and a
    // fourteenth for what the game earned: the thirteenth is then 0 or 1)
    if (largest ||
        earned.isNotEmpty ||
        ms != null ||
        unscored ||
        hinted ||
        past ||
        given.isNotEmpty)
      largest ? 1 : 0,
    if (earned.isNotEmpty ||
        ms != null ||
        unscored ||
        hinted ||
        past ||
        given.isNotEmpty)
      earned,
    // (a fifteenth for the time, which then has the two before it; null when
    // it is not known)
    if (ms != null || unscored || hinted || past || given.isNotEmpty) ms,
    // (a sixteenth, 1, for a game that is not scored, a seventeenth, 1, for a
    // game in which a hint was used, and an eighteenth, 1, for a past day's
    // daily played as an ordinary game; then a nineteenth, the words a rescue
    // opened with, when the eighteenth can be 0)
    if (unscored || hinted || past || given.isNotEmpty) unscored ? 1 : 0,
    if (hinted || past || given.isNotEmpty) hinted ? 1 : 0,
    if (past || given.isNotEmpty) past ? 1 : 0,
    if (given.isNotEmpty) given,
  ];

  /// Reads a row as [toRow] wrote it, or the map of named fields an earlier
  /// version wrote; a [FormatException] for anything else.
  static GameRow fromAny(Object? raw) {
    if (raw is Map) return fromJson(raw.cast<String, dynamic>());
    // (twelve, or thirteen with the largest-pool flag; eleven before the law the
    // answer was drawn under was kept)
    if (raw is! List || raw.length < 11 || raw.length > 19) {
      throw const FormatException('game');
    }
    return fromJson({
      'id': raw[0],
      'at': raw[1],
      'lang': raw[2],
      'mode': raw[3],
      'length': raw[4],
      'tries': raw[5],
      'pool': raw[6],
      'answers': raw[7],
      'won': raw[8] == 1
          ? true
          : raw[8] == 0
          ? false
          : throw const FormatException('won'),
      'daily': raw[9],
      'v': raw[10],
      if (raw.length >= 12) 'draw': raw[11],
      if (raw.length >= 13) 'lg': raw[12],
      if (raw.length >= 14) 'earned': raw[13],
      if (raw.length >= 15) 'ms': raw[14],
      if (raw.length >= 17) 'hinted': raw[16] == 1,
      if (raw.length >= 18) 'past': raw[17] == 1,
      if (raw.length >= 19) 'given': raw[18],
      if (raw.length >= 16)
        'unscored': raw[15] == 1
            ? true
            : raw[15] == 0
            ? false
            : throw const FormatException('unscored'),
    });
  }

  Map<String, Object> toJson() => {
    'id': id,
    'at': at,
    'lang': lang,
    'mode': mode.index,
    'length': length,
    'tries': tries,
    'pool': pool,
    'answers': answers,
    'won': won,
    if (daily.isNotEmpty) 'daily': daily,
    'v': version,
    'draw': draw.code,
    if (largest) 'lg': 1,
    if (earned.isNotEmpty) 'earned': earned,
    'ms': ?ms,
    if (unscored) 'unscored': true,
    if (hinted) 'hinted': true,
    if (past) 'past': true,
    if (given.isNotEmpty) 'given': given,
  };

  /// The earned levels of a saved row: a list of `id:level`, or `id:level:lex`
  /// with the lex it paid, kept as it is when it is one, a [FormatException]
  /// for anything else.
  static List<String> _earnedOf(Object? e) {
    if (e == null) return const [];
    if (e is! List || e.length > 60) throw const FormatException('earned');
    for (final x in e) {
      if (x is! String ||
          !RegExp(r'^[a-z0-9_]{1,40}:[0-3](:[0-9]{1,7})?$').hasMatch(x)) {
        throw const FormatException('earned');
      }
    }
    return [for (final x in e) x as String];
  }

  static GameRow fromJson(Map<String, dynamic> j) {
    final mode = _int(j['mode'], 0, GameMode.values.length - 1);
    final answers = j['answers'];
    // (a blitz run keeps every word it hid)
    final most = mode == GameMode.blitz.index ? 2000 : 4;
    if (answers is! List || answers.isEmpty || answers.length > most) {
      throw const FormatException('answers');
    }
    final length = _int(j['length'], 1, 12);
    final given = j['given'] ?? const [];
    if (given is! List || given.length > 10) {
      throw const FormatException('given');
    }
    final daily = j['daily'] ?? '';
    if (daily is! String || (daily.isNotEmpty && daily.length != 10)) {
      throw const FormatException('daily');
    }
    final lang = j['lang'];
    if (lang is! String || lang.isEmpty || lang.length > 12) {
      throw const FormatException('lang');
    }
    final won = j['won'];
    if (won is! bool) throw const FormatException('won');
    final unscored = j['unscored'] ?? false;
    if (unscored is! bool) throw const FormatException('unscored');
    return GameRow(
      id: _int(j['id'], 0, _big),
      at: _int(j['at'], 0, _maxMs),
      lang: lang,
      mode: GameMode.values[mode],
      length: length,
      tries: _int(j['tries'], 1, 40),
      pool: _int(j['pool'], 0, 100000),
      answers: [
        for (final a in answers)
          a is String && a.length == length
              ? a
              : throw const FormatException('answer'),
      ],
      won: won,
      daily: daily,
      version: _int(j['v'] ?? 0, 0, 1000),
      draw: j['draw'] is int
          ? Draw.fromCode(j['draw'] as int)
          : j['freq'] == false
          ? Draw.equal
          : Draw.frequency,
      largest: j['lg'] == 1,
      earned: _earnedOf(j['earned']),
      ms: j['ms'] == null ? null : _int(j['ms'], 0, _maxMs),
      unscored: unscored,
      hinted: j['hinted'] == true,
      past: j['past'] == true,
      given: [
        for (final w in given)
          w is String && w.length == length
              ? w
              : throw const FormatException('given'),
      ],
    );
  }
}

/// `2026-10` for a time in milliseconds since the epoch, in UTC.
String monthOf(int ms) {
  final d = DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
  return '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}';
}

/// One guess of one game: a row of the guesses table. [word] and [n] are the
/// facts; the rest is cached from the maths of the [metricsVersion] the game
/// was saved under, so it can be thrown away and worked out again.
class GuessRow {
  const GuessRow({
    required this.game,
    required this.n,
    required this.word,
    this.skill = 0,
    this.luck = 0,
    this.risk,
    this.before = 0,
    this.after = 0,
    this.gain = 0,
    this.rank,
    this.fresh = 0,
    this.fits = false,
    this.greens = 0,
    this.ms,
  });

  /// How long the step took in milliseconds of play (from the guess before it,
  /// or the start); null when not known (a game saved before it was kept).
  final int? ms;

  /// The [GameRow.id] it belongs to, and its place in the game from 0.
  final int game;
  final int n;
  final String word;

  /// Skill (0 to 100), luck (-100 to 100) and risk (0 to 100, null when not
  /// known or no choice was open) of the guess. For a quartet or relay race,
  /// skill and luck are the step's weighted mean over its boards and there is no
  /// risk.
  final double skill;
  final double luck;
  final double? risk;

  /// Words possible before and after it (0 for a quartet or relay race).
  final int before;
  final int after;

  /// The bits the outcome gained.
  final double gain;

  /// What the playstyle reads: how many of the guesses scored in its position
  /// gained more (percent; null when not known), how many of its letters were
  /// new to the game, whether it fits every clue (it could be the answer), and
  /// how many greens were known.
  final double? rank;
  final int fresh;
  final bool fits;
  final int greens;

  GuessRow withGame(int id) => GuessRow(
    game: id,
    n: n,
    word: word,
    skill: skill,
    luck: luck,
    risk: risk,
    before: before,
    after: after,
    gain: gain,
    rank: rank,
    fresh: fresh,
    fits: fits,
    greens: greens,
    ms: ms,
  );

  /// This row with [ms] as the time of its step.
  GuessRow withMs(int? ms) => GuessRow(
    game: game,
    n: n,
    word: word,
    skill: skill,
    luck: luck,
    risk: risk,
    before: before,
    after: after,
    gain: gain,
    rank: rank,
    fresh: fresh,
    fits: fits,
    greens: greens,
    ms: ms,
  );

  /// The row as saved, a list in this order (null for no risk or rank).
  List<Object?> toRow() => [
    game,
    n,
    word,
    _r(skill),
    _r(luck),
    risk == null ? null : _r(risk!),
    before,
    after,
    _r(gain),
    rank == null ? null : _r(rank!),
    fresh,
    fits ? 1 : 0,
    greens,
    // (a fourteenth, the time of the step, when it is known)
    if (ms != null) ms,
  ];

  /// Reads a row as [toRow] wrote it, or the older list or map an earlier
  /// version wrote (those are stale, and worked out again).
  static GuessRow fromAny(Object? raw) {
    if (raw is Map) return fromJson(raw.cast<String, dynamic>());
    if (raw is! List ||
        (raw.length != 9 && raw.length != 13 && raw.length != 14)) {
      throw const FormatException('guess');
    }
    return fromJson({
      'g': raw[0],
      'n': raw[1],
      'w': raw[2],
      's': raw[3],
      'l': raw[4],
      if (raw.length >= 13) ...{
        'r': raw[5],
        'b': raw[6],
        'a': raw[7],
        'x': raw[8],
        'k': raw[9],
        'f': raw[10],
        't': raw[11],
        'e': raw[12],
        if (raw.length == 14) 'ms': raw[13],
      } else ...{
        // the first nine: daring, risk in bits, then the pool sizes
        'b': raw[7],
        'a': raw[8],
      },
    });
  }

  Map<String, Object> toJson() => {
    'g': game,
    'n': n,
    'w': word,
    's': _r(skill),
    'l': _r(luck),
    if (risk != null) 'r': _r(risk!),
    'b': before,
    'a': after,
    'x': _r(gain),
    if (rank != null) 'k': _r(rank!),
    'f': fresh,
    't': fits ? 1 : 0,
    'e': greens,
    'ms': ?ms,
  };

  static GuessRow fromJson(Map<String, dynamic> j) {
    final word = j['w'];
    if (word is! String || word.isEmpty || word.length > 12) {
      throw const FormatException('word');
    }
    final r = j['r'];
    final k = j['k'];
    return GuessRow(
      game: _int(j['g'], 0, _big),
      // (some modes have no limit on guesses)
      n: _int(j['n'], 0, 20000),
      word: word,
      skill: _num(j['s'], 0, 100),
      luck: _num(j['l'], -100, 100),
      risk: r == null ? null : _num(r, 0, 100),
      before: _int(j['b'], 0, 1000000),
      after: _int(j['a'], 0, 1000000),
      gain: j['x'] == null ? 0 : _num(j['x'], 0, 1000),
      rank: k == null ? null : _num(k, 0, 100),
      fresh: j['f'] == null ? 0 : _int(j['f'], 0, 12),
      fits: j['t'] == 1,
      greens: j['e'] == null ? 0 : _int(j['e'], 0, 12),
      ms: j['ms'] == null ? null : _int(j['ms'], 0, _maxMs),
    );
  }
}

/// The row for guess number [n] of a game, from how it scored. Its game is
/// filled in when the game is saved.
GuessRow guessRowOf(int n, GuessMetrics m) => GuessRow(
  game: 0,
  n: n,
  word: m.guess,
  skill: m.skill,
  luck: m.luck,
  risk: m.risk,
  before: m.before,
  after: m.after,
  gain: m.gain,
  rank: m.rank,
  fresh: m.fresh,
  fits: m.possible,
  greens: m.greens,
);

const _big = 1000000000;

/// Milliseconds: 1e13 is the year 2286.
const _maxMs = 10000000000000;

/// Three decimals are plenty for a cached score and keep the file small.
double _r(double v) => (v * 1000).round() / 1000;

int _int(Object? v, int lo, int hi) {
  if (v is! int || v < lo || v > hi) throw FormatException('number $v');
  return v;
}

double _num(Object? v, double lo, double hi) {
  if (v is! num || v.isNaN || v < lo || v > hi) {
    throw FormatException('number $v');
  }
  return v.toDouble();
}

/// The play history, as two tables: the games, and a row for every guess of
/// every game. It keeps what was played, not just how it scored, so skill, luck
/// and daring can be worked out again if the maths changes.
///
/// There can be thousands of games, so it is kept (and saved) a month at a time
/// ([GameRow.month]): it notes which months have changed ([dirtyMonths]) so that
/// finishing a game rewrites one chunk, not the whole record.
class History {
  History({List<GameRow>? games, List<GuessRow>? guesses})
    : games = games ?? [],
      _guesses = guesses ?? [] {
    _index();
  }

  /// Oldest first. Every game, the unscored ones too: this is what the list and
  /// a review show. Whatever adds games up reads [scoredGames] instead.
  final List<GameRow> games;
  final List<GuessRow> _guesses;
  final _byGame = <int, List<GuessRow>>{};
  var _next = 0;

  /// The months whose chunk has changed since it was last saved.
  final dirtyMonths = <String>{};

  /// Every guess row, by game then place.
  List<GuessRow> get guesses => List.unmodifiable(_guesses);

  void _index() {
    _byGame.clear();
    for (final g in _guesses) {
      (_byGame[g.game] ??= []).add(g);
    }
    for (final rows in _byGame.values) {
      rows.sort((a, b) => a.n.compareTo(b.n));
    }
    _next = games.fold<int>(0, (m, g) => g.id >= m ? g.id + 1 : m);
  }

  /// The guesses of game [id], in order.
  List<GuessRow> guessesOf(int id) => _byGame[id] ?? const [];

  /// The scored game of the daily of [date] in [lang] and [mode], if it is in
  /// the history (the latest, when there are several); with [past] the game
  /// that played the puzzle of that day after it, from a link.
  GameRow? dailyRow(
    String date,
    String lang,
    GameMode mode, {
    bool past = false,
  }) {
    for (var i = games.length - 1; i >= 0; i--) {
      final g = games[i];
      if (g.daily == date &&
          g.lang == lang &&
          g.mode == mode &&
          !g.unscored &&
          g.past == past) {
        return g;
      }
    }
    return null;
  }

  GameRow? byId(int id) {
    for (final g in games) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// Saves a finished game with its guesses (their `game` is filled in) and
  /// returns its row. The oldest games go once there are more than [historyCap].
  GameRow add({
    required int at,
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
  }) {
    final row = GameRow(
      id: _next++,
      at: at,
      lang: lang,
      mode: mode,
      length: length,
      tries: tries,
      pool: pool,
      answers: List.of(answers),
      won: won,
      daily: daily,
      draw: draw,
      largest: largest,
      ms: ms,
      unscored: unscored,
      hinted: hinted,
      past: past,
      given: List.of(given),
    );
    games.add(row);
    dirtyMonths.add(row.month);
    final mine = [for (final g in guesses) g.withGame(row.id)];
    _guesses.addAll(mine);
    _byGame[row.id] = mine;
    if (games.length > historyCap) _trim();
    return row;
  }

  /// Records what the game [id] earned, once the achievements have been worked
  /// out (after the game was saved): false when there is no such game.
  bool setEarned(int id, List<String> earned) {
    for (var i = games.length - 1; i >= 0; i--) {
      if (games[i].id == id) {
        games[i] = games[i].withEarned(earned);
        dirtyMonths.add(games[i].month);
        return true;
      }
    }
    return false;
  }

  /// Drops the oldest games (and their guesses) down to [historyCap].
  void _trim() {
    final drop = games.length - historyCap;
    final gone = <int>{};
    for (final g in games.take(drop)) {
      gone.add(g.id);
      dirtyMonths.add(g.month);
      _byGame.remove(g.id);
    }
    games.removeRange(0, drop);
    _guesses.removeWhere((g) => gone.contains(g.game));
  }

  /// The games that are scored, oldest first: every sum, mean, plot,
  /// playstyle and rebuild reads these (a practice game is not one of them).
  List<GameRow> get scoredGames => [
    for (final g in games)
      if (!g.unscored) g,
  ];

  /// The words [g] found, for the ones that collect won words: every answer,
  /// but of a blitz run only those it solved.
  List<String> foundAnswers(GameRow g) => g.mode == GameMode.blitz
      ? blitzSolvedWords(g.answers, [
          for (final r in guessesOf(g.id)) r.word,
        ], g.tries)
      : g.answers;

  /// What the blitz run [g] came to; null for a game of another mode.
  BlitzTally? blitzRunOf(GameRow g) {
    if (g.mode != GameMode.blitz) return null;
    final rows = guessesOf(g.id);
    return blitzTally(
      g.answers,
      [for (final r in rows) r.word],
      [for (final r in rows) r.ms],
      g.tries,
    );
  }

  /// The words the blitz daily of [date] solved in [lang], when it was played.
  int? blitzSolvedOn(String date, String lang) {
    final g = dailyRow(date, lang, GameMode.blitz);
    return g == null ? null : blitzRunOf(g)?.solved;
  }

  /// The most words a scored blitz run has solved in [lang] at [length] (0
  /// when there is none).
  int blitzBest(String lang, int length) {
    var best = 0;
    for (final g in games) {
      if (g.mode != GameMode.blitz || g.unscored) continue;
      if (g.lang != lang || g.length != length) continue;
      final n = blitzRunOf(g)!.solved;
      if (n > best) best = n;
    }
    return best;
  }

  /// The last [n] games of [mode], oldest first (those in [lang] when given):
  /// the ones a playstyle is read from. With no [mode], the games of every mode
  /// with a single board, mixed.
  List<GameRow> recent(GameMode? mode, [int n = 100, String? lang]) {
    final out = <GameRow>[];
    for (var i = games.length - 1; i >= 0 && out.length < n; i--) {
      final g = games[i];
      if (!g.unscored &&
          (mode == null
              ? g.mode.boards == 1 && g.mode.scored
              : g.mode == mode) &&
          (lang == null || g.lang == lang)) {
        out.add(g);
      }
    }
    return out.reversed.toList();
  }

  /// Games whose cached numbers are from an older [metricsVersion]. A game that
  /// is not scored has no numbers that anything reads, so it is never stale.
  List<GameRow> stale() => [
    for (final g in games)
      if (g.mode.scored && g.version != metricsVersion && !g.unscored) g,
  ];

  /// Replaces the numbers of game [id] with [rows] (worked out afresh), under
  /// the current version.
  void replaceGuesses(int id, List<GuessRow> rows) {
    final i = games.indexWhere((g) => g.id == id);
    if (i < 0) return;
    _guesses.removeWhere((g) => g.game == id);
    final mine = [for (final g in rows) g.withGame(id)];
    _guesses.addAll(mine);
    _byGame[id] = mine;
    games[i] = games[i].withVersion(metricsVersion);
    dirtyMonths.add(games[i].month);
  }

  /// The months that have games, oldest first.
  List<String> months() => ({for (final g in games) g.month}.toList()..sort());

  /// Everything as dirty, for a history that was just replaced or moved.
  void markAllDirty() => dirtyMonths.addAll(months());

  /// The games of [month] and their guesses, as the lists of rows a chunk
  /// saves.
  Map<String, Object> chunk(String month) {
    final mine = [
      for (final g in games)
        if (g.month == month) g,
    ];
    return {
      'games': [for (final g in mine) g.toRow()],
      'guesses': [
        for (final g in mine)
          for (final r in guessesOf(g.id)) r.toRow(),
      ],
    };
  }

  /// All of it, for a backup: the rows in the compact form.
  Map<String, Object> toJson() => {
    'games': [for (final g in games) g.toRow()],
    'guesses': [for (final g in _guesses) g.toRow()],
  };

  /// Reads what [toJson] wrote (or one chunk, or the older form with named
  /// fields), strictly: a [FormatException] for anything that is not a history
  /// of this app, since a backup is taken whole or not at all. A guess row
  /// whose game is missing is dropped, and a game with no guesses is refused.
  static History fromJson(Object? raw) => fromChunks([raw]);

  /// Reads what it can of [chunks], for the app's own storage, where one row
  /// that cannot be read must not cost the month it is in: a row that fails, a
  /// repeated id and a game left with no readable guess are left out and the
  /// rest kept. [dropped] says how many rows were left out.
  ///
  /// [refused], when given, is handed the place in [chunks] of every chunk
  /// that [fromJson] would refuse were it read alone (the very same rules, so
  /// that the caller need not read each chunk a second time to know).
  static (History, int) recover(Iterable<Object?> chunks, {Set<int>? refused}) {
    final games = <GameRow>[];
    final guesses = <GuessRow>[];
    final ids = <int>{};
    var dropped = 0;
    var at = -1;
    for (final raw in chunks) {
      at++;
      if (raw is! Map) {
        dropped++;
        refused?.add(at);
        continue;
      }
      final gs = raw['games'], rs = raw['guesses'];
      // what fromChunks refuses of a chunk alone: a list missing or too long,
      // a row that does not read, an id twice in it, a scored game with none
      // of its guesses in it
      var whole =
          gs is List &&
          rs is List &&
          gs.length <= historyCap &&
          rs.length <= historyCap * 40;
      final own = <GameRow>[];
      final ownIds = <int>{};
      final guessed = <int>{};
      // (a game read from an earlier chunk keeps the guesses it came with: its
      // twin in a later one, from an unread copy, adds none)
      final added = <int>{};
      if (gs is List) {
        for (final g in gs) {
          try {
            final row = GameRow.fromAny(g);
            if (refused != null) {
              own.add(row);
              if (!ownIds.add(row.id)) whole = false;
            }
            if (ids.add(row.id)) {
              games.add(row);
              added.add(row.id);
            } else {
              dropped++;
            }
          } catch (_) {
            dropped++;
            whole = false;
          }
        }
      }
      if (rs is List) {
        for (final r in rs) {
          try {
            final row = GuessRow.fromAny(r);
            if (refused != null) guessed.add(row.game);
            if (added.contains(row.game)) guesses.add(row);
          } catch (_) {
            dropped++;
            whole = false;
          }
        }
      }
      if (refused != null &&
          (!whole || own.any((g) => !g.unscored && !guessed.contains(g.id)))) {
        refused.add(at);
      }
    }
    final withGuesses = {for (final g in guesses) g.game};
    // (a practice game timed out before any guess has none, and is kept)
    final kept = [
      for (final g in games)
        if (g.unscored || withGuesses.contains(g.id)) g,
    ];
    dropped += games.length - kept.length;
    kept.sort((a, b) => a.id.compareTo(b.id));
    final keptIds = {for (final g in kept) g.id};
    return (
      History(
        games: kept,
        guesses: [
          for (final g in guesses)
            if (keptIds.contains(g.game)) g,
        ],
      ),
      dropped,
    );
  }

  /// Reads several chunks (or one whole history) as one history.
  static History fromChunks(Iterable<Object?> chunks) {
    final games = <GameRow>[];
    final guesses = <GuessRow>[];
    final ids = <int>{};
    var gameRows = 0, guessRows = 0;
    for (final raw in chunks) {
      if (raw is! Map) throw const FormatException('history');
      final gs = raw['games'], rs = raw['guesses'];
      if (gs is! List || rs is! List) throw const FormatException('history');
      gameRows += gs.length;
      guessRows += rs.length;
      if (gameRows > historyCap || guessRows > historyCap * 40) {
        throw const FormatException('history is too big');
      }
      for (final g in gs) {
        final row = GameRow.fromAny(g);
        if (!ids.add(row.id)) throw const FormatException('duplicate game');
        games.add(row);
      }
      for (final r in rs) {
        guesses.add(GuessRow.fromAny(r));
      }
    }
    games.sort((a, b) => a.id.compareTo(b.id));
    final kept = [
      for (final g in guesses)
        if (ids.contains(g.game)) g,
    ];
    final h = History(games: games, guesses: kept);
    for (final g in games) {
      if (!g.unscored && h.guessesOf(g.id).isEmpty) {
        throw const FormatException('no guesses');
      }
    }
    return h;
  }
}
