import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'guess_input.dart';
import 'haptics.dart';
import 'keyboard.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'main.dart';
import 'solver_gate.dart';
import 'split_plot.dart';
import 'swipe_clear.dart';
import 'typing_keys.dart';
import 'ui.dart';
import 'words.dart';

/// One guess of a blind game and the two counts the game showed for it: the
/// letters right and in place, and the letters right elsewhere.
typedef BlindGuess = (String word, int green, int yellow);

/// The marks a blind guess shows, as [evaluate] sorts them with `blind: true`:
/// [green] greens, then [yellow] yellows, then absents up to [length].
List<Mark> blindMarks(int length, int green, int yellow) => [
  for (var i = 0; i < length; i++)
    i < green
        ? Mark.correct
        : i < green + yellow
        ? Mark.present
        : Mark.absent,
];

/// The words of [pool] still possible after the blind guesses in [history].
List<String> blindNarrow(List<String> pool, Iterable<BlindGuess> history) {
  var left = pool;
  for (final (word, green, yellow) in history) {
    left = filterEligible(
      left,
      word,
      blindMarks(word.length, green, yellow),
      blind: true,
    );
  }
  return left;
}

/// How [guess] splits [eligible] by the counts a blind game shows: (code, words)
/// pairs over [blindCode], biggest group first, ties by code.
List<(int, int)> blindGroups(List<String> eligible, String guess) {
  final counts = <int, int>{};
  for (final w in eligible) {
    counts.update(blindCode(w, guess), (c) => c + 1, ifAbsent: () => 1);
  }
  return [for (final e in counts.entries) (e.key, e.value)]..sort((a, b) {
    final by = b.$2.compareTo(a.$2);
    return by != 0 ? by : a.$1.compareTo(b.$1);
  });
}

/// The best next guess of a blind game with [triesLeft] tries, this one
/// included: scored by the words expected to be left over the count outcomes.
/// With two tries the guess with the best chance of solving it in time, with
/// one the likeliest word that fits (as the classic solver does).
Future<Recommendation?> blindRecommend(
  List<String> eligible,
  Iterable<String> candidates,
  int triesLeft, {
  Map<String, int>? weights,
}) async {
  if (eligible.isEmpty) return null;
  if (triesLeft >= 3) {
    final top = (await analyseGuesses(
      eligible,
      candidates,
      k: 1,
      weights: weights,
      blind: true,
    )).top;
    return top.isEmpty ? null : top.first;
  }
  int weightOf(String w) => max(weights?[w] ?? 1, 1);
  var total = 0;
  for (final w in eligible) {
    total += weightOf(w);
  }
  // the words expected to be left after [g], as the other picks are scored
  double expected(String g) =>
      expectedPool(eligible, g, weights: weights, blind: true);

  if (triesLeft <= 1) {
    var pick = eligible.first;
    for (final w in eligible) {
      if (weightOf(w) > weightOf(pick)) pick = w;
    }
    return Recommendation(
      pick,
      0,
      expected(pick),
      true,
      winChance: weightOf(pick) / total,
    );
  }
  final possible = eligible.toSet();
  String? pick;
  var best = -1.0;
  var scored = 0;
  for (final g in candidates) {
    final heaviest = <int, int>{};
    for (final w in eligible) {
      heaviest.update(
        blindCode(w, g),
        (v) => max(v, weightOf(w)),
        ifAbsent: () => weightOf(w),
      );
    }
    final chance = heaviest.values.fold<int>(0, (a, v) => a + v) / total;
    if (chance > best + 1e-12 ||
        (chance > best - 1e-12 &&
            pick != null &&
            !possible.contains(pick) &&
            possible.contains(g))) {
      best = chance;
      pick = g;
    }
    if (++scored % 40 == 0) await Future<void>.delayed(Duration.zero);
  }
  if (pick == null) return null;
  return Recommendation(
    pick,
    0,
    expected(pick),
    possible.contains(pick),
    winChance: best,
  );
}

/// Helps with a blind game played elsewhere: enter each guess and the two
/// counts the game showed (tap a count to step it up), and it narrows the words
/// still possible and recommends the best next guess, scored by the words
/// expected to be left over the count outcomes. [inPlay] holds the guesses of
/// the games in progress: a row that is one of them stops the solver (see
/// [SolverGate]).
class BlindSolverPage extends StatefulWidget {
  const BlindSolverPage({
    super.key,
    required this.bank,
    this.inPlay = const {},
    this.length,
    this.tries,
  });
  final WordBank bank;
  final Set<String> inPlay;

  /// Overrides for this page only; the saved length and tries when null.
  final int? length;
  final int? tries;

  @override
  State<BlindSolverPage> createState() => _BlindSolverPageState();
}

class _BlindSolverPageState extends State<BlindSolverPage> {
  final _focus = FocusNode();
  late final int length = widget.length ?? appState.length;
  late final int tries = widget.tries ?? appState.blindTries;
  late final List<String> _answers = widget.bank.answers(length);
  late final Set<String> _letters = widget.bank.letters(length);

  final history = <BlindGuess>[];
  late final input = GuessInput(length);
  int green = 0;
  int yellow = 0;
  String message = '';
  late List<String> eligible = _answers;
  Recommendation? rec;
  // up to five next guesses, best first: rec, then the best of the rest
  List<Recommendation> alts = const [];
  int altSel = 0;
  // each word's split of the words that fit, kept while the history stays
  final _splits = <String, (List<(int, int)>, double)>{};
  late final Set<String> _guessable = {
    for (final w in widget.bank.guessable(length)) w,
    ...widget.bank.answers(length),
  };
  bool busy = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    _solve();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  /// Whether a row entered is a guess of a game in progress.
  bool get _stopped =>
      SolverGate.stops([for (final (w, _, _) in history) w], widget.inPlay);

  Future<void> _solve() async {
    final run = ++_run;
    var left = _answers;
    try {
      left = blindNarrow(_answers, history);
    } catch (e) {
      appLog.w('blind solver', 'could not narrow the words: ${e.runtimeType}');
    }
    setState(() {
      eligible = left;
      busy = true;
      altSel = 0;
      _splits.clear();
    });
    if (_stopped) {
      setState(() {
        rec = null;
        alts = const [];
        busy = false;
      });
      return;
    }
    try {
      final candidates = recommendationCandidates(
        left,
        widget.bank.guessable(length),
      );
      final weights = widget.bank.law(length, appState.draw);
      final r = await blindRecommend(
        left,
        candidates,
        max(tries - history.length, 1),
        weights: weights,
      );
      final more = left.length > 1
          ? (await analyseGuesses(
              left,
              candidates,
              k: 5,
              weights: weights,
              blind: true,
            )).top
          : const <Recommendation>[];
      if (!mounted || run != _run) return; // a newer guess superseded this one
      setState(() {
        rec = r;
        alts = [
          ?r,
          for (final x in more)
            if (x.word != r?.word) x,
        ].take(5).toList();
        busy = false;
      });
    } catch (e) {
      appLog.w('blind solver', 'could not recommend: ${e.runtimeType}');
      if (!mounted || run != _run) return;
      setState(() {
        rec = null;
        alts = const [];
        busy = false;
      });
    }
  }

  void _type(String ch) {
    setState(() {
      if (input.type(ch, _letters) >= 0) message = '';
    });
  }

  void _back() {
    setState(() {
      if (input.back() >= 0) message = '';
    });
  }

  void _move(int by) => setState(() => input.move(by));

  void _clearRow() => setState(() => input.clearTyped());

  void _step(bool isGreen) => setState(() {
    if (isGreen) {
      green = (green + 1) % (length + 1);
    } else {
      yellow = (yellow + 1) % (length + 1);
    }
  });

  void _add() {
    if (!input.complete) {
      Haptics.fire(Haptic.reject);
      setState(
        () => message = input.hasBlank
            ? tr.gameFillBlanks
            : tr.gameNeedLetters(length),
      );
      return;
    }
    if (green + yellow > length) {
      Haptics.fire(Haptic.reject);
      setState(() => message = tr.reviewCountsOver(length));
      return;
    }
    history.add((input.word, green, yellow));
    input.clear();
    green = 0;
    yellow = 0;
    message = '';
    _solve();
  }

  void _undo() {
    if (history.isEmpty) return;
    history.removeLast();
    _solve();
  }

  void _use(String word) => setState(() {
    input.setWord(word);
    green = 0;
    yellow = 0;
    message = '';
  });

  late final _keys = TypingKeys(
    submit: _add,
    back: _back,
    clearRow: _clearRow,
    move: _move,
    type: _type,
  );

  KeyEventResult _onKey(FocusNode _, KeyEvent e) => _keys.handle(e);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(
                        pageMargin,
                        pageTopGap,
                        pageMargin,
                        12,
                      ),
                      children: [
                        if (history.isEmpty)
                          Text(
                            tr.reviewTypeCounts,
                            style: TextStyle(
                              fontSize: captionSize,
                              color: c.onSurface.withValues(alpha: dimAlpha),
                            ),
                          ),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, box) {
                            const gap = 6.0;
                            final size = min(
                              48.0,
                              (box.maxWidth - gap * (length - 1) - 14) /
                                  (length + 2),
                            );
                            Widget count(
                              int n,
                              Mark mark,
                              Key key,
                              VoidCallback? tap,
                            ) {
                              return GestureDetector(
                                key: key,
                                behavior: HitTestBehavior.opaque,
                                onTap: tap,
                                child: CountSquare(n, mark, size: size),
                              );
                            }

                            Widget row(
                              List<String> chars,
                              int g,
                              int y, {
                              int? cursor,
                              int? at,
                            }) => Padding(
                              padding: const EdgeInsets.only(bottom: gap),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: cursor == null
                                        ? _tiles(chars, size, gap)
                                        : SwipeClear(
                                            onClear: _clearRow,
                                            child: _tiles(
                                              chars,
                                              size,
                                              gap,
                                              cursor: cursor,
                                            ),
                                          ),
                                  ),
                                  const SizedBox(width: 8),
                                  count(
                                    g,
                                    Mark.correct,
                                    ValueKey('count-${at ?? 'h'}-g'),
                                    at == null ? null : () => _step(true),
                                  ),
                                  const SizedBox(width: gap),
                                  count(
                                    y,
                                    Mark.present,
                                    ValueKey('count-${at ?? 'h'}-y'),
                                    at == null ? null : () => _step(false),
                                  ),
                                ],
                              ),
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final (w, g, y) in history)
                                  row(w.split(''), g, y),
                                row(
                                  input.slots,
                                  green,
                                  yellow,
                                  cursor: input.cursor,
                                  at: history.length,
                                ),
                              ],
                            );
                          },
                        ),
                        if (message.isNotEmpty)
                          Text(message, style: TextStyle(color: c.error)),
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            OutlinedButton(
                              onPressed: history.isEmpty ? null : _undo,
                              child: Text(tr.reviewUndo),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: _add,
                                child: Text(tr.reviewAddGuess),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        _result(c),
                      ],
                    ),
                  ),
                  LetterKeyboard(
                    letters: _letters,
                    onLetter: _type,
                    onBlank: () => _type(GuessInput.blank),
                    onCursor: _move,
                    onEnter: _add,
                    onBack: _back,
                    enterLabel: tr.reviewAdd,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tiles(List<String> chars, double size, double gap, {int? cursor}) =>
      Row(
        children: [
          for (var i = 0; i < length; i++) ...[
            if (i > 0) SizedBox(width: gap),
            MarkTile(
              chars[i],
              seed: tileSeed(cursor == null ? chars.join() : '', i),
              size: size,
              cursor: i == cursor,
            ),
          ],
        ],
      );

  (List<(int, int)>, double) _split(String word) =>
      _splits.putIfAbsent(word, () {
        final average = eligible.isEmpty
            ? 0.0
            : expectedPool(
                eligible,
                word,
                weights: widget.bank.law(length, appState.draw),
                blind: true,
              );
        return (blindGroups(eligible, word), average);
      });

  String _label(int code) {
    final g = code ~/ (length + 1), y = code % (length + 1);
    return tr.reviewInPlace(g, y);
  }

  Widget _result(ColorScheme c) {
    final n = eligible.length;
    final left = tries - history.length;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    if (_stopped) return const SolverGateNote();
    if (n == 0) {
      return Text(
        tr.reviewNoWordCounts,
        style: TextStyle(color: c.error, fontSize: 13),
      );
    }
    if (n == 1) {
      return Text(
        tr.reviewOnlyWord(eligible.first),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      );
    }
    final line = Caption(
      '${tr.reviewWordsFit(n)} · ${tr.reviewTriesLeft(max(left, 0))}',
    );
    if (busy || alts.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          line,
          const SizedBox(height: 10),
          Caption(tr.reviewWorkingBest),
        ],
      );
    }
    final typed = input.complete ? input.word : null;
    final typedKnown = typed != null && _guessable.contains(typed);
    final Widget plot;
    if (typedKnown) {
      final (groups, avg) = _split(typed);
      plot = SplitPlot(
        word: typed,
        groups: groups,
        average: avg,
        length: length,
        highlight: green * (length + 1) + yellow,
        label: _label,
      );
    } else if (typed != null) {
      plot = Text(
        tr.reviewNotInWords(typed),
        style: TextStyle(fontSize: captionSize, color: dim),
      );
    } else {
      final word = alts[min(altSel, alts.length - 1)].word;
      final (groups, avg) = _split(word);
      plot = SplitPlot(
        word: word,
        groups: groups,
        average: avg,
        length: length,
        label: _label,
        idle: tr.reviewCountsIdle,
        onUse: () => _use(word),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        line,
        const SizedBox(height: 12),
        Caption(tr.reviewAlternatives),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (var i = 0; i < alts.length; i++)
              _chip(c, i, alts[i], selected: !typedKnown && i == altSel),
          ],
        ),
        const SizedBox(height: 12),
        plot,
      ],
    );
  }

  Widget _chip(
    ColorScheme c,
    int i,
    Recommendation r, {
    required bool selected,
  }) {
    final border = BorderRadius.circular(4);
    return InkWell(
      key: ValueKey('alt-${r.word}'),
      borderRadius: border,
      onTap: () => setState(() => altSel = i),
      child: Container(
        constraints: const BoxConstraints(minWidth: 78),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.surfaceContainerHighest : null,
          borderRadius: border,
          border: Border.all(
            color: selected ? c.onSurface : hairlineColor(c),
            width: selected ? 1 : hairlineWidth,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              r.word,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.5,
              ),
            ),
            Text(
              tr.reviewValueLeft(r.expected.toStringAsFixed(1)),
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurface.withValues(alpha: dimAlpha),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
