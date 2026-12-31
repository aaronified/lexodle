import 'clock.dart';
import 'daily.dart';
import 'modes.dart';
import 'share_link.dart' show givenOf, hideGuesses;
import 'words.dart';

/// A puzzle named by a link: the language, the mode, the length, the tries and
/// the words themselves, hashed; or a daily, by its date alone (everyone has
/// the same one in the app, so its words need not go in the link). Anyone who
/// opens the link plays it once, as an ordinary scored game, or today's daily as
/// their own daily (see link_gate.dart). A
/// link can also carry the guesses of whoever shared it, in plain, which
/// the page opens already played, not scored; a link from an end sheet carries them hidden, with
/// its sender (see share_link.dart).
///
/// The link is the web app's address with the puzzle in it (and the [draw] of
/// its words, `dr=s`, when it was not equal chances):
/// `https://…/lexodle/#/puzzle?l=en&m=classic&n=5&t=6&w=<hash>&g=crane.slate`,
/// or for a daily `https://…/lexodle/#/puzzle?l=en&m=classic&d=2026-12-17`.
class Puzzle {
  const Puzzle(
    this.lang,
    this.mode, {
    required this.length,
    required this.tries,
    required this.hashes,
    this.guesses = const [],
    this.draw = Draw.equal,
    this.given = const [],
  }) : date = '';

  /// The daily of [mode] in [lang] on [date].
  const Puzzle.daily(this.lang, this.mode, this.date)
    : length = 0,
      tries = 0,
      hashes = const [],
      guesses = const [],
      given = const [],
      draw = Draw.equal;

  /// A puzzle of these [answers] (one for classic, four for the others), with
  /// the guesses made so far when they are shared too. The words go in the link
  /// only as hashes.
  Puzzle.hashed(
    this.lang,
    this.mode, {
    required this.length,
    required this.tries,
    required List<String> answers,
    this.guesses = const [],
    this.draw = Draw.equal,
    this.given = const [],
  }) : hashes = [for (final a in answers) wordHash(a)],
       date = '';

  final String lang;
  final GameMode mode;

  final int length;
  final int tries;
  final List<String> hashes;
  final List<String> guesses;

  /// The words a rescue opens with (`o=`, hidden).
  final List<String> given;

  /// How the words were drawn, for the scores of whoever opens the link: equal
  /// when a link says nothing, as every link did before it said. A daily has
  /// its own rule by its date. The link carries it as `dr=` ([DiyPuzzle]'s
  /// letters; `d` is taken by the date here).
  final Draw draw;

  /// The date of a daily (`2026-12-17`), or '' for any other puzzle.
  final String date;

  bool get isDaily => date.isNotEmpty;

  /// The link to share.
  String get link {
    if (isDaily) {
      return '$puzzleBase#$puzzlePath?l=$lang&m=${mode.name}&d=$date';
    }
    final q = 'l=$lang&m=${mode.name}&n=$length&t=$tries&w=${hashes.join('.')}';
    final dr = switch (draw) {
      Draw.frequency => '&dr=f',
      Draw.equal => '',
      Draw.sigmoid => '&dr=s',
    };
    return '$puzzleBase#$puzzlePath?$q$dr'
        '${given.isEmpty ? '' : '&o=${hideGuesses(given)}'}'
        '${guesses.isEmpty ? '' : '&g=${guesses.join('.')}'}';
  }

  /// The puzzle a link names, or null when it names none: the language and the
  /// mode are missing or unknown, or the words, the length, the tries or the
  /// guesses are not what a puzzle has.
  static Puzzle? parse(Uri uri) {
    final q = uri.queryParameters;
    final lang = q['l'];
    final mode = GameMode.values.where((m) => m.name == q['m']);
    if (lang == null || !RegExp(r'^[a-z]{2,3}$').hasMatch(lang)) return null;
    if (mode.isEmpty) return null;
    final m = mode.first;

    // a daily, by its date: a real day of a mode that has a daily
    final d = q['d'];
    if (d != null) {
      final day = DateTime.tryParse(d);
      if (!m.hasDailyOn(d) ||
          day == null ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(d)) {
        return null;
      }
      return Puzzle.daily(lang, m, d);
    }

    // a blitz run is many words against a clock: a link names only its daily
    if (m == GameMode.blitz) return null;

    // the guesses the link carries, if any
    List<String> guesses = const [];
    final g = q['g'];
    if (g != null && g.isNotEmpty) {
      guesses = g.split('.');
    }

    final n = int.tryParse(q['n'] ?? ''), t = int.tryParse(q['t'] ?? '');
    final w = (q['w'] ?? '').split('.');
    if (n == null || n < 4 || n > 8 || t == null || t < 1 || t > 20) {
      return null;
    }
    if (w.length != m.boards ||
        w.any((h) => !RegExp(r'^[0-9a-f]{16}$').hasMatch(h))) {
      return null;
    }
    // (with no limit on guesses a link carries forty at most)
    if (!_guessesOk(guesses, n, m.unlimited ? 40 : t)) return null;
    return Puzzle(
      lang,
      m,
      length: n,
      tries: t,
      hashes: w,
      guesses: guesses,
      given: givenOf(q['o'], m, n),
      // (a draw this version does not know is left out, not refused)
      draw: switch (q['dr']) {
        'f' => Draw.frequency,
        's' => Draw.sigmoid,
        _ => Draw.equal,
      },
    );
  }

  static bool _guessesOk(List<String> guesses, int length, int tries) =>
      guesses.length <= tries &&
      guesses.every(
        (x) =>
            x.length == length &&
            RegExp(r'^\p{L}+$', unicode: true).hasMatch(x),
      );

  /// The words of the puzzle in [bank]: the ones whose hashes the link carries,
  /// found among the words of the length (null when one is not there: a link
  /// from a newer word list, or a damaged one).
  List<String>? answersIn(WordBank bank) {
    // (from the full list: a link made with a word since taken out still opens)
    final byHash = {for (final w in bank.everyWord(length)) wordHash(w): w};
    final out = <String>[];
    for (final h in hashes) {
      final w = byHash[h];
      if (w == null) return null;
      out.add(w);
    }
    return out;
  }
}

/// A word as 16 hex digits, for a link that must not give the word away at a
/// glance: two integer hashes (the same on every platform, see [dailyHash]) of
/// the word. It hides the word from a reader, not from someone who hashes the
/// word list; the app finds the word by hashing the words of the length.
String wordHash(String word) {
  String hex(int n) => n.toRadixString(16).padLeft(8, '0');
  return hex(dailyHash('lexodle-word-1|$word')) +
      hex(dailyHash('lexodle-word-2|$word'));
}

/// The answer of a game in play as it is saved on the device: hashed (and not
/// as the link hashes it), so the word is not readable in the saved data at a
/// glance. The game finds the word back by hashing its words ([savedAnswersIn]).
String savedAnswerHash(String word) => wordHash('saved|$word');

/// The words of [pool] whose [savedAnswerHash]es are [hashes], in order, or
/// null when one of them is not there (a word since taken out of the list).
List<String>? savedAnswersIn(Iterable<String> pool, List<String> hashes) {
  final want = hashes.toSet();
  final found = <String, String>{};
  for (final w in pool) {
    final h = savedAnswerHash(w);
    if (want.contains(h)) found.putIfAbsent(h, () => w);
    if (found.length == want.length) break;
  }
  final out = <String>[];
  for (final h in hashes) {
    final w = found[h];
    if (w == null) return null;
    out.add(w);
  }
  return out;
}

/// The address the links start from: the web app.
const puzzleBase = TrustedClock.hostUrl;

/// The route a link opens (see Routes.puzzle).
const puzzlePath = '/puzzle';
