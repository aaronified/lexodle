import 'equations.dart';
import 'analysis_worker.dart';
import 'daily.dart';
import 'history.dart';
import 'geography.dart';
import 'logic.dart';
import 'modes.dart';
import 'multi_analysis.dart';
import 'multi_review.dart';
import 'review.dart';
import 'review_text.dart';
import 'store.dart' show earnedFrom, fullFrom, paidFrom;
import 'words.dart';

/// Rebuilding a finished game from the history, which keeps only its facts: the
/// answers and the guesses, in order. Everything else a review shows (the marks,
/// the words left, how each guess scored) is worked out from them again, in the
/// same way a game works it out as it is played, so a game from last month is
/// reviewed with today's maths.

/// The words that could have been the answer of [g], and the chances they had,
/// as the scores of the game are worked out under them: a daily from
/// [dailyCurveFrom] is drawn by the curve from the whole list, an earlier one
/// was one of its 3,000 words each equally likely, and any other game by the
/// way it was drawn. [key] names the law, for what is kept per law.
///
/// The words of a daily are those of the daily's own list ([WordBank.daily],
/// before the words that are no words were taken out), as the game had them:
/// the words left of a review must be the same whether it is opened at the end
/// of the game or from the history.
({List<String> eligible, Map<String, int>? law, String key}) lawOfGame(
  WordBank bank,
  GameRow g,
) {
  bank = _poolOf(bank, g);
  if (g.daily.isNotEmpty) {
    return dailyUsesCurve(g.daily)
        ? (
            eligible: List.of(bank.daily.guessable(g.length)),
            law: dailyBankOf(bank, g.mode, g.daily).law(g.length, Draw.sigmoid),
            // not 's': the daily's list is not the free game's
            key: identical(dailyBankOf(bank, g.mode, g.daily), bank)
                ? 'ds'
                : 'dk',
          )
        : (
            eligible: List.of(bank.daily.answers(g.length).take(dailyAnswers)),
            law: null,
            key: 'd',
          );
  }
  return (
    eligible: List.of(bank.answers(g.length)),
    law: bank.law(g.length, g.draw),
    key: switch (g.draw) {
      Draw.sigmoid => 's',
      Draw.equal => 'u',
      Draw.frequency => 'f',
    },
  );
}

/// The pool of the day of [g]: of the equations, or of [bank]'s language.
WordBank _poolOf(WordBank bank, GameRow g) => g.mode == GameMode.equations
    ? Equations.bankOfGame(bank, g.daily, g.at)
    : bank.onDayOf(g.daily, g.at);

/// The record a [ReviewPage] shows for the classic game [g] and its guess rows.
/// The scores in it are provisional until the review has analysed each step,
/// which it does itself when no analysis is given. [theirName]: whose game it is,
/// when it is not the player's own.
GameRecord replayClassic(
  WordBank bank,
  GameRow g,
  List<GuessRow> rows, {
  String? theirName,
}) {
  bank = _poolOf(bank, g);
  var answer = g.answers.first;
  final blind = g.mode == GameMode.blind;
  final drawn = lawOfGame(bank, g);
  var eligible = drawn.eligible;
  // a word list that has since changed may not hold the answer any more: it is
  // still the answer, so it is among the possible words
  if (!eligible.contains(answer)) eligible.insert(0, answer);
  final law = drawn.law;
  // a rescue starts from what its given words leave
  final given = [
    for (final w in g.given)
      (w, evaluate(answer, w, plain: bank.language.code == 'en')),
  ];
  for (final (w, m) in given) {
    eligible = filterEligible(
      eligible,
      w,
      m,
      plain: bank.language.code == 'en',
    );
  }
  final guesses = <String>[];
  final marks = <List<Mark>>[];
  final metrics = <GuessMetrics>[];
  final befores = <List<String>>[];
  for (var i = 0; i < rows.length; i++) {
    final word = rows[i].word;
    if (g.mode == GameMode.equations) {
      answer = settledEquation(answer, word, guesses, marks);
    }
    final plain = bank.language.code == 'en';
    final m = evaluate(answer, word, blind: blind, plain: plain);
    final after = filterEligible(eligible, word, m, blind: blind, plain: plain);
    // (a free mastermind has no tries to run out of; a daily one has)
    final limited = g.mode == GameMode.mastermind
        ? g.daily.isNotEmpty && g.tries == mastermindDailyTries
        : !g.mode.unlimited;
    final measured = scoreGuess(
      eligible,
      word,
      after.length,
      finalTry: limited && i + 1 >= g.tries,
      solved: word == answer,
      triesLeft: limited ? g.tries - i : 99,
      weights: law,
      afterWords: after,
      provisional: true,
      fresh: freshLetters(word, [for (final (w, _) in given) w, ...guesses]),
      // the places of a blind game's greens are not shown
      greens: blind
          ? 0
          : knownGreens([for (final (_, m) in given) m, ...marks]),
      blind: blind,
    );
    // a reply with no chance in it has no luck
    metrics.add(g.largest ? measured.withoutLuck() : measured);
    befores.add(eligible);
    eligible = after;
    guesses.add(word);
    marks.add(m);
  }
  return GameRecord(
    bank: bank,
    length: g.length,
    poolSize: g.pool,
    answer: answer,
    guesses: guesses,
    marks: marks,
    metrics: metrics,
    befores: befores,
    finalEligible: eligible,
    won: g.won,
    tries: g.mode.unlimited ? 0 : g.tries,
    given: g.given,
    weights: law,
    kind: drawKindOf(g.draw, daily: g.daily, mode: g.mode),
    daily: g.daily.isNotEmpty,
    blind: blind,
    lockdown: g.mode == GameMode.lockdown,
    luckless: g.largest,
    earned: earnedFrom(g.earned),
    earnedPaid: paidFrom(g.earned),
    earnedFull: fullFrom(g.earned),
    earnedHinted: g.hinted,
    ms: g.ms,
    stepMs: [for (final r in rows) r.ms],
    unscored: g.unscored,
    theirName: theirName,
  );
}

/// The record a [MultiReviewPage] shows for the quartet or relay race [g].
MultiRecord replayMulti(
  WordBank bank,
  GameRow g,
  List<GuessRow> rows, {
  String? theirName,
}) {
  bank = _poolOf(bank, g);
  final game = MultiGame(
    plain: bank.language.code == 'en',
    g.mode,
    g.answers,
    g.tries,
    words: bank.guessable(g.length),
    // an earlier daily's answers were among its 3,000 words, as in the game
    possible: g.daily.isNotEmpty && !dailyUsesCurve(g.daily)
        ? bank.daily.answers(g.length).take(dailyAnswers).toList()
        : bank.narrowed
        ? bank.answers(g.length)
        : null,
    provisional: true,
    weights: lawOfGame(bank, g).law,
  );
  for (final r in rows) {
    game.guess(r.word);
  }
  return MultiRecord(
    bank: bank,
    mode: g.mode,
    length: g.length,
    tries: g.tries,
    answers: g.answers,
    guesses: game.guesses,
    steps: game.steps,
    won: game.won,
    weights: game.weights,
    kind: drawKindOf(g.draw, daily: g.daily),
    daily: g.daily.isNotEmpty,
    earned: earnedFrom(g.earned),
    earnedPaid: paidFrom(g.earned),
    earnedFull: fullFrom(g.earned),
    earnedHinted: g.hinted,
    ms: g.ms,
    stepMs: [for (final r in rows) r.ms],
    unscored: g.unscored,
    theirName: theirName,
  );
}

/// The guess rows of the classic game [g] worked out afresh: every guess is
/// scored against the best real guess in its position, and given its risk and rank.
/// Slow (it looks at every word the game accepts, for every guess).
///
/// The first guess of every game is made against every word, and is the same
/// position for all of them, so its analysis (the slowest) is kept in [opening]
/// when one is given, and used again for the next game of that language and
/// length.
Future<List<GuessRow>> rescoreClassic(
  WordBank bank,
  GameRow g,
  List<GuessRow> rows, {
  Map<String, Landscape>? opening,
}) async {
  bank = _poolOf(bank, g);
  final rec = replayClassic(bank, g, rows);
  final guessable = bank.guessable(g.length);
  final out = <GuessRow>[];
  for (var i = 0; i < rec.guesses.length; i++) {
    // the opening position is the same for every game under one law
    final key = i == 0
        ? '${bank.language.code}:${g.length}:${lawOfGame(bank, g).key}'
              '${g.mode == GameMode.blind ? 'b' : ''}${g.mode == GameMode.themed ? 't' : ''}'
              // (the pools of two days have as many words only when they are one)
              '${g.mode == GameMode.equations ? 'e' : ''}${guessable.length}'
              // (a rescue starts from what its given words leave)
              '${[for (final w in g.given) '$w${evaluate(rec.answer, w, plain: bank.language.code == 'en').map((m) => m.index).join()}'].join()}'
        : null;
    var land = key == null ? null : opening?[key];
    land ??= await analyseOffThread(
      rec.befores[i],
      rec.lockdown
          ? lockedGuesses(
              guessable,
              rec.guesses.take(i).toList(),
              rec.marks.take(i).toList(),
            )
          : guessable,
      weights: rec.weights,
      blind: rec.blind,
    );
    if (key != null) opening?[key] = land;
    out.add(
      guessRowOf(
        i,
        rec.metrics[i].withLandscape(land),
      ).withMs(i < rows.length ? rows[i].ms : null),
    );
  }
  return out;
}

/// The same for a quartet or relay race: a step's skill and luck are the means
/// over the boards it was made for, with each board's skill measured against its
/// best real guess. It has no risk.
Future<List<GuessRow>> rescoreMulti(
  WordBank bank,
  GameRow g,
  List<GuessRow> rows,
) async {
  bank = _poolOf(bank, g);
  final rec = replayMulti(bank, g, rows);
  final guessable = bank.guessable(g.length);
  final out = <GuessRow>[];
  for (var i = 0; i < rec.steps.length; i++) {
    final land = await analyseMulti(
      rec.steps[i].liveBefore,
      guessable,
      weights: rec.weights,
    );
    final step = rec.steps[i].withBests(land.bests);
    out.add(
      GuessRow(
        game: 0,
        n: i,
        word: rec.guesses[i],
        skill: step.skill,
        luck: step.luck,
        ms: i < rows.length ? rows[i].ms : null,
      ),
    );
  }
  return out;
}

/// Works out again every game saved under an older [metricsVersion], one after
/// another, newest first (the recent ones are what a playstyle and the latest
/// weeks are read from), and returns how many were done. There can be thousands,
/// so it can be stopped between games with [cancelled] and picked up later: each
/// game is replaced as it is done, and [onEach] says after every one so that the
/// caller can save. [bankFor] gives the word list of a language (null if it has
/// gone, which leaves that game as it is). A game that cannot be worked out is
/// left as it was.
Future<int> rescoreStale(
  History h,
  Future<WordBank?> Function(String lang) bankFor, {
  void Function(int done, int total)? onEach,
  bool Function()? cancelled,
}) async {
  final stale = h.stale().reversed.toList();
  final opening = <String, Landscape>{};
  var done = 0;
  for (final g in stale) {
    if (cancelled?.call() ?? false) break;
    try {
      final bank = g.mode == GameMode.themed
          ? await _placesBank(bankFor, g.lang)
          : g.mode == GameMode.equations
          ? await _equationsBank(bankFor, g.lang)
          : await bankFor(g.lang);
      if (bank == null) continue;
      final rows = h.guessesOf(g.id);
      final fresh = !g.mode.multi
          ? await rescoreClassic(bank, g, rows, opening: opening)
          : await rescoreMulti(bank, g, rows);
      h.replaceGuesses(g.id, fresh);
      done++;
      onEach?.call(done, stale.length);
    } catch (_) {
      // leave it stale: it is tried again next time
    }
  }
  return done;
}

/// The equations, as the bank of the language [lang].
Future<WordBank?> _equationsBank(
  Future<WordBank?> Function(String code) bankFor,
  String lang,
) async {
  final b = await bankFor(lang);
  return b == null ? null : Equations.load(b.language);
}

/// The places of the themed wordle, as the bank of the language [lang] (they
/// are English only).
Future<WordBank?> _placesBank(
  Future<WordBank?> Function(String code) bankFor,
  String lang,
) async {
  final en = await bankFor(lang);
  return en == null ? null : Geography.load(en.language);
}
