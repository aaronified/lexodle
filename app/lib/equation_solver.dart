import 'dart:math';

import 'package:flutter/material.dart';

import 'analysis_worker.dart';
import 'app_log.dart';
import 'equations.dart';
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

/// Helps with an equations game played elsewhere: enter each guess equation and
/// tap its tiles to match the colours the game showed, and it narrows the
/// equations still possible and recommends the best next guess, scored by the
/// equations expected to be left. [bank] is the equations bank (see
/// [Equations.load]); [inPlay] holds the guesses of the games in progress: a
/// row that is one of them stops the solver (see [SolverGate]).
class EquationSolverPage extends StatefulWidget {
  const EquationSolverPage({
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
  State<EquationSolverPage> createState() => _EquationSolverPageState();
}

class _EquationSolverPageState extends State<EquationSolverPage> {
  final _focus = FocusNode();
  late final int length = widget.length ?? appState.eqLength;
  late final int tries = widget.tries ?? appState.eqTries;
  // The equations the answer can be: every one of the length.
  late final List<String> _answers = widget.bank.answers(length);
  late final Set<String> _letters = widget.bank.letters(length);

  final history = <(String, List<Mark>)>[];
  late final input = GuessInput(length);
  late final inputMarks = List.filled(length, Mark.absent);
  String message = '';
  late List<String> eligible = _answers;
  Recommendation? rec;
  // up to five next guesses, best first: rec, then the best of the rest
  List<Recommendation> alts = const [];
  int altSel = 0;
  // each equation's split of the equations that fit, kept while history stays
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
      SolverGate.stops([for (final (g, _) in history) g], widget.inPlay);

  Future<void> _solve() async {
    final run = ++_run;
    var left = _answers;
    try {
      for (final (g, m) in history) {
        left = filterEligible(left, g, m);
      }
    } catch (e) {
      appLog.w('equation solver', 'could not narrow: ${e.runtimeType}');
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
      // the tries left shape the advice: with two, the guess most likely to
      // solve it in time; with one, only an equation that fits
      final triesLeft = max(tries - history.length, 1);
      // the best splits are worked out on the worker thread: tens of
      // thousands of equations are too many for the screen's own
      final top = left.length > 1
          ? (await analyseOffThread(
              left,
              candidates,
              k: 5,
              // only the opening is worth keeping: a file for each later
              // position would push the games' own openings off the disk
              useDisk: history.isEmpty,
            )).top
          : const <Recommendation>[];
      final r = triesLeft >= 3 && top.isNotEmpty
          ? top.first
          : await recommendWithin(left, candidates, triesLeft);
      final more = top;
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
      appLog.w('equation solver', 'could not recommend: ${e.runtimeType}');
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
      final at = input.type(ch, _letters);
      if (at < 0) return;
      inputMarks[at] = Mark.absent; // a new letter starts unmarked
      message = '';
    });
  }

  void _back() {
    setState(() {
      final at = input.back();
      if (at < 0) return;
      inputMarks[at] = Mark.absent;
      message = '';
    });
  }

  void _move(int by) => setState(() => input.move(by));

  /// A swipe from right to left over the row being typed erases it.
  Widget _swipeClear(bool typing, Widget row) =>
      typing ? SwipeClear(onClear: _clearRow, child: row) : row;

  void _resetInput() {
    input.clear();
    inputMarks.fillRange(0, length, Mark.absent);
  }

  void _cycle(int i) => setState(() {
    inputMarks[i] = switch (inputMarks[i]) {
      Mark.absent => Mark.present,
      Mark.present => Mark.correct,
      Mark.correct => Mark.absent,
    };
  });

  void _add() {
    if (!input.complete) {
      Haptics.fire(Haptic.reject);
      setState(
        () => message = input.hasBlank
            ? tr.gameFillBlanks
            : tr.gameNeedTiles(length),
      );
      return;
    }
    history.add((input.word, List.of(inputMarks)));
    _resetInput();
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
    inputMarks.fillRange(0, length, Mark.absent);
    message = '';
  });

  void _clearRow() => setState(() {
    input.clearTyped();
  });

  late final _keys = TypingKeys(
    submit: _add,
    back: _back,
    clearRow: _clearRow,
    move: _move,
    type: _type,
    equations: true,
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
                            tr.reviewTypeTiles,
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
                              (box.maxWidth - gap * (length - 1)) / length,
                            );
                            // a row's tiles, one string per slot ('' empty, a
                            // blank, or a letter); only letters take a colour
                            Widget row(
                              List<String> chars,
                              List<Mark> marks, {
                              void Function(int)? tap,
                              int? cursor,
                            }) => Padding(
                              padding: const EdgeInsets.only(bottom: gap),
                              child: _swipeClear(
                                cursor != null,
                                Row(
                                  children: [
                                    for (var i = 0; i < length; i++) ...[
                                      if (i > 0) const SizedBox(width: gap),
                                      MarkTile(
                                        faceOf(chars[i]),
                                        seed: tileSeed(
                                          cursor == null ? chars.join() : '',
                                          i,
                                        ),
                                        mark:
                                            chars[i].isEmpty ||
                                                chars[i] == GuessInput.blank
                                            ? null
                                            : marks[i],
                                        size: size,
                                        cursor: i == cursor,
                                        onTap:
                                            tap != null &&
                                                chars[i].isNotEmpty &&
                                                chars[i] != GuessInput.blank
                                            ? () => tap(i)
                                            : null,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                for (final (g, m) in history)
                                  row(g.split(''), m),
                                row(
                                  input.slots,
                                  inputMarks,
                                  tap: _cycle,
                                  cursor: input.cursor,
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
                    numberPad: true,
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

  String _face(String eq) => eq.split('').map(faceOf).join();

  (List<(int, int)>, double) _split(String word) =>
      _splits.putIfAbsent(word, () {
        final groups = splitGroups(eligible, word);
        var sq = 0;
        for (final g in groups) {
          sq += g.$2 * g.$2;
        }
        return (groups, eligible.isEmpty ? 0.0 : sq / eligible.length);
      });

  Widget _result(ColorScheme c) {
    final n = eligible.length;
    final left = tries - history.length;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    if (_stopped) return const SolverGateNote();
    if (n == 0) {
      return Text(
        tr.reviewNoEquation,
        style: TextStyle(color: c.error, fontSize: 13),
      );
    }
    if (n == 1) {
      return Text(
        tr.reviewOnlyEquation(_face(eligible.first)),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      );
    }
    final line = Caption(
      '${tr.reviewEquationsFit(n)} · ${tr.reviewTriesLeft(max(left, 0))}',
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
    Widget plot;
    try {
      if (typedKnown) {
        final (groups, avg) = _split(typed);
        plot = SplitPlot(
          word: _face(typed),
          groups: groups,
          average: avg,
          length: length,
          highlight: markCode(inputMarks),
        );
      } else if (typed != null) {
        plot = Text(
          tr.reviewNotInEquations(_face(typed)),
          style: TextStyle(fontSize: captionSize, color: dim),
        );
      } else {
        final word = alts[min(altSel, alts.length - 1)].word;
        final (groups, avg) = _split(word);
        plot = SplitPlot(
          word: _face(word),
          groups: groups,
          average: avg,
          length: length,
          onUse: () => _use(word),
        );
      }
    } catch (e) {
      appLog.w('equation solver', 'could not plot: ${e.runtimeType}');
      plot = const SizedBox.shrink();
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
        constraints: const BoxConstraints(minWidth: 78, maxWidth: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? c.surfaceContainerHighest : null,
          borderRadius: border,
          border: Border.all(
            color: selected ? c.onSurface : hairlineColor(c),
            width: selected ? 1 : hairlineWidth,
          ),
        ),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _face(r.word),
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
      ),
    );
  }
}
