import 'dart:math' show max, min;

import 'blitz.dart' show BlitzChain, nextInChain;
import 'clock.dart';
import 'equations.dart';
import 'logic.dart' show Mark, evaluate, filterEligible;
import 'modes.dart';
import 'rescue.dart';
import 'retired_words.dart';
import 'words.dart';
import 'l10n/tr.dart';

/// The daily word: one word per language per day, the same for everyone on that
/// date.
///
/// It is not drawn at random on the device. The date and the language are
/// hashed to a number, and that number picks one of the [dailyAnswers] most
/// common words of the language at the daily's length, each equally likely (the
/// word frequency is never used for a daily, and no other word can be the
/// answer), so every device that has the same word list gets the same word with
/// no server.
/// The day is the player's own: it changes at their local midnight (the time
/// itself comes from the server, see [TrustedClock], so the device clock cannot
/// be set to another day). The difficulty is fixed too, whatever the settings
/// say.
const dailyLength = 5;
const dailyTries = 6;

/// How many of the most common words a daily can be: the rest are valid guesses
/// but never the answer.
const dailyAnswers = 3000;

/// The first date a daily is drawn by the sigmoid curve of [WordBank.curveWeights]
/// from the whole list, every word of it a valid guess: the commonest words
/// about equally likely, fewer and fewer past the 3,000th, and none to speak of
/// by the 3,500th. Earlier dates keep the draw they had, so that a daily played
/// before it replays against the same word.
const dailyCurveFrom = '2026-10-30';

/// From this date the words of a daily quartet or relay race may share a letter
/// with the chance of [dailyShare] percent, as in any other game (a word with
/// a letter twice counts as sharing one). Before, they shared none, which
/// favoured words with a letter twice: all four of them, one day.
const dailyShareFrom = '2026-10-31';

/// The chance, in percent, that a daily word may share a letter with an earlier
/// one, from [dailyShareFrom].
const dailyShare = 10;

/// From this date the geography daily favours the places of the "well known"
/// tier: each counts [dailyKnownTimes] times its chance on the curve of page
/// views. Earlier dates keep the plain curve.
const dailyKnownFrom = '2027-01-15';
const dailyKnownTimes = 4;

/// From this date (the IST day after it shipped) the equations may use 0 as a
/// number on either side. Earlier dates keep the pool without a lone 0, so
/// their dailies, reviews and replays do not change.
const dailyEquationZeroFrom = '2026-12-29';

/// From this date (the IST day after it shipped) no equation multiplies or
/// divides with a 0 (`0*8270=0`, `5+0*83=5`): the numbers beside it could be
/// anything. Earlier dates keep the pool with them.
const dailyEquationNoTimesZeroFrom = '2027-01-01';

/// [bank] as the daily of [mode] on [date] weighs its words.
WordBank dailyBankOf(WordBank bank, GameMode? mode, String date) =>
    mode == GameMode.themed &&
        date.length == 10 &&
        date.compareTo(dailyKnownFrom) >= 0
    ? bank.favouring(dailyKnownTimes)
    : bank;

/// From this date a day on which every daily was solved counts duo, liar, blitz
/// and rescue too. They have their dailies from the version that brought them; the
/// days before keep what they were.
const dailyAddedFrom = '2027-01-05';

/// The first day of the rescue daily: before it there is none, to play, to
/// choose or to open from a link.
const rescueDailyFrom = dailyAddedFrom;

/// From this date each word of the blitz daily starts with the last letter of
/// the one before it, which opens its board (see [BlitzRun.chained]). Earlier
/// dates keep the words they had, each sharing any letter with the one before.
/// It is some days after the change was made, so that it is in a release, and
/// most have it, before the words differ.
const dailyBlitzChainFrom = '2027-01-05';

/// Whether the blitz daily of [date] is such a chain.
bool dailyBlitzChained(String date) => date.compareTo(dailyBlitzChainFrom) >= 0;

/// The tries of a blind daily.
const blindDailyTries = 10;

/// Whether the daily of [date] is drawn by the curve.
bool dailyUsesCurve(String date) =>
    date.length == 10 && date.compareTo(dailyCurveFrom) >= 0;

/// The clock the daily reads: the server's time when it could be had, else the
/// device's. Tests replace it.
DateTime Function() dailyClock = TrustedClock.now;

String _ymd(DateTime d) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${d.year.toString().padLeft(4, '0')}-${two(d.month)}-${two(d.day)}';
}

/// The date of a daily as `2026-10-24`, on the calendar of India (IST, UTC+5:30)
/// for everyone: the day changes at the same instant all over the world.
String dailyDate([DateTime? now]) => _ymd(
  (now ?? dailyClock()).toUtc().add(const Duration(hours: 5, minutes: 30)),
);

/// The time on the player's own clock at which the dailies change (midnight
/// in India, 18:30 UTC), as `23:00`: the date the dailies have now ([now], by
/// [dailyClock]) is used, so a summer time shift of the device's zone counts.
String dailyChangeTime([DateTime? now]) {
  final t = (now ?? dailyClock()).toUtc();
  final local = DateTime.utc(t.year, t.month, t.day, 18, 30).toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(local.hour)}:${two(local.minute)}';
}

String _weekday(int d) => [
  tr.helpDayShort1,
  tr.helpDayShort2,
  tr.helpDayShort3,
  tr.helpDayShort4,
  tr.helpDayShort5,
  tr.helpDayShort6,
  tr.helpDayShort7,
][d - 1];

String _month(int m) => [
  tr.homeMonthShort1,
  tr.homeMonthShort2,
  tr.homeMonthShort3,
  tr.homeMonthShort4,
  tr.homeMonthShort5,
  tr.homeMonthShort6,
  tr.homeMonthShort7,
  tr.homeMonthShort8,
  tr.homeMonthShort9,
  tr.homeMonthShort10,
  tr.homeMonthShort11,
  tr.homeMonthShort12,
][m - 1];

/// A daily's date as the app shows it, `fri 13 nov` from `2026-11-13`: the
/// one format of Today and the game titles. A malformed [ymd] comes back as
/// it is.
String dailyDateLabel(String ymd) {
  final d = DateTime.tryParse(ymd);
  if (d == null || ymd.length != 10) return ymd;
  return tr.homeDate(_weekday(d.weekday), d.day, _month(d.month));
}

/// [date] moved by [days] (negative for earlier), still as `2026-10-24`.
/// A malformed [date] comes back unchanged.
String dailyShift(String date, int days) {
  final d = DateTime.tryParse(date);
  if (d == null) return date;
  // plain calendar arithmetic: no time zone is involved in moving a date
  return _ymd(DateTime.utc(d.year, d.month, d.day + days));
}

/// How each day of a daily log went: 0 missed, 1 solved, 2 solved with a double
/// fire (in three guesses or fewer, or with every guess at 80 skill or more).
/// -1 is a day not played that the player bridged by reigniting the streak
/// (issue #473): it neither adds to the streak nor breaks it.
const dailyMissed = 0, dailySolved = 1, dailyDouble = 2, dailySkipped = -1;

/// What reigniting a streak costs in lex, and the most missed days it bridges.
const reignitePrice = 100, reigniteMaxDays = 3;

/// The daily streak: the days in a row, up to [today], on which the daily was
/// solved. [log] maps a date to how that day went. A day not yet played does
/// not break it (the streak is still alive until the day is over); a day played
/// and missed does. A skipped day ([dailySkipped]) is passed over.
int dailyStreakOf(Map<String, int> log, String today) {
  final t = log[today];
  if (t == dailyMissed) return 0;
  var day = t == null ? dailyShift(today, -1) : today;
  var n = 0;
  while (true) {
    final v = log[day];
    if (v != dailySkipped) {
      if (v == null || v < dailySolved) break;
      n++;
    }
    day = dailyShift(day, -1);
  }
  return n;
}

/// A broken streak that can be reignited: its length, the days missed (oldest
/// first) and the last day before them.
typedef ReigniteOffer = ({int streak, List<String> days, String last});

/// The offer [log] allows on [today]: one to [reigniteMaxDays] days not played
/// at all right before today, after a streak that was still alive. A day played
/// and lost is not a missed day, and today already played takes it away.
ReigniteOffer? reigniteOfferOf(Map<String, int> log, String today) {
  if (log[today] != null || DateTime.tryParse(today) == null) return null;
  final days = <String>[];
  var day = dailyShift(today, -1);
  while (log[day] == null && days.length <= reigniteMaxDays) {
    days.insert(0, day);
    day = dailyShift(day, -1);
  }
  if (days.isEmpty || days.length > reigniteMaxDays) return null;
  final streak = dailyStreakOf(log, day);
  return streak > 0 ? (streak: streak, days: days, last: day) : null;
}

/// The last [days] dates ending with [today], oldest first: a rolling week,
/// not a calendar one, so today is always the last of them.
List<String> dailyRolling(String today, [int days = 7]) {
  if (DateTime.tryParse(today) == null) return const [];
  return [for (var i = days - 1; i >= 0; i--) dailyShift(today, -i)];
}

/// The weekday of [date] as one letter (m t w t f s s), for the calendar.
String dailyLetter(String date) {
  final d = DateTime.tryParse(date);
  return d == null ? '' : tr.homeDayLetters[d.weekday - 1];
}

const _prime = 2147483647; // 2^31 - 1

/// A secret put in at build time (`--dart-define=DAILY_SALT=...`, from the
/// repository secret of that name), so the words of the dailies cannot be read
/// off the source. Empty in a build without it, and in the tests.
const _salt = String.fromEnvironment('DAILY_SALT');

/// A number from [s], the same on every platform: only integer arithmetic that
/// stays below 2^53 (a web build has no 64-bit ints) and no `Random`, whose
/// sequence for a seed is not promised to stay the same between versions.
///
/// Characters are folded in with a polynomial hash; the rounds after it mix
/// bits non-linearly, so that dates a day apart land far apart rather than on
/// neighbouring words.
int dailyHash(String s) {
  var h = 1;
  for (final u in '$_salt$s'.codeUnits) {
    h = (h * 1000003 + u) % _prime;
  }
  for (var i = 0; i < 3; i++) {
    h ^= h >> 15;
    h = h * 48271 % _prime;
  }
  return h;
}

/// A word is not picked again for this many days after it was a daily.
const dailyNoRepeat = 90;

/// The first date the no-repeat rule runs from; earlier dates are a plain hash.
const _dailyAnchor = '2026-10-26';

// The picks made so far per language and list size, one per day from the anchor.
final _picks = <String, List<int>>{};

/// Which of [n] words the daily for [lang] on [date] is.
///
/// Each day takes a hashed pick; a word that was a daily in the last
/// [dailyNoRepeat] days is drawn again with the next counter. The days are
/// replayed from the anchor date, so the answer depends only on the date, never
/// on when the app was last opened or on any stored state.
int dailyIndex(String lang, String date, int n) {
  final d = DateTime.tryParse(date);
  final a = DateTime.utc(2026, 10, 26);
  final day = d == null
      ? -1
      : DateTime.utc(d.year, d.month, d.day).difference(a).inDays;
  if (day < 0 || day > 36500) return dailyHash('lexodle-daily|$lang|$date') % n;
  final picks = _picks.putIfAbsent('$lang|$n', () => []);
  final window = min(dailyNoRepeat, n - 1);
  while (picks.length <= day) {
    final ds = dailyShift(_dailyAnchor, picks.length);
    final from = picks.length - window;
    var k = 0;
    int pick;
    do {
      pick = dailyHash('lexodle-daily|$lang|$ds|$k') % n;
      k++;
    } while (picks.indexOf(pick, from < 0 ? 0 : from) >= 0);
    picks.add(pick);
  }
  return picks[day];
}

/// The running totals of [weights]: entry i is the sum of the first i + 1.
List<int> _totals(List<int> weights) {
  var t = 0;
  return [for (final w in weights) t += w];
}

/// The word a hash picks when each word has its weight: the first whose running
/// total is above the hash taken modulo the whole. Whole numbers only, so every
/// device picks the same.
int pickByWeight(List<int> totals, int hash) {
  final r = hash % totals.last;
  var lo = 0, hi = totals.length - 1;
  while (lo < hi) {
    final mid = (lo + hi) >> 1;
    if (totals[mid] > r) {
      hi = mid;
    } else {
      lo = mid + 1;
    }
  }
  return lo;
}

final _curveTotals = <String, List<int>>{};
final _curvePicks = <String, List<int>>{};

List<int> _totalsOf(String key, List<int> weights) =>
    _curveTotals.putIfAbsent('$key|${weights.length}', () => _totals(weights));

/// Which word the curve daily of [key] (the language, and the mode when it is
/// not classic) on [date] is, among words with [weights]. Like [dailyIndex],
/// a word that was a daily in the last [dailyNoRepeat] days is drawn again; the
/// days are replayed from [dailyCurveFrom]. A pick for which [retired] says yes
/// (it is given the index and the day) is drawn again too. Days from
/// [later].from are drawn with its weights instead.
///
/// A pick for which [swap] says yes (a swear word, a name, a word no dictionary
/// has) is only swapped for another on its own day: the replay keeps it, so that
/// no other day moves and a version of the app from before has the same dailies
/// on all of them.
int dailyCurveIndex(
  String key,
  String date,
  List<int> weights, {
  bool Function(int index, String date)? retired,
  bool Function(int index)? swap,
  ({String from, List<int> weights})? later,
}) {
  final d = DateTime.tryParse(date);
  final a = DateTime.utc(2026, 10, 30);
  final day = d == null
      ? 0
      : DateTime.utc(d.year, d.month, d.day).difference(a).inDays;
  final totals = _totalsOf(key, weights);
  final laterTotals = later == null
      ? null
      : _totalsOf('$key|from ${later.from}', later.weights);
  int pick(String ds, int k) => pickByWeight(
    laterTotals != null && ds.compareTo(later!.from) >= 0
        ? laterTotals
        : totals,
    dailyHash('lexodle-daily-curve|$key|$ds|$k'),
  );
  if (day < 0 || day > 36500) return pick(date, 0);
  final picks = _curvePicks.putIfAbsent(
    '$key|${weights.length}|${later?.from}',
    () => [],
  );
  final window = min(dailyNoRepeat, weights.length - 1);
  while (picks.length <= day) {
    final ds = dailyShift(dailyCurveFrom, picks.length);
    final from = picks.length - window;
    var k = 0;
    int p;
    do {
      p = pick(ds, k);
      k++;
    } while (picks.indexOf(p, from < 0 ? 0 : from) >= 0 ||
        (retired != null && retired(p, ds)));
    picks.add(p);
  }
  var p = picks[day];
  if (swap == null || !swap(p)) return p;
  final from = max(0, day - window);
  for (var k = 0; k < 1000; k++) {
    p = pick('$date|instead', k);
    if (!swap(p) &&
        !(retired != null && retired(p, date)) &&
        !picks.sublist(from, day + 1).contains(p)) {
      break;
    }
  }
  return p;
}

/// Whether the daily of [date] in [bank]'s language has another word in the
/// place of [word], on that day alone.
bool _swapped(WordBank bank, String word, String date) =>
    swearAnswer(bank.language.code, word, date) || !bank.canAnswer(word, date);

/// The guesses the mastermind daily allows (free play mastermind is endless).
const mastermindDailyTries = 6;

/// What the mastermind daily of [lang] on [date] answers to [guess], the
/// [index]th of the day: the marks one of the [words] still possible would give.
/// The word is drawn by a hash of the date, the language, the number of the guess
/// and the guess itself, so every device that has the same word list gets the
/// same replies, and a game left half played gives back what it said. The draw
/// is the one of the mastermind's random pools: each word equally likely, so a
/// reply is as likely as its pool is large. A word [out] says yes to (a swear
/// word, a name, a word no dictionary has) is drawn again.
List<Mark> mastermindDailyReply(
  List<String> words,
  String guess,
  String lang,
  String date,
  int index, {
  bool Function(String word)? out,
}) {
  if (words.isEmpty) return evaluate(guess, guess);
  final key = 'lexodle-daily-mastermind|$lang|$date|$index|$guess';
  var word = words[dailyHash(key) % words.length];
  if (out != null && out(word)) {
    final rest = [
      for (final w in words)
        if (!out(w)) w,
    ];
    if (rest.isNotEmpty) word = rest[dailyHash('$key|again') % rest.length];
  }
  return evaluate(word, guess);
}

/// What the mastermind daily of [date] in [bank]'s language answers to [guess]
/// after [guesses] got [marks]: [mastermindDailyReply] among the words of the
/// day's whole list that still fit. The words taken out of play since are still
/// counted, though never drawn, so the replies are the same in a version of the
/// app from before.
List<Mark> mastermindDailyAnswer(
  WordBank bank,
  String date,
  List<String> guesses,
  List<List<Mark>> marks,
  String guess,
) {
  final code = bank.language.code;
  final all = bank.dailyOn(date).answers(guess.length);
  var words = dailyUsesCurve(date) ? all : all.take(dailyAnswers).toList();
  for (var i = 0; i < guesses.length; i++) {
    words = filterEligible(words, guesses[i], marks[i], plain: code == 'en');
  }
  final playable = bank.daily.valid;
  return mastermindDailyReply(
    words,
    guess,
    code,
    date,
    guesses.length,
    out: (w) => !playable.contains(w) || !bank.canAnswer(w, date),
  );
}

/// Today's (or [date]'s) daily: the date and its answer.
/// A day of the dailies to open from the streak: the daily of [mode] on [date].
/// With [practice] it is played again for nothing (a day missed or left
/// unfinished): no streak, statistics, achievements or lex. With [past] it is
/// the puzzle of an earlier day a shared link opened: an ordinary scored game,
/// which leaves that day's daily record and streak alone.
class DailyDay {
  const DailyDay(
    this.mode,
    this.date, {
    this.practice = false,
    this.past = false,
    this.answers = const [],
    this.replay = const [],
    this.length = dailyLength,
    this.tries = dailyTries,
    this.given = const [],
  });
  final GameMode mode;
  final String date;
  final bool practice;
  final bool past;

  /// A day whose save is gone (played before finished days were kept): its
  /// answers, guesses, length, tries and the words a rescue opened with, from
  /// the history, played back at once.
  final List<String> answers;
  final List<String> given;
  final List<String> replay;
  final int length;
  final int tries;
}

class Daily {
  const Daily(
    this.date,
    this.answer, {
    this.length = dailyLength,
    this.tries = dailyTries,
    this.given = const [],
  });
  final String date;
  final String answer;

  /// The words a rescue of a link opens with; none for a daily, whose words are
  /// worked out from its date (see [rescueOf]).
  final List<String> given;

  /// The word length and the tries: the daily's own, or those of a puzzle a
  /// link carries (its [date] is then empty).
  final int length;
  final int tries;

  /// The daily of [bank]'s language on [date] (default today), or null when the
  /// language has no words of the daily's length.
  static Daily? of(
    WordBank bank, [
    String? date,
    GameMode mode = GameMode.classic,
  ]) {
    final d = date ?? dailyDate();
    if (mode == GameMode.equations) {
      // the same equation in every language, drawn from all of them
      final eqs = Equations.bankFor(bank, d).answers(equationDailyLength);
      if (eqs.isEmpty) return null;
      return Daily(
        d,
        eqs[dailyIndex('equations', d, eqs.length)],
        length: equationDailyLength,
        tries: equationDailyTries,
      );
    }
    bank = bank.dailyOn(d);
    final all = bank.answers(dailyLength);
    if (all.isEmpty) return null;
    // the mastermind's word is not chosen: what it says to each guess is drawn
    // from the date (see [mastermindDailyReply]), with [mastermindDailyTries] guesses
    if (mode == GameMode.mastermind) {
      return Daily(d, '', tries: mastermindDailyTries);
    }
    final code = bank.language.code;
    final key = mode == GameMode.classic ? code : '$code|${mode.name}';
    if (dailyUsesCurve(d)) {
      final w = bank.curveWeights(dailyLength);
      // the days before [dailyKnownFrom] are replayed with the weights they
      // were drawn by, so they keep their words
      final favoured = dailyBankOf(bank, mode, d);
      return Daily(
        d,
        all[dailyCurveIndex(
          key,
          d,
          w,
          later: identical(favoured, bank)
              ? null
              : (
                  from: dailyKnownFrom,
                  weights: favoured.curveWeights(dailyLength),
                ),
          // (an earlier day is replayed with the spelling it had)
          retired: (i, ds) =>
              retiredAnswer(code, bank.dailyOn(ds).answers(dailyLength)[i], ds),
          swap: (i) => mode == GameMode.themed
              ? swearAnswer('places', all[i], d)
              : _swapped(bank, all[i], d),
        )],
        tries: mode == GameMode.lockdown ? lockdownTries : dailyTriesOf(mode),
      );
    }
    final pool = all.length > dailyAnswers ? all.sublist(0, dailyAnswers) : all;
    return Daily(d, pool[dailyIndex(code, d, pool.length)]);
  }
}

/// The words a rescue of [answer] opens with, worked out: for the daily of
/// [date] from the date and the language, so they are the same for everyone, and
/// with no date (a game that did not keep its words) from the answer. They are
/// drawn by the curve the answers are, from the same words (no swear word, name
/// or word that is no word), and coloured as [pickRescue] says.
List<String> rescueOf(WordBank bank, String answer, [String date = '']) {
  final code = bank.language.code, length = answer.length;
  final daily = date.isNotEmpty;
  if (daily) bank = bank.dailyOn(date);
  final words = bank.answers(length);
  if (words.isEmpty) return const [];
  final totals = daily
      ? _totalsOf(code, bank.curveWeights(length))
      : _totals(bank.drawWeights(length, Draw.sigmoid));
  final key = 'lexodle-rescue|$code|${daily ? date : answer}';
  return pickRescue(
    [answer],
    (k) => words[pickByWeight(totals, dailyHash('$key|$k'))],
    plain: code == 'en',
    skip: (w) =>
        daily && (retiredAnswer(code, w, date) || _swapped(bank, w, date)),
  );
}

/// The words of the daily blitz run of a date, one after the other for as long
/// as the run lasts: drawn from the date and the language alone, each starting
/// with the last letter of the one before it (or, before [dailyBlitzChainFrom],
/// sharing any letter with it), so the chain is the same for everyone, whatever
/// they solve of it.
class DailyBlitz {
  DailyBlitz._(this.date, this._words, this._weights, this._totals, this._bank);
  final String date;
  final List<String> _words;
  final List<int> _weights, _totals;
  final WordBank _bank;
  String get _code => _bank.language.code;

  int get length => dailyLength;
  bool get chained => dailyBlitzChained(date);

  late final _chain = BlitzChain(
    _words,
    _weights,
    plain: _code == 'en',
    skip: _out,
  );

  /// The run of [bank]'s language on [date] (default today), or null when the
  /// language has no words of the daily's length.
  static DailyBlitz? of(WordBank bank, [String? date]) {
    bank = bank.dailyOn(date ?? dailyDate());
    final all = bank.answers(dailyLength);
    if (all.length < 2) return null;
    final code = bank.language.code;
    final weights = bank.curveWeights(dailyLength);
    return DailyBlitz._(
      date ?? dailyDate(),
      all,
      weights,
      _totalsOf(code, weights),
      bank,
    );
  }

  bool _out(String w) =>
      retiredAnswer(_code, w, date) || _swapped(_bank, w, date);

  /// The word after [before].
  String next(List<String> before) {
    int hash(int k) =>
        dailyHash('lexodle-daily-blitz|$_code|$date|${before.length}|$k');
    if (chained) return _chain.next(before, (under) => hash(0) % under);
    return nextInChain(
      _words,
      before.isEmpty ? null : before.last,
      before.toSet(),
      (k) => pickByWeight(_totals, hash(k)),
      skip: _out,
    );
  }

  /// The first [count] words.
  List<String> words(int count) {
    final out = <String>[];
    while (out.length < count) {
      out.add(next(out));
    }
    return out;
  }
}

/// The tries of a daily in [mode]: the fixed daily difficulty, with the extra
/// tries the mode has (none count in liar and rescue, and a blitz gives them to each
/// word; 7 for a duo, 9 for a quartet, 10 for a relay race).
int dailyTriesOf(GameMode mode) => switch (mode) {
  GameMode.mastermind => mastermindDailyTries,
  GameMode.blind => blindDailyTries,
  GameMode.equations => equationDailyTries,
  GameMode.liar || GameMode.rescue => noLimitTries,
  GameMode.blitz => blitzMisses,
  _ => triesFor(mode, dailyTries),
};

/// Today's (or [date]'s) daily duo, quartet or relay race: two or four words, drawn from
/// the date, the language and the mode alone, so that every device with the same
/// word list gets the same ones. They are five letters long, among the
/// [dailyAnswers] most common words, and share no letter, in the order they are
/// played.
class DailyMulti {
  DailyMulti(
    this.date,
    this.mode,
    this.answers, {
    this.length = dailyLength,
    int? tries,
  }) : tries = tries ?? dailyTriesOf(mode);
  final String date;
  final GameMode mode;
  final List<String> answers;

  /// The word length and the tries: the daily's own, or those of a puzzle a
  /// link carries (its [date] is then empty).
  final int length;
  final int tries;

  /// The daily of [mode] for [bank]'s language on [date] (default today), or
  /// null when the language has too few words of the daily's length.
  static DailyMulti? of(WordBank bank, GameMode mode, [String? date]) {
    final d = date ?? dailyDate();
    bank = bank.dailyOn(d);
    final all = bank.answers(dailyLength);
    final curve = dailyUsesCurve(d);
    final pool = curve || all.length <= dailyAnswers
        ? all
        : all.sublist(0, dailyAnswers);
    if (pool.length < mode.boards) return null;
    final code = bank.language.code;
    final totals = curve
        ? _totalsOf(code, bank.curveWeights(dailyLength))
        : null;
    String word(int k, int j, int t) {
      final h = dailyHash('lexodle-daily|$code|$d|${mode.name}|$k|$j|$t');
      return pool[totals == null ? h % pool.length : pickByWeight(totals, h)];
    }

    // from dailyShareFrom a word that shares a letter is kept with the chance
    // dailyShare, drawn from the date like everything else
    final mayShare = d.length == 10 && d.compareTo(dailyShareFrom) >= 0;
    bool keeps(List<String> chosen, String w, int k, int j, int t) {
      if (chosen.contains(w)) return false;
      if (retiredAnswer(code, w, d) || _swapped(bank, w, d)) return false;
      if (!mayShare) return chosen.every((o) => !sharesLetter(o, w));
      final shared =
          chosen.where((o) => sharesLetter(o, w)).length +
          (hasRepeatedLetter(w) ? 1 : 0);
      if (shared == 0) return true;
      final u = dailyHash('lexodle-share|$code|$d|${mode.name}|$k|$j|$t');
      return u % 100 < dailyShare;
    }

    for (var k = 0; k < 2000; k++) {
      final chosen = <String>[];
      for (var j = 0; j < mode.boards; j++) {
        String? pick;
        for (var t = 0; t < 60 && pick == null; t++) {
          final w = word(k, j, t);
          if (keeps(chosen, w, k, j, t)) pick = w;
        }
        if (pick == null) break;
        chosen.add(pick);
      }
      if (chosen.length == mode.boards) return DailyMulti(d, mode, chosen);
    }
    // no four words without a shared letter (a very small list): any four
    final chosen = <String>[];
    for (var t = 0; chosen.length < mode.boards; t++) {
      final w = word(0, 0, t);
      if (!chosen.contains(w)) chosen.add(w);
    }
    return DailyMulti(d, mode, chosen);
  }
}
