import 'dart:math';

import 'logic.dart';
import 'modes.dart';

/// The rules of blitz, with no screen: the clock, what a guess earns, and the
/// chain of words.

/// What a run starts with, in seconds.
const blitzSeconds = 90;

/// The seconds a guess that shows something new adds, once [solved] words are
/// solved: 6, one less for each, and never less than 1.
int blitzClueGain(int solved) => max(1, 6 - solved);

/// The seconds a solved word adds, once [solved] words before it are solved: 25,
/// two less for each, and never less than 5.
int blitzSolveGain(int solved) => max(5, 25 - 2 * solved);

/// A run of this many words is a good one: a hot run, and the double fire of
/// the daily.
const blitzHot = 5;

/// What the guesses at one word have told of it.
class _Known {
  _Known(this.length, Iterable<(String, List<Mark>)> rows) {
    for (final (guess, marks) in rows) {
      final counts = _counts(guess, marks);
      for (final e in counts.entries) {
        final (:least, :capped) = e.value;
        if (least > (least_[e.key] ?? 0)) least_[e.key] = least;
        if (capped) most[e.key] = least;
      }
      for (var i = 0; i < guess.length; i++) {
        if (marks[i] == Mark.correct) {
          placed[i] = guess[i];
        } else {
          out.add('$i${guess[i]}');
        }
      }
    }
  }

  final int length;
  final placed = <int, String>{};
  final least_ = <String, int>{};
  final most = <String, int>{};
  final out = <String>{};

  /// How many of each letter of [guess] its [marks] put in the word, and
  /// whether there are no more.
  static Map<String, ({int least, bool capped})> _counts(
    String guess,
    List<Mark> marks,
  ) {
    final n = <String, int>{};
    final capped = <String>{};
    for (var i = 0; i < guess.length; i++) {
      n[guess[i]] ??= 0;
      if (marks[i] == Mark.absent) {
        capped.add(guess[i]);
      } else {
        n[guess[i]] = n[guess[i]]! + 1;
      }
    }
    return {
      for (final e in n.entries)
        e.key: (least: e.value, capped: capped.contains(e.key)),
    };
  }

  /// Every letter of the word is found: there is no other.
  bool get complete => least_.values.fold<int>(0, (a, b) => a + b) >= length;

  /// The most of [ch] the word can have, when that is known.
  int? mostOf(String ch) => most[ch] ?? (complete ? least_[ch] ?? 0 : null);

  /// Whether [ch] is known not to be in place [i].
  bool outOf(int i, String ch) {
    if (out.contains('$i$ch')) return true;
    final there = placed[i];
    if (there != null) return there != ch;
    // every copy of it is in place already
    final cap = mostOf(ch);
    return cap != null && placed.values.where((p) => p == ch).length >= cap;
  }

  bool learnsFrom(String guess, List<Mark> marks) {
    final counts = _counts(guess, marks);
    for (final e in counts.entries) {
      if (e.value.least > (least_[e.key] ?? 0)) return true;
      if (e.value.capped && mostOf(e.key) == null) return true;
    }
    for (var i = 0; i < guess.length; i++) {
      if (marks[i] == Mark.correct ? placed[i] == null : !outOf(i, guess[i])) {
        return true;
      }
    }
    return false;
  }
}

/// Whether the [marks] of [guess] tell something that [rows], the guesses made
/// at the same word, did not: a letter in its place, one more copy of a
/// letter, a letter with no more copies, or a place a letter is not in.
bool blitzLearns(
  Iterable<(String, List<Mark>)> rows,
  String guess,
  List<Mark> marks,
) => _Known(guess.length, rows).learnsFrom(guess, marks);

/// The next word of a chain: one of [words] that shares a letter with
/// [previous] (any word at the start of a run) and is not in [used].
/// [draw] gives the index of the kth word drawn. After many draws with no luck
/// the list is searched from the first of them on, first for a word that
/// links, then for any at all.
String nextInChain(
  List<String> words,
  String? previous,
  Set<String> used,
  int Function(int k) draw, {
  bool Function(String word)? skip,
}) {
  bool fresh(String w) => !used.contains(w) && !(skip?.call(w) ?? false);
  bool links(String w) => previous == null || sharesLetter(previous, w);
  for (var k = 0; k < 400; k++) {
    final w = words[draw(k)];
    if (fresh(w) && links(w)) return w;
  }
  final from = draw(0);
  String? any;
  for (var i = 0; i < words.length; i++) {
    final w = words[(from + i) % words.length];
    if (!fresh(w)) continue;
    if (links(w)) return w;
    any ??= w;
  }
  return any ?? words[from];
}

/// How a guess of a run went.
class BlitzStep {
  const BlitzStep(
    this.marks, {
    required this.gain,
    this.solved = false,
    this.missed = false,
  });
  final List<Mark> marks;

  /// The seconds it added.
  final int gain;
  final bool solved;

  /// It was the last guess the word had, and the word is shown.
  final bool missed;

  /// The word is over: the next one comes.
  bool get over => solved || missed;
}

/// A word of a run once it is over, or when the clock ran out on it.
typedef BlitzWord = ({String word, int guesses, bool solved});

/// A run: the words hidden so far, the last of them the one being guessed, and
/// every guess in order. [next] gives the word after [words] (see
/// [nextInChain]).
class BlitzRun {
  BlitzRun(this.next, {List<String> chain = const [], this.plain = false})
    : _chain = chain {
    words.add(chain.isEmpty ? next(words) : chain.first);
  }

  final String Function(List<String> words) next;

  /// Whether an accent counts for nothing (English), see [evaluate].
  final bool plain;
  final words = <String>[];

  /// The words of a run left half played, which it goes through again.
  final List<String> _chain;
  final guesses = <String>[];
  final done = <BlitzWord>[];

  /// The guesses at the word that is on, with their colours.
  final rows = <(String, List<Mark>)>[];

  /// The seconds added so far.
  int gained = 0;

  int get solved => done.where((w) => w.solved).length;
  int get missed => done.length - solved;
  String get word => words.last;
  String? get previous => words.length > 1 ? words[words.length - 2] : null;

  /// Plays [guess] at the word that is on. When it is the word's last, the run
  /// stays on it until [advance].
  BlitzStep play(String guess) {
    final marks = evaluate(word, guess, plain: plain);
    final found = marks.every((m) => m == Mark.correct);
    final last = !found && rows.length + 1 >= blitzMisses;
    final gain = found
        ? blitzSolveGain(solved)
        : !last && blitzLearns(rows, guess, marks)
        ? blitzClueGain(solved)
        : 0;
    guesses.add(guess);
    rows.add((guess, marks));
    gained += gain;
    return BlitzStep(marks, gain: gain, solved: found, missed: last);
  }

  /// Whether the word that is on is over: the next one waits for [advance].
  bool get wordOver =>
      rows.isNotEmpty &&
      (rows.length >= blitzMisses ||
          rows.last.$2.every((m) => m == Mark.correct));

  /// On to the next word.
  void advance() {
    if (!wordOver) return;
    done.add(_asDone());
    rows.clear();
    words.add(
      words.length < _chain.length ? _chain[words.length] : next(words),
    );
  }

  BlitzWord _asDone() => (
    word: word,
    guesses: rows.length,
    solved: rows.isNotEmpty && rows.last.$2.every((m) => m == Mark.correct),
  );

  /// Every word of the run, the one the clock ran out on last.
  List<BlitzWord> get all => [...done, _asDone()];
}

/// What a finished run comes to, from its [answers], its guesses and how long
/// each took ([ms], null where it is not known): the achievements and the
/// history read it.
typedef BlitzTally = ({int solved, int missed, int quick, int? fastest});

BlitzTally blitzTally(
  List<String> answers,
  List<String> guesses, [
  List<int?> ms = const [],
]) {
  var word = 0, tried = 0, time = 0, timed = true;
  var solved = 0, missed = 0, quick = 0;
  int? fastest;
  for (var i = 0; i < guesses.length && word < answers.length; i++) {
    tried++;
    final t = i < ms.length ? ms[i] : null;
    if (t == null) timed = false;
    time += t ?? 0;
    final found = guesses[i] == answers[word];
    if (!found && tried < blitzMisses) continue;
    if (found) {
      solved++;
      if (tried <= 3) quick++;
      if (timed && (fastest == null || time < fastest)) fastest = time;
    } else {
      missed++;
    }
    word++;
    tried = 0;
    time = 0;
    timed = true;
  }
  return (solved: solved, missed: missed, quick: quick, fastest: fastest);
}
