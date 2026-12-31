import 'dart:math';

import 'app_log.dart';
import 'blitz.dart';
import 'custom_mode.dart';
import 'custom_words.dart';
import 'daily.dart' show dailyHash, dailyShare;
import 'liar.dart';
import 'logic.dart';
import 'modes.dart';
import 'packs.dart' show enoughTargets;
import 'rescue.dart';
import 'share_link.dart' show hideGuesses, revealGuesses;

/// The rules of a custom game, with no screen. Every board keeps rows of its
/// own, so the rules can lie on top of one another: how many boards there are
/// and which take a guess, what a row shows, whether the word is settled or
/// dodges, the hearts, and a run of words.

/// What everyone in a duel plays: the mode, its words, and a [seed] for what is
/// drawn as the game goes (a word that dodges). The words of a run are its
/// chain; a word that dodges has none.
class CustomPuzzle {
  const CustomPuzzle(
    this.mode,
    this.answers,
    this.seed, {
    this.given = const [],
  });
  final CustomMode mode;
  final List<String> answers;
  final int seed;

  /// The words a rescue starts with, on every board. Those of a run are drawn
  /// word by word (see [CustomGame]), and none are here.
  final List<String> given;

  /// The words of a run: more than anyone has time for.
  static const chain = 30;

  /// A new one, or null when there are too few words.
  static CustomPuzzle? draw(CustomMode mode, CustomWords words, Random rng) {
    if (!enoughTargets(words.count(mode.length))) return null;
    final (words: pool, :weights) = words.answers(mode.length, mode.draw);
    final seed = rng.nextInt(1 << 30);
    if (mode.has(CustomRule.dodge)) {
      return CustomPuzzle(
        mode,
        const [],
        seed,
        given: mode.has(CustomRule.rescue) && !mode.run
            ? pickRescue(const [], randomDraw(pool, weights, rng))
            : const [],
      );
    }
    final List<String> answers;
    if (mode.run) {
      // a blitz draws its words as the blitz of the app does, unless there are
      // too few for that: then any that starts as it should
      final blitz = mode.has(CustomRule.blitz)
          ? BlitzChain(pool, weights, plain: words.bank.language.code == 'en')
          : null;
      answers = [];
      while (answers.length < chain) {
        answers.add(
          blitz != null && blitz.size >= chain
              ? blitz.next(
                  answers,
                  (under) => (rng.nextDouble() * under).floor(),
                )
              : _next(
                  pool,
                  weights,
                  blitz != null ? answers.lastOrNull : null,
                  answers.toSet(),
                  rng,
                ),
        );
      }
    } else if (mode.multi) {
      answers = chooseTargets(pool, weights, mode.boards, dailyShare, rng);
    } else {
      answers = [chooseWord(pool, weights, rng)];
    }
    return CustomPuzzle(
      mode,
      answers,
      seed,
      given: mode.has(CustomRule.rescue) && !mode.run
          ? pickRescue(
              answers,
              randomDraw(pool, weights, rng),
              plain: words.bank.language.code == 'en',
            )
          : const [],
    );
  }

  /// A word not in [used] that starts with the last letter of [after]; any
  /// other when no word does.
  static String _next(
    List<String> pool,
    List<int> weights,
    String? after,
    Set<String> used,
    Random rng,
  ) {
    List<int> only(bool Function(String w) can) => [
      for (final (i, w) in pool.indexed)
        !used.contains(w) && can(w) ? weights[i] : 0,
    ];
    var open = only((w) => after == null || linked(after, w));
    if (open.every((w) => w == 0)) open = only((_) => true);
    return chooseWord(pool, open, rng);
  }

  /// Whether [word] can come after [before] in a blitz.
  static bool linked(String before, String word) =>
      word[0] == before[before.length - 1];

  /// As the server keeps it with a duel: the words are hidden as a link hides
  /// guesses.
  String get text => Uri(
    queryParameters: {
      ...mode.toQuery(duel: true),
      if (answers.isNotEmpty) 'w': hideGuesses(answers),
      if (given.isNotEmpty) 'q': hideGuesses(given),
      's': '$seed',
    },
  ).query;

  /// Null for one this version cannot play.
  static CustomPuzzle? parse(String? text) {
    if (text == null) return null;
    final Map<String, String> q;
    try {
      q = Uri.splitQueryString(text);
    } catch (e) {
      appLog.w('custom', 'could not read a puzzle: ${e.runtimeType}');
      return null;
    }
    final mode = CustomMode.fromQuery(q), seed = int.tryParse(q['s'] ?? '');
    if (mode == null || seed == null) return null;
    final given = mode.has(CustomRule.rescue) && !mode.run
        ? revealGuesses(q['q'] ?? '')
        : const <String>[];
    if (given == null ||
        given.length !=
            (mode.has(CustomRule.rescue) && !mode.run ? rescueWords : 0) ||
        given.any((w) => w.length != mode.length)) {
      return null;
    }
    if (mode.has(CustomRule.dodge)) {
      return CustomPuzzle(mode, const [], seed, given: given);
    }
    final answers = revealGuesses(q['w'] ?? '');
    if (answers == null ||
        answers.any((w) => w.length != mode.length) ||
        (mode.run ? answers.isEmpty : answers.length != mode.boards)) {
      return null;
    }
    return CustomPuzzle(mode, answers, seed, given: given);
  }
}

/// A guess on one board: its true colours, and the lie of a liar's row.
class CustomRow {
  const CustomRow(this.guess, this.real, [this.lie]);
  final String guess;
  final List<Mark> real;
  final LiarTile? lie;

  bool get won => real.every((m) => m == Mark.correct);

  /// The colours it gives, the false one among them.
  List<Mark> get shown => [
    for (final (i, m) in real.indexed) lie?.at == i ? lie!.mark : m,
  ];
  int count(Mark mark) => real.where((m) => m == mark).length;
}

/// One hidden word and the guesses made at it.
class CustomBoard {
  CustomBoard._(this._game, this._no, this._word, this._pool);
  final CustomGame _game;
  final int _no;

  /// The word; null while it still dodges.
  String? _word;

  /// The words one that dodges can still be; null for a settled one.
  List<String>? _pool;
  final rows = <CustomRow>[];

  /// How many of the [rows], the first ones, were there from the start.
  int given = 0;

  /// Its first rows, which are no guesses of the player.
  void _give(List<String> words) {
    words.forEach(_guess);
    given = rows.length;
  }

  bool get solved => rows.isNotEmpty && rows.last.won;

  /// The word, or the one a board that dodges would settle on now.
  String get word => _word ?? _pool!.first;

  CustomRow _row(String word, String guess) => _game.rowOf(word, guess);

  void _guess(String guess) {
    if (_pool case final pool?) {
      // it answers as one of the words it can still be would, the same one for
      // everyone who came here by the same guesses
      final at = dailyHash(
        [
          'lexodle-custom',
          _game.puzzle.seed,
          _no,
          for (final r in rows) r.guess,
          guess,
        ].join('|'),
      );
      final word = pool[at % pool.length];
      final row = _row(word, guess);
      _pool = [
        for (final w in pool)
          if (row.won ? w == word : _game.alike(_row(w, guess), row)) w,
      ];
      rows.add(row);
      if (row.won) _settle();
    } else {
      rows.add(_row(_word!, guess));
    }
  }

  /// The rows as they were by the word it ended on: one that dodged told each
  /// of them by another word, and every lie is the settled word's.
  void _settle() {
    if (_pool == null) return;
    _word = word;
    _pool = null;
    for (final (i, r) in rows.indexed) {
      rows[i] = _row(_word!, r.guess);
    }
  }

  /// The letters in their places, by the true colours.
  List<(int, String)> get greens => [
    for (final r in rows)
      for (final (i, m) in r.real.indexed)
        if (m == Mark.correct) (i, r.guess[i]),
  ];
}

/// What a guess did.
class CustomStep {
  const CustomStep({
    this.solved = const [],
    this.opened = false,
    this.gain = 0,
    this.missed = false,
  });

  /// The boards it solved.
  final List<int> solved;

  /// The next word of a relay race opened.
  final bool opened;

  /// The seconds it added to a run, and whether it was the last one at a word
  /// not solved.
  final int gain;
  final bool missed;
}

class CustomGame {
  /// [pool] is the words that can be the answer: for a word that dodges, and for
  /// the first rows of a rescue that is a run.
  /// [plain]: an accent counts for nothing (English), see [evaluate].
  CustomGame(this.puzzle, {this.pool = const [], this.plain = false})
    : hearts = puzzle.mode.hearts {
    if (mode.run) {
      _open();
    } else {
      for (var i = 0; i < mode.boards; i++) {
        _open();
      }
    }
  }

  final CustomPuzzle puzzle;
  CustomMode get mode => puzzle.mode;
  final List<String> pool;
  final bool plain;

  /// The boards; in a run the words so far, the last of them the one that is
  /// on.
  final boards = <CustomBoard>[];
  final guesses = <String>[];

  /// The hearts left in a lockdown, and the words that cost one.
  int hearts;
  final refused = <String>{};

  /// The seconds a run has gained.
  int gained = 0;

  /// The time ran out, or a game played back stops here.
  bool _stopped = false;

  void _open() {
    final no = boards.length, before = boards.lastOrNull?.word;
    if (!mode.has(CustomRule.dodge)) {
      final all = puzzle.answers;
      final word = all[no % all.length];
      boards.add(
        CustomBoard._(this, no, word, null).._give(_given(no, [word], before)),
      );
      return;
    }
    final given = _given(no, const [], before);
    // (a word that dodges is still one the chain can go on with)
    final linked = !mode.has(CustomRule.blitz) || before == null
        ? pool
        : [
            for (final w in pool)
              if (CustomPuzzle.linked(before, w)) w,
          ];
    var open = linked.isEmpty ? pool : linked;
    if (mode.has(CustomRule.rescue)) {
      // (it is none of the words that the first rows colour too much of)
      final kept = [
        for (final w in open)
          if (!given.contains(w) && rescueFits([w], given, plain: plain)) w,
      ];
      if (kept.isNotEmpty) open = kept;
    }
    boards.add(CustomBoard._(this, no, null, open).._give(given));
  }

  /// The rows board [no] starts with: the words of a rescue, or in a blitz the
  /// word [before], whose last letter it starts with.
  List<String> _given(int no, List<String> target, String? before) {
    if (!mode.has(CustomRule.rescue)) {
      return [if (mode.has(CustomRule.blitz)) ?before];
    }
    if (!mode.run) return puzzle.given;
    // (drawn as the run goes, the same for everyone who plays it)
    return pickRescue(
      target,
      (k) =>
          pool[dailyHash('lexodle-rescue|${puzzle.seed}|$no|$k') % pool.length],
      plain: plain,
      skip: (w) => w == before,
    );
  }

  /// What [guess] is against [word].
  CustomRow rowOf(String word, String guess) {
    if (!mode.has(CustomRule.liar)) {
      return CustomRow(guess, evaluate(word, guess, plain: plain));
    }
    final row = LiarRow.of(word, guess, plain: plain);
    return CustomRow(guess, row.real, row.lie);
  }

  /// Whether the player cannot tell [a] from [b].
  bool alike(CustomRow a, CustomRow b) {
    if (a.won != b.won) return false;
    if (mode.has(CustomRule.blind)) {
      return a.count(Mark.correct) == b.count(Mark.correct) &&
          a.count(Mark.present) == b.count(Mark.present);
    }
    final x = a.shown, y = b.shown;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }

  /// The board a relay race or a run is on; null when all are played at once.
  int? get active => mode.run
      ? boards.length - 1
      : mode.relay
      ? min(boards.indexWhere((b) => !b.solved), boards.length) % boards.length
      : null;

  bool isLive(int i) =>
      !over && !boards[i].solved && (active == null || active == i);

  /// The letter the word that is on starts with in a blitz: the last of the one
  /// before. Null for the first word.
  String? get chainLetter => boards.length < 2
      ? null
      : boards[boards.length - 2].word.substring(mode.length - 1);

  int get solvedCount => boards.where((b) => b.solved).length;
  bool get won => !mode.run && boards.every((b) => b.solved);
  bool get lost =>
      _stopped ||
      (mode.has(CustomRule.lockdown) && hearts == 0) ||
      (!mode.run && !mode.unlimited && guesses.length >= mode.tries && !won);
  bool get over => won || lost;

  /// Whether the word of a run is over, and the next one waits for [advance].
  bool get wordOver => mode.run && (boards.last.solved || _spentWord);

  /// Whether the word of a run has had all its rows, the given one among them.
  bool get _spentWord =>
      !mode.unlimited && boards.last.rows.length >= mode.tries;

  /// The letters lockdown keeps in their places.
  List<(int, String)> get fixed =>
      mode.has(CustomRule.lockdown) && !over ? boards[active ?? 0].greens : [];

  /// The guesses that cannot be made again: a lie is told again the same way.
  Iterable<String> get spent => mode.run
      ? [for (final r in boards.last.rows) r.guess]
      : [...puzzle.given, ...guesses];

  /// Plays [guess], a word that can be guessed.
  CustomStep guess(String guess) {
    if (over || wordOver) return const CustomStep();
    final on = active;
    final live = [
      for (var i = 0; i < boards.length; i++)
        if (isLive(i)) i,
    ];
    final fresh = mode.run && _learns(guess);
    guesses.add(guess);
    for (final i in live) {
      boards[i]._guess(guess);
    }
    final solved = [
      for (final i in live)
        if (boards[i].solved) i,
    ];
    if (mode.run) {
      final n = solvedCount - solved.length;
      final missed = solved.isEmpty && _spentWord;
      final gain = solved.isNotEmpty
          ? blitzSolveGain(n, chained: mode.has(CustomRule.blitz))
          : !missed && fresh
          ? blitzClueGain(n)
          : 0;
      gained += gain;
      return CustomStep(solved: solved, gain: gain, missed: missed);
    }
    var opened = false;
    if (mode.relay) {
      // the next word opens with every guess so far, which may solve it at once
      for (var i = on! + 1; i < boards.length && boards[i - 1].solved; i++) {
        opened = true;
        for (final g in guesses) {
          if (boards[i].solved) break;
          boards[i]._guess(g);
        }
      }
    }
    if (over) _settle();
    return CustomStep(solved: solved, opened: opened);
  }

  /// Whether [guess] tells something the guesses at the word did not: by the
  /// colours, or where a row does not show them, by a letter not yet tried in
  /// its place.
  bool _learns(String guess) {
    final board = boards.last;
    if (mode.pencilled || mode.has(CustomRule.dodge)) {
      return [
        for (var i = 0; i < guess.length; i++)
          board.rows.every((r) => r.guess[i] != guess[i]),
      ].contains(true);
    }
    return blitzLearns(
      [for (final r in board.rows) (r.guess, r.real)],
      guess,
      evaluate(board.word, guess, plain: plain),
    );
  }

  /// On to the next word of a run.
  void advance() {
    if (!wordOver || over) return;
    boards.last._settle();
    _open();
  }

  /// A word that is not in the list, in a lockdown: it costs a heart the first
  /// time. Whether it did.
  bool refuse(String word) {
    if (over || !refused.add(word)) return false;
    hearts--;
    if (hearts == 0) _settle();
    return true;
  }

  /// Ends it here: the time is up.
  void stop() {
    if (over) return;
    _stopped = true;
    _settle();
  }

  void _settle() {
    for (final b in boards) {
      b._settle();
    }
  }

  /// Plays [guesses] one after the other, as they were played.
  void replay(Iterable<String> guesses) {
    for (final g in guesses) {
      if (wordOver) advance();
      if (over || g.length != mode.length) return;
      guess(g);
    }
  }

  /// How it went, for a duel: fewer is better, as in every mode. A game is its
  /// guesses; a run is what its solved words leave of [runTop]. Null when it was
  /// not solved.
  int? get score => mode.run
      ? (solvedCount == 0 ? null : max(1, runTop - solvedCount))
      : won
      ? min(guesses.length, runTop)
      : null;
  static const runTop = 999;
}
