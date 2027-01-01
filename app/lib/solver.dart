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
import 'modes.dart';
import 'solver_chip.dart';
import 'solver_gate.dart';
import 'split_plot.dart';
import 'swipe_clear.dart';
import 'typing_keys.dart';
import 'ui.dart';
import 'words.dart';

/// A solver page: [bank] holds what can be guessed; [inPlay] holds the guesses
/// of the games in progress: a row that is one of them stops the solver (see
/// [SolverGate]).
abstract class _SolverWidget extends StatefulWidget {
  const _SolverWidget({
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
}

/// Helps with a game played elsewhere: enter each guess and tap its tiles to
/// match the colours the game showed, and it narrows the words still possible
/// and recommends the best next guess. Ported from the original solver_gui.py,
/// with the recommendation scored by expected words left (the skill measure)
/// over a wider candidate list. [inPlay] holds the guesses of the games in
/// progress: a row that is one of them stops the solver (see [SolverGate]).
/// The [mode] (its draw), [length] and [tries] default to the settings.
class SolverPage extends _SolverWidget {
  const SolverPage({
    super.key,
    required super.bank,
    super.inPlay,
    this.mode,
    super.length,
    super.tries,
  });
  final GameMode? mode;

  @override
  State<SolverPage> createState() => _SolverPageState();
}

/// Helps with an equations game played elsewhere: enter each guess equation and
/// tap its tiles to match the colours the game showed, and it narrows the
/// equations still possible and recommends the best next guess, scored by the
/// equations expected to be left. [bank] is the equations bank (see
/// [Equations.load]); [inPlay] holds the guesses of the games in progress: a
/// row that is one of them stops the solver (see [SolverGate]).
class EquationSolverPage extends _SolverWidget {
  const EquationSolverPage({
    super.key,
    required super.bank,
    super.inPlay,
    super.length,
    super.tries,
  });

  @override
  State<EquationSolverPage> createState() => _EquationSolverPageState();
}

class _SolverPageState extends _SolverState<SolverPage> {
  late final Draw _draw = appState.drawOf(widget.mode ?? appState.mode);

  @override
  int get _defaultLength => appState.length;
  @override
  int get _defaultTries => appState.tries;

  @override
  Future<(Recommendation?, List<Recommendation>)> _recommend(
    List<String> left,
    Set<String> candidates,
  ) async {
    final weights = widget.bank.law(length, _draw);
    // the tries left shape the advice: with two, the guess most likely to
    // solve it in time; with one, only a word that fits
    final r = await recommendWithin(
      left,
      candidates,
      max(tries - history.length, 1),
      weights: weights,
    );
    final more = left.length > 1
        ? await recommendTop(left, candidates, k: 5, weights: weights)
        : const <Recommendation>[];
    return (r, more);
  }

  @override
  void _recommendFailed(Object e) =>
      appLog.w('solver', 'solve failed ${e.runtimeType}');

  @override
  (List<(int, int)>, double) _splitOf(String word) {
    final average = eligible.isEmpty
        ? 0.0
        : expectedPool(eligible, word, weights: widget.bank.law(length, _draw));
    return (splitGroups(eligible, word), average);
  }

  @override
  String get _needTiles => tr.gameNeedLetters(length);
  @override
  String get _noneFits => tr.reviewNoWordColours;
  @override
  String _onlyOne(String guess) => tr.reviewOnlyWord(guess);
  @override
  String _fit(int n) => tr.reviewWordsFit(n);
  @override
  String _notIn(String guess) => tr.reviewNotInWords(guess);
}

class _EquationSolverPageState extends _SolverState<EquationSolverPage> {
  @override
  int get _defaultLength => appState.eqLength;
  @override
  int get _defaultTries => appState.eqTries;
  @override
  bool get _equations => true;
  @override
  String get _guard => 'equation solver';

  @override
  Future<(Recommendation?, List<Recommendation>)> _recommend(
    List<String> left,
    Set<String> candidates,
  ) async {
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
    return (r, more);
  }

  @override
  void _recommendFailed(Object e) =>
      appLog.w('equation solver', 'could not recommend: ${e.runtimeType}');

  @override
  (List<(int, int)>, double) _splitOf(String word) {
    final groups = splitGroups(eligible, word);
    var sq = 0;
    for (final g in groups) {
      sq += g.$2 * g.$2;
    }
    return (groups, eligible.isEmpty ? 0.0 : sq / eligible.length);
  }

  @override
  String _face(String guess) => guess.split('').map(faceOf).join();
  @override
  String _tileFace(String ch) => faceOf(ch);

  @override
  String get _needTiles => tr.gameNeedTiles(length);
  @override
  String get _noneFits => tr.reviewNoEquation;
  @override
  String _onlyOne(String guess) => tr.reviewOnlyEquation(_face(guess));
  @override
  String _fit(int n) => tr.reviewEquationsFit(n);
  @override
  String _notIn(String guess) => tr.reviewNotInEquations(_face(guess));

  @override
  BoxConstraints get _chipRoom =>
      const BoxConstraints(minWidth: 78, maxWidth: 140);
  @override
  Widget Function(Widget words) get _chipFit =>
      (words) => FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: words,
      );
}

/// The state of a solver page: the rows entered, the row being typed, what
/// still fits and the advice. A page of words and one of equations differ in
/// what they are scored by and in their words, which each says for itself.
abstract class _SolverState<W extends _SolverWidget> extends State<W> {
  /// The length and the tries of the settings.
  int get _defaultLength;
  int get _defaultTries;

  /// Whether the rows are equations: their keys, and their keyboard.
  bool get _equations => false;

  /// What the log calls the page, when something that can fail is guarded
  /// (it then degrades and logs); null when it is not.
  String? get _guard => null;

  /// The best next guess among [candidates] with [left] still fitting, and
  /// the best few.
  Future<(Recommendation?, List<Recommendation>)> _recommend(
    List<String> left,
    Set<String> candidates,
  );
  void _recommendFailed(Object e);

  /// The split of [eligible] by [word], and how many are left on average.
  (List<(int, int)>, double) _splitOf(String word);

  /// A guess as it is shown, and a character of it on a tile.
  String _face(String guess) => guess;
  String _tileFace(String ch) => ch;

  String get _needTiles;
  String get _noneFits;
  String _onlyOne(String guess);
  String _fit(int n);
  String _notIn(String guess);

  /// The room a chip of a next guess takes, and its words in it.
  BoxConstraints get _chipRoom => const BoxConstraints(minWidth: 78);
  Widget Function(Widget words)? get _chipFit => null;

  final _focus = FocusNode();
  late final int length = widget.length ?? _defaultLength;
  late final int tries = widget.tries ?? _defaultTries;
  // What the answer can be: every word (or equation) of the length.
  // Guesses are scored over every one the game accepts too (see _solve).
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
  // each guess's split of what fits, kept while the history stays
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
      final guard = _guard;
      if (guard == null) rethrow;
      appLog.w(guard, 'could not narrow: ${e.runtimeType}');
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
      final (r, more) = await _recommend(left, candidates);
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
      _recommendFailed(e);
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
      setState(() => message = input.hasBlank ? tr.gameFillBlanks : _needTiles);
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
    equations: _equations,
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
                                        _tileFace(chars[i]),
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
                    numberPad: _equations,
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

  (List<(int, int)>, double) _split(String word) =>
      _splits.putIfAbsent(word, () => _splitOf(word));

  Widget _result(ColorScheme c) {
    final n = eligible.length;
    final left = tries - history.length;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    if (_stopped) return const SolverGateNote();
    if (n == 0) {
      return Text(_noneFits, style: TextStyle(color: c.error, fontSize: 13));
    }
    if (n == 1) {
      return Text(
        _onlyOne(eligible.first),
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
      );
    }
    final line = Caption('${_fit(n)} · ${tr.reviewTriesLeft(max(left, 0))}');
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
          _notIn(typed),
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
      final guard = _guard;
      if (guard == null) rethrow;
      appLog.w(guard, 'could not plot: ${e.runtimeType}');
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
  }) => solverChip(
    c,
    word: r.word,
    label: _face(r.word),
    note: tr.reviewValueLeft(r.expected.toStringAsFixed(1)),
    selected: selected,
    onTap: () => setState(() => altSel = i),
    room: _chipRoom,
    fit: _chipFit,
  );
}
