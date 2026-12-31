import 'dart:math';

import 'daily.dart' show dailyDate, rescueDailyFrom;
import 'l10n/tr.dart';
import 'logic.dart';
import 'multi_analysis.dart';

/// How a game is played. Classic is one word; the others have four boards that
/// share every guess (and one pool of tries).
enum GameMode {
  classic(1, 0),
  quartet(4, 3),
  relay(4, 4),
  lockdown(1, 0),
  themed(1, 0),
  blind(1, 0),
  // the two last were added after the others: a saved game or setting keeps its
  // mode by position, so the order here must not change
  equations(1, 0),
  mastermind(1, 0),
  // two words at once, one guess more than classic
  duo(2, 1),
  // one tile in every row lies; no limit on guesses
  liar(1, 0),
  // a run of words against a clock
  blitz(1, 0),
  // a classic game that opens with words already played (see rescue.dart); no
  // limit on guesses
  rescue(1, 0);

  const GameMode(this.boards, this.extraTries);

  /// The mode's name as shown, in the interface language. Never stored or
  /// compared with a fixed text: that is what [name] is for.
  String get label => switch (this) {
    classic => tr.gameClassic,
    quartet => tr.gameQuartet,
    relay => tr.homeModeRelay,
    lockdown => tr.gameLockdown,
    themed => tr.gameGeography,
    blind => tr.homeModeBlind,
    equations => tr.homeModeEquations,
    mastermind => tr.homeModeMastermind,
    duo => tr.duoName,
    liar => tr.liarName,
    blitz => tr.blitzName,
    rescue => tr.rescueName,
  };

  /// The line under the name, as shown.
  String get sub => switch (this) {
    classic => tr.homeSubClassic,
    quartet => tr.homeSubQuartet,
    relay => tr.homeSubRelay,
    lockdown => tr.homeSubLockdown,
    themed => tr.homeSubThemed,
    blind => tr.homeSubBlind,
    equations => tr.homeSubEquations,
    mastermind => tr.homeSubMastermind,
    duo => tr.duoSub,
    liar => tr.liarSub,
    blitz => tr.blitzSub,
    rescue => tr.rescueSub,
  };

  /// The modes of a swipe, in order, for the language [lang]: every mode, and
  /// themed (the last) only in English.
  static List<GameMode> loopFor(String lang) => [
    for (final m in [
      classic,
      duo,
      quartet,
      relay,
      lockdown,
      rescue,
      liar,
      blind,
      equations,
      mastermind,
      blitz,
      themed,
    ])
      if (m != themed || lang == 'en') m,
  ];

  /// The modes with no learn achievements and no solver.
  bool get added =>
      this == duo || this == liar || this == blitz || this == rescue;

  /// Whether the mode has a daily today: every mode has one, the rescue from
  /// [rescueDailyFrom].
  bool get hasDaily => hasDailyOn(dailyDate());

  /// Whether the mode has a daily on [date].
  bool hasDailyOn(String date) =>
      this != rescue || date.compareTo(rescueDailyFrom) >= 0;

  /// Whether a guess has skill and luck: the colours of a liar row may be
  /// false, and a blitz run is scored by the words it solves.
  bool get scored => this != liar && this != blitz;

  /// Whether the answers are equations, not words.
  bool get isEquations => this == equations;

  /// Whether the game has no tries to run out of (the word dodges for as long
  /// as it can, so the guesses are the score).
  bool get endless => this == mastermind;

  /// Whether there is no limit on guesses, in the daily as in free play. What
  /// is kept of such a game names [noLimitTries] in the place of its tries.
  bool get unlimited => this == liar || this == rescue;

  /// Whether a game has a number of tries to name: not an [unlimited] one, nor
  /// a blitz, whose tries are each word's.
  bool get limited => !unlimited && this != blitz;

  /// How many words are hidden.
  final int boards;

  /// Tries added to the difficulty's tries, since one guess serves every board.
  final int extraTries;

  bool get multi => boards > 1;
}

/// What a mode with no limit on guesses has in the place of its tries: its links,
/// its history rows and what is kept of it name this number, and nothing counts
/// it.
const noLimitTries = 20;

/// The rows of a word in blitz: the guesses it gets before it is missed.
const blitzMisses = 6;

/// The guesses a word gets in a run whose words are a chain (see
/// [BlitzRun.chained]): the word before is its first row. A run keeps this as
/// its tries in the history, and one of before that rule [blitzMisses].
const blitzChainTries = 5;

/// The guesses the [word]th word of a run (from 0) gets, by the [tries] the run
/// is kept with. The first word has none before it, so all the rows are free.
int blitzTriesAt(int word, int tries) => word == 0 ? blitzMisses : tries;

/// The words of a blitz run that were solved: [answers] in the order they were
/// hidden, [guesses] every guess of the run in order. A word ends when it is
/// guessed, or when its guesses are used up (see [blitzTriesAt]).
List<String> blitzSolvedWords(
  List<String> answers,
  List<String> guesses,
  int tries,
) {
  final out = <String>[];
  var word = 0, tried = 0;
  for (final g in guesses) {
    if (word >= answers.length) break;
    tried++;
    if (g == answers[word]) out.add(g);
    if (g == answers[word] || tried >= blitzTriesAt(word, tries)) {
      word++;
      tried = 0;
    }
  }
  return out;
}

/// How the answer of an ordinary game is drawn: by a sigmoid curve on how
/// common each word is (the default), with every word of the length equally
/// likely, or by how common each word is.
enum Draw {
  sigmoid,
  equal,
  frequency;

  /// The draw's name and what it does, as shown.
  String get label => switch (this) {
    sigmoid => tr.homeDrawSigmoid,
    equal => tr.homeDrawEqual,
    frequency => tr.homeDrawFrequency,
  };

  /// How a game record keeps it: 0 equal and 1 frequency, as the two values of
  /// the flag it replaced, and 2 the sigmoid curve.
  int get code => switch (this) {
    Draw.equal => 0,
    Draw.frequency => 1,
    Draw.sigmoid => 2,
  };

  static Draw fromCode(int code) => switch (code) {
    0 => Draw.equal,
    2 => Draw.sigmoid,
    _ => Draw.frequency,
  };
}

/// The largest chance of target words sharing a letter the slider offers.
const maxShare = 30;

int triesFor(GameMode mode, int base) => base + mode.extraTries;

/// Whether two words have a letter in common.
bool sharesLetter(String a, String b) => a.split('').any(b.contains);

/// Whether [w] has a letter twice. Words that do are the easiest to keep apart
/// from other words, so a draw that keeps words from sharing letters would
/// otherwise favour them.
bool hasRepeatedLetter(String w) => w.split('').toSet().length < w.length;

/// The tries of a lockdown game: its difficulty is the hearts, not the tries.
const lockdownTries = 6;

/// The hearts a lockdown game can have, easiest first, and what each is called.
const lockdownHearts = <(String name, int hearts)>[
  ('easy', 10),
  ('normal', 7),
  ('hard', 5),
  ('brutal', 3),
  ('sudden death', 1),
];

/// The tries a blind game can have, easiest first: with only counts to go on,
/// it takes more guesses than a classic game.
const blindTriesLevels = <(String name, int tries)>[
  ('easy', 14),
  ('normal', 10),
  ('hard', 8),
  ('brutal', 6),
];

/// The hearts of a daily lockdown.
const dailyHearts = 5;

/// The last hearts that throb: a game with this many or fewer left.
const throbHearts = 3;

/// Picks [count] different answers from [words] (weighted by [weights]).
///
/// [sharePct] is the chance, 0 to [maxShare], that a word is allowed to share
/// a letter with an answer already picked: a candidate that does is kept only
/// with that chance, and otherwise another is drawn. At 0 the words share no
/// letter whenever the language allows it. A pick can paint itself into a
/// corner (the words so far leave no disjoint candidate), so the whole choice
/// is started again, up to [restarts] times, keeping the one that was forced
/// to share least (a word with a letter twice counts as sharing one, or the
/// draw would favour such words); when none can avoid it (four 8-letter words cannot avoid
/// repeating a letter in a 26-letter alphabet) that is the result.
List<String> chooseTargets(
  List<String> words,
  List<int> weights,
  int count,
  int sharePct,
  Random rng, {
  int attempts = 200,
  int restarts = 30,
}) {
  final p = sharePct.clamp(0, maxShare) / 100;
  List<String>? bestSet;
  var bestForced = 1 << 30;
  for (var r = 0; r < restarts && bestForced > 0; r++) {
    final chosen = <String>[];
    var forced = 0;
    while (chosen.length < count && chosen.length < words.length) {
      String? best;
      var bestShared = 1 << 30;
      String? pick;
      for (var i = 0; i < attempts && pick == null; i++) {
        final w = chooseWord(words, weights, rng);
        if (chosen.contains(w)) continue;
        final shared =
            chosen.where((o) => sharesLetter(o, w)).length +
            (hasRepeatedLetter(w) ? 1 : 0);
        if (shared == 0 || rng.nextDouble() < p) {
          pick = w;
        } else if (shared < bestShared) {
          best = w;
          bestShared = shared;
        }
      }
      if (pick == null) {
        pick = best ?? words.firstWhere((w) => !chosen.contains(w));
        forced += bestShared == 1 << 30 ? 0 : bestShared;
      }
      chosen.add(pick);
    }
    if (forced < bestForced) {
      bestForced = forced;
      bestSet = chosen;
    }
  }
  return bestSet!;
}

/// What the mastermind answers to [guess]: the marks one of the [words] still
/// possible would give, drawn at random. A reply is a bucket (the words that
/// would give those marks), and drawing a word makes the chance of a bucket its
/// size over all the words, so the bucket that keeps the most words is the
/// likeliest and the player is nudged towards bad luck. The all-green bucket is
/// the guess alone, so it comes up with a chance of 1 in however many words are
/// left. A word [can] says no to (a name) is drawn again, so one that can be the
/// answer is always left.
List<Mark> mastermindReply(
  List<String> words,
  String guess,
  Random rng, {
  bool Function(String word)? can,
}) {
  if (words.isEmpty) return evaluate(guess, guess);
  final word = words[rng.nextInt(words.length)];
  if (can == null || can(word)) return evaluate(word, guess);
  final rest = words.where(can).toList();
  return evaluate(rest.isEmpty ? word : rest[rng.nextInt(rest.length)], guess);
}

/// What the mastermind answers to [guess] in its largest-pool variant: the marks
/// of the bucket (the words that would give them) that keeps the most of
/// [words]. It has no chance in it, so a player can work it out. A tie goes to
/// the bucket with the fewest greens, then the fewest yellows, then the marks
/// that come first (green, yellow, grey), so the all-green bucket (the guess
/// alone) is only chosen when it is the only one left. A bucket with no word that
/// [can] be the answer (names alone) is only chosen when there is no other.
List<Mark> mastermindLargest(
  List<String> words,
  String guess, {
  bool Function(String word)? can,
}) {
  if (words.isEmpty) return evaluate(guess, guess);
  final sizes = <String, int>{};
  final open = <String>{};
  final marks = <String, List<Mark>>{};
  for (final w in words) {
    final m = evaluate(w, guess);
    final k = m.map((x) => x.index).join();
    sizes[k] = (sizes[k] ?? 0) + 1;
    marks[k] = m;
    if (can == null || can(w)) open.add(k);
  }
  int count(String k, Mark x) => marks[k]!.where((m) => m == x).length;
  final best = (open.isEmpty ? sizes.keys : open).reduce((a, b) {
    if (sizes[a] != sizes[b]) return sizes[a]! > sizes[b]! ? a : b;
    final g = count(a, Mark.correct) - count(b, Mark.correct);
    if (g != 0) return g < 0 ? a : b;
    final y = count(a, Mark.present) - count(b, Mark.present);
    if (y != 0) return y < 0 ? a : b;
    return a.compareTo(b) <= 0 ? a : b;
  });
  return marks[best]!;
}

/// One hidden word and what the guesses made so far say about it.
class Board {
  Board(this.answer, {this.plain = false});
  final String answer;
  final bool plain;
  final marks = <List<Mark>>[];

  /// The guess number that solved it, or null.
  int? solvedAt;

  bool get solved => solvedAt != null;

  /// Applies [guess] to the board; returns whether it solved it.
  bool apply(String guess) {
    marks.add(evaluate(answer, guess, plain: plain));
    if (guess == answer ||
        (plain && plainSpelling(guess) == plainSpelling(answer)))
      solvedAt = marks.length - 1;
    return solved;
  }
}

/// The state of a duo, quartet or relay race game; pure, so it is tested without UI.
///
/// Given the [words] the game accepts, it also keeps the analysis the review
/// needs, step by step as the game is played: per board, the words still
/// possible, and per guess its skill, luck and what it did to each board (see
/// multi_analysis.dart). Without them it is only the rules of the game.
class MultiGame {
  /// Whether an accent counts for nothing (English), see [evaluate].
  final bool plain;

  MultiGame(
    this.mode,
    List<String> answers,
    this.tries, {
    List<String>? words,
    List<String>? possible,
    this.provisional = false,
    this.weights,
    this.plain = false,
  }) : boards = [for (final a in answers) Board(a, plain: plain)],
       _words = words,
       eligible = [
         // the very same list for every board at the start, so the analysis of
         // the first guess is worked out once for all of them; [possible] is
         // the words an answer can be, when they are fewer than [words] (a
         // daily draws from the most common only)
         for (final _ in answers) possible ?? words ?? <String>[],
       ] {
    if (words != null) {
      // a relay race opens the first board, a duo or a quartet every board
      for (var i = 0; i < (mode == GameMode.relay ? 1 : boards.length); i++) {
        heads.add(HeadStart(i, 0, words.length, words.length));
      }
    }
  }

  final GameMode mode;
  final int tries;
  final List<Board> boards;
  final guesses = <String>[];
  final List<String>? _words;

  /// The law the answers were drawn by, as weights; null for equal chances.
  final Map<String, int>? weights;

  /// Whether each guess's skill is provisional until the analysis has found the
  /// best real guess (see [GuessMetrics.ready]).
  final bool provisional;
  int _active = 0;

  /// The words still possible on each board, given every guess it has had
  /// (all the words the game accepts, not only the common ones the answer is
  /// drawn from: a player cannot know that list). Empty lists when the game
  /// was made without [words].
  final List<List<String>> eligible;

  /// Relay race: boards that were solved by the guesses made before they
  /// opened, the moment they opened (a free ride).
  int get freeRides => heads
      .where(
        (h) =>
            h.opensAfter > 0 &&
            boards[h.board].solved &&
            boards[h.board].solvedAt! < h.opensAfter,
      )
      .length;

  /// Won with one guess for each of the later words: in a duo or a quartet, the
  /// first word solved and then the other boards on the next guesses, one a
  /// guess; in a relay race, every word after the first solved by a single
  /// guess of its own, or by none (a free ride). The skilled cousin of one
  /// guess for every word, which is luck.
  bool get lateSingles {
    if (!won || boards.length < 2) return false;
    if (mode != GameMode.relay) {
      final s = [for (final b in boards) b.solvedAt!]..sort();
      for (var i = 1; i < s.length; i++) {
        if (s[i] != s[0] + i) return false;
      }
      return true;
    }
    // a relay board opens the guess after the one that solved the board before
    // it, or at the same moment when that one was solved by earlier guesses
    var opens = 0;
    for (var b = 0; b < boards.length; b++) {
      final at = boards[b].solvedAt!;
      if (b > 0 && at > opens) return false;
      if (at >= opens) opens = at + 1;
    }
    return true;
  }

  /// The analysis of each guess so far, and when each board opened.
  final steps = <MultiStep>[];
  final heads = <HeadStart>[];

  /// The board a relay race is on; null in a quartet, where all are live.
  int? get active => mode == GameMode.relay ? _active : null;

  bool get won => boards.every((b) => b.solved);
  bool get over => won || guesses.length >= tries;
  int get solvedCount => boards.where((b) => b.solved).length;

  /// What the guesses so far say about each letter on each board, for the
  /// keyboard: per letter, one entry per board, the best mark that board has
  /// shown for it (green over yellow over grey), or null if the board has not
  /// seen the letter yet (the keyboard greys a solved board's played letters,
  /// see [quartetKeys]).
  Map<String, List<Mark?>> letterMarks() {
    final out = <String, List<Mark?>>{};
    for (var b = 0; b < boards.length; b++) {
      final marks = boards[b].marks;
      for (var r = 0; r < marks.length; r++) {
        for (var i = 0; i < marks[r].length; i++) {
          final per = out[guesses[r][i]] ??= List<Mark?>.filled(
            boards.length,
            null,
          );
          final old = per[b];
          if (old == null || marks[r][i].index < old.index) {
            per[b] = marks[r][i];
          }
        }
      }
    }
    return out;
  }

  /// What board [i] alone says about each letter (the best mark it has shown),
  /// for a keyboard coloured like a single game's. In a relay race that is the
  /// active board's: its colours are the ones that matter, and the earlier
  /// guesses were already applied to it when it opened.
  Map<String, Mark> marksOf(int i) {
    final out = <String, Mark>{};
    final marks = boards[i].marks;
    for (var r = 0; r < marks.length; r++) {
      for (var k = 0; k < marks[r].length; k++) {
        final old = out[guesses[r][k]];
        if (old == null || marks[r][k].index < old.index) {
          out[guesses[r][k]] = marks[r][k];
        }
      }
    }
    return out;
  }

  /// Whether board [i] takes the next guess.
  bool isLive(int i) =>
      !over && !boards[i].solved && (mode != GameMode.relay || i == _active);

  /// Whether board [i] is still waiting for its turn (relay race only).
  bool isLocked(int i) =>
      mode == GameMode.relay && !boards[i].solved && i != _active;

  /// Plays [guess]. In a quartet it goes to every unsolved board. In a relay
  /// race it goes to the active board; when that is solved the next one opens
  /// with every earlier guess already applied, which may solve it at once.
  void guess(String guess) {
    if (over) return;
    guesses.add(guess);
    final words = _words;
    final finalTry = guesses.length >= tries;
    final live = [
      for (var i = 0; i < boards.length; i++)
        if (!boards[i].solved && (mode != GameMode.relay || i == _active)) i,
    ];
    final before = [for (final i in live) eligible[i]];
    for (final i in live) {
      boards[i].apply(guess);
      if (words != null) {
        eligible[i] = filterEligible(
          eligible[i],
          guess,
          boards[i].marks.last,
          plain: plain,
        );
      }
    }
    // boards with the very same list share what is made of it
    final contexts = Map<List<String>, SplitContext>.identity();
    final stepBoards = [
      if (words != null)
        for (var k = 0; k < live.length; k++)
          BoardStep(
            live[k],
            scoreGuess(
              before[k],
              guess,
              eligible[live[k]].length,
              finalTry: finalTry,
              triesLeft: tries - (guesses.length - 1),
              solved: boards[live[k]].solved,
              provisional: provisional,
              weights: weights,
              afterWords: eligible[live[k]],
              context: contexts[before[k]] ??= SplitContext(before[k], weights),
            ),
            boards[live[k]].solved,
          ),
    ];

    final opened = <HeadStart>[];
    if (mode == GameMode.relay) {
      while (boards[_active].solved && _active < boards.length - 1) {
        _active++;
        for (final g in guesses) {
          final done = boards[_active].apply(g);
          if (words != null) {
            eligible[_active] = filterEligible(
              eligible[_active],
              g,
              boards[_active].marks.last,
              plain: plain,
            );
          }
          if (done) break;
        }
        if (words != null) {
          opened.add(
            HeadStart(
              _active,
              guesses.length,
              eligible[_active].length,
              words.length,
            ),
          );
        }
      }
    }
    if (words != null) {
      heads.addAll(opened);
      steps.add(
        MultiStep(
          guess,
          stepBoards,
          before,
          finalTry: finalTry,
          opened: opened,
        ),
      );
    }
  }
}

/// What the answers of [mode] are called on the learn pages: the equations, the
/// places, or words.
String thingOf(GameMode mode, {bool plural = true}) => switch (mode) {
  GameMode.equations => plural ? 'equations' : 'equation',
  GameMode.themed => plural ? 'places' : 'place',
  _ => plural ? 'words' : 'word',
};
