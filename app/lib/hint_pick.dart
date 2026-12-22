import 'dart:math';

import 'app_log.dart';
import 'lex.dart';
import 'logic.dart' show Mark;
import 'l10n/tr.dart';

/// What a bought hint reveals: [letter], and for a green one its place [pos].
/// In a quartet or a relay race it is for one [board] (0 in a single game).
class HintPick {
  const HintPick(this.kind, this.letter, [this.pos = 0, this.board = 0]);
  final HintKind kind;
  final String letter;
  final int pos;
  final int board;

  /// The same hint, for [board].
  HintPick onBoard(int board) => HintPick(kind, letter, pos, board);

  /// How a hint is kept in a saved game (an optional `hints` list there).
  Map<String, dynamic> toJson() => {
    'k': kind.name,
    'l': letter,
    if (pos != 0) 'p': pos,
    if (board != 0) 'b': board,
  };

  /// The hint in [j], or null when it is not a valid one for a game of
  /// [boards] boards, words of [length] and the [letters] of its language.
  static HintPick? fromJson(
    Object? j, {
    required int boards,
    required int length,
    required Set<String> letters,
  }) {
    if (j is! Map) return null;
    final kind = HintKind.named(j['k']);
    final l = j['l'], p = j['p'] ?? 0, b = j['b'] ?? 0;
    if (kind == null || l is! String || !letters.contains(l)) return null;
    if (p is! int || p < 0 || p >= length) return null;
    if (b is! int || b < 0 || b >= boards) return null;
    return HintPick(kind, l, p, b);
  }
}

/// The hints of a saved game's [json] (the `hints` value, absent in an old
/// save), those that are valid; never throws.
List<HintPick> hintsFromJson(
  Object? json, {
  required int boards,
  required int length,
  required Set<String> letters,
}) {
  try {
    if (json is! List) return [];
    return [
      for (final j in json)
        ?HintPick.fromJson(j, boards: boards, length: length, letters: letters),
    ];
  } catch (e) {
    appLog.w('hint', 'could not read the saved hints: ${e.runtimeType}');
    return [];
  }
}

/// The saved form of [picks].
List<Map<String, dynamic>> hintsToJson(Iterable<HintPick> picks) => [
  for (final h in picks) h.toJson(),
];

/// The hints of a game put back as they were when it was left: already paid
/// for, so nothing is charged and nothing is logged in the player's lex (the
/// purchases are taken from a scratch [Lex], free, and marked with [guesses]).
GameHints restoreHints(Iterable<HintPick> picks, {required int guesses}) {
  final game = GameHints();
  try {
    for (final h in picks) {
      Lex().spend(game, h.kind, guesses: guesses, free: true);
    }
  } catch (e) {
    appLog.w('hint', 'could not restore the hints: ${e.runtimeType}');
  }
  return game;
}

/// The letters of [answer] the player already has as green in [guesses], with
/// the places of them.
Set<int> _greenPlaces(String answer, Iterable<String> guesses) => {
  for (final g in guesses)
    for (var i = 0; i < answer.length && i < g.length; i++)
      if (g[i] == answer[i]) i,
};

/// Where the picks of the hints come from. A pick must not depend on the
/// answer (a seed made from it would let anyone who knows the rule narrow the
/// answer down from the hint), so it is a draw: the pick is kept with the game
/// when it is bought, and is never worked out again.
Random hintRandom = Random();

/// A random choice from [options] (sorted first, so the draw is over the same
/// list whatever the order of the input).
T? _choose<T extends Comparable<Object>>(List<T> options) {
  if (options.isEmpty) return null;
  final sorted = List.of(options)..sort();
  return sorted[hintRandom.nextInt(sorted.length)];
}

/// A grey hint: a letter of [letters] that is not in [answer]. Letters already
/// guessed or already hinted ([taken]) are not offered; null when none is left.
HintPick? pickGrey(
  String answer,
  List<String> guesses,
  Set<String> letters, {
  Iterable<HintPick> taken = const [],
}) {
  final seen = {for (final g in guesses) ...g.split('')};
  final hinted = {for (final h in taken) h.letter};
  final options = [
    for (final l in letters)
      if (!answer.contains(l) && !seen.contains(l) && !hinted.contains(l)) l,
  ];
  final l = _choose(options);
  return l == null ? null : HintPick(HintKind.grey, l);
}

/// A yellow hint: a letter that is in [answer] and not yet found (no green of
/// it in [guesses]) and not yet guessed at all. Null when every letter of the
/// answer has been guessed (found, or shown yellow), or hinted: there is
/// nothing new to say of the letters, the rest is where they go and how many.
HintPick? pickYellow(
  String answer,
  List<String> guesses, {
  Iterable<HintPick> taken = const [],
}) {
  final greens = _greenPlaces(answer, guesses);
  final found = {for (final i in greens) answer[i]};
  final hinted = {
    for (final h in taken)
      if (h.kind != HintKind.grey) h.letter,
  };
  final open = {
    for (var i = 0; i < answer.length; i++)
      if (!greens.contains(i) &&
          !found.contains(answer[i]) &&
          !hinted.contains(answer[i]))
        answer[i],
  }.toList();
  final seen = {for (final g in guesses) ...g.split('')};
  final fresh = [
    for (final l in open)
      if (!seen.contains(l)) l,
  ];
  final l = _choose(fresh);
  return l == null ? null : HintPick(HintKind.yellow, l);
}

/// A green hint: a place of [answer] that is not yet green in [guesses] (nor
/// given by an earlier hint), with its letter. Null when none is left.
HintPick? pickGreen(
  String answer,
  List<String> guesses, {
  Iterable<HintPick> taken = const [],
}) {
  final greens = _greenPlaces(answer, guesses);
  final hinted = {
    for (final h in taken)
      if (h.kind == HintKind.green) h.pos,
  };
  final options = [
    for (var i = 0; i < answer.length; i++)
      if (!greens.contains(i) && !hinted.contains(i)) i,
  ];
  final i = _choose(options);
  return i == null ? null : HintPick(HintKind.green, answer[i], i);
}

/// What a hint of [kind] says when there is nothing to reveal (and costs
/// nothing): for a yellow one, that every letter of the word is known.
String noHintText(HintKind kind) =>
    kind == HintKind.yellow ? tr.restHintAllKnown : tr.restHintNothing;

/// The hint of [kind], or null when there is nothing to reveal.
HintPick? pickHint(
  HintKind kind,
  String answer,
  List<String> guesses,
  Set<String> letters, {
  Iterable<HintPick> taken = const [],
}) => switch (kind) {
  HintKind.grey => pickGrey(answer, guesses, letters, taken: taken),
  HintKind.yellow => pickYellow(answer, guesses, taken: taken),
  HintKind.green => pickGreen(answer, guesses, taken: taken),
};

/// The hints of one board and one kind, shown together in one row.
class HintGroup {
  const HintGroup(this.board, this.kind, this.picks);
  final int board;
  final HintKind kind;
  final List<HintPick> picks;
}

/// Where the hints [picks] gave a letter of [word] (the winning word of a
/// finished board): the place of each tile and the kind of the hint. A green
/// hint marks only its own place, and only when the word has its letter there;
/// a yellow one every tile of its letter. A green outranks a yellow on the same
/// tile; a grey hint marks nothing (its letter is not in the word).
Map<int, HintKind> hintBulbs(String word, Iterable<HintPick> picks) {
  final out = <int, HintKind>{};
  for (final h in picks) {
    if (h.kind != HintKind.yellow) continue;
    for (var i = 0; i < word.length; i++) {
      if (word[i] == h.letter) out[i] = HintKind.yellow;
    }
  }
  for (final h in picks) {
    if (h.kind != HintKind.green) continue;
    if (h.pos < word.length && word[h.pos] == h.letter) {
      out[h.pos] = HintKind.green;
    }
  }
  return out;
}

/// The lines of the hints [picks] in a finished game's summary, in the order
/// they were bought: one for each green or yellow hint, and one for the grey
/// hints of a board (its letters ruled out together, at the place of the first).
List<HintGroup> hintLines(Iterable<HintPick> picks) {
  final out = <HintGroup>[];
  for (final h in picks) {
    final i = h.kind == HintKind.grey
        ? out.indexWhere((g) => g.board == h.board && g.kind == HintKind.grey)
        : -1;
    if (i < 0) {
      out.add(HintGroup(h.board, h.kind, [h]));
    } else {
      out[i].picks.add(h);
    }
  }
  return out;
}

/// [picks] gathered by board and kind, in the order each first came: two
/// greens of one board are one row with two letters in place, the yellows of a
/// board one row of tiles, the greys another.
List<HintGroup> groupHints(Iterable<HintPick> picks) {
  final out = <HintGroup>[];
  for (final h in picks) {
    final i = out.indexWhere((g) => g.board == h.board && g.kind == h.kind);
    if (i < 0) {
      out.add(HintGroup(h.board, h.kind, [h]));
    } else {
      out[i].picks.add(h);
    }
  }
  return out;
}

/// The keys of [keys] with the letters of the yellow and green hints of
/// [picks] marked on them too: a yellow hint turns its key yellow, a green one
/// green. A mark a guess gave is never made worse (green beats yellow, yellow
/// beats nothing), so a green key never goes back to yellow. Grey hints are
/// left to the caller, which greys their keys before the guesses' marks.
Map<String, Mark> withHintedKeys(
  Map<String, Mark> keys,
  Iterable<HintPick> picks,
) {
  final out = Map.of(keys);
  for (final h in picks) {
    final m = switch (h.kind) {
      HintKind.green => Mark.correct,
      HintKind.yellow => Mark.present,
      HintKind.grey => null,
    };
    if (m == null) continue;
    final old = out[h.letter];
    if (old == null || m.index < old.index) out[h.letter] = m;
  }
  return out;
}

/// The letters [hints] say are in the word, each with its place when the hint
/// gives it, as `ruledOut` takes them. With [plain] (English) the ï of
/// `naïve` is the i it is scored as, not one letter more.
Iterable<(String, int?)> knownFrom(
  Iterable<HintPick> hints, {
  bool plain = false,
}) => [
  for (final h in hints)
    if (h.kind != HintKind.grey)
      (
        plain && h.letter == 'ï' ? 'i' : h.letter,
        h.kind == HintKind.green ? h.pos : null,
      ),
];
