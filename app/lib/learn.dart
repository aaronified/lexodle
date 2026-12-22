import 'dart:math';

import 'package:flutter/material.dart';

import 'analysis_worker.dart';
import 'app_log.dart';
import 'earned_rows.dart';
import 'guess_input.dart';
import 'haptics.dart';
import 'keyboard.dart';
import 'learn_log.dart';
import 'learn_text.dart';
import 'logic.dart';
import 'main.dart';
import 'store.dart' show Achievement;
import 'swipe_clear.dart';
import 'typing_keys.dart';
import 'ui.dart';
import 'modes.dart';
import 'words.dart';

/// Learn mode: the answer is shown, and the job is to find the best guess at
/// each step. After every guess it says how good it was and what the best was,
/// and the words that still fit are listed at the bottom. It uses the settings
/// (language, letters, pool) but is not scored, has no tries and is not kept in
/// the history.
class LearnPage extends StatefulWidget {
  const LearnPage({super.key, required this.bank, this.seed});
  final WordBank bank;

  /// Fixes the words drawn, for a test; null draws at random.
  final int? seed;

  @override
  State<LearnPage> createState() => _LearnPageState();
}

class _LearnPageState extends State<LearnPage> {
  final _focus = FocusNode();
  late final _rng = Random(widget.seed);
  late final int length = appState.learnLength;
  late final List<String> _pool = widget.bank.answers(length);
  late final Set<String> _letters = widget.bank.letters(length);
  late final input = GuessInput(length);

  /// What each key has been told, from the guesses so far (the best colour).
  final keyMarks = <String, Mark>{};

  late String answer;
  late List<String> eligible;
  final guesses = <String>[];
  final marks = <List<Mark>>[];
  final feedback = <GuessReport?>[];
  String message = '';
  int _game = 0;

  // What the position before each guess looked like, so a guess can be taken
  // back: the words that fitted, and its analysis (one per position, shared by
  // the hints and the grade).
  final _befores = <List<String>>[];
  final _lands = <Future<Landscape>>[];
  final _tokens = <int>[];
  int _serial = 0;
  Future<Landscape>? _land;
  Landscape? _landNow;
  GuessReport? _bestReport;

  /// The rung of the hint ladder the position stands on (0 none, 3 the most),
  /// and how many hints this word has used in all.
  int hint = 0;
  int hintsUsed = 0;

  /// Whether this word has been put in the learn log: once, even if it is
  /// taken back and solved again.
  bool _recorded = false;

  /// The achievements this word earned, shown once it is solved.
  List<Achievement> _earned = const [];

  /// Which guesses show their explanation.
  final _open = <int>{};

  /// The mastermind has no answer: the opponent replies as one of the words
  /// still possible would, so nothing is shown or named.
  bool get _mastermind => appState.learnMode == GameMode.mastermind;

  /// In the equations mode the tiles are digits and signs, and the list is of
  /// equations.
  bool get _equations => appState.learnMode == GameMode.equations;

  /// In the mastermind a round is this many guesses at most.
  static const int _mastermindGuesses = 5;

  /// Whether the word is found or the round is over: the answer was guessed
  /// (in the mastermind, every mark green, or one word left, or the round's
  /// guesses used).
  bool get solved =>
      guesses.isNotEmpty &&
      (_mastermind
          ? marks.last.every((m) => m == Mark.correct) ||
                eligible.length <= 1 ||
                guesses.length >= _mastermindGuesses
          : guesses.last == answer);

  @override
  void initState() {
    super.initState();
    _reset();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _reset() {
    // (the mastermind has no answer: it is never set, shown or named)
    answer = _mastermind
        ? ''
        : chooseWord(
            _pool,
            widget.bank.drawWeights(length, appState.learnDraw),
            _rng,
          );
    // every word the game accepts could be the answer as far as a clue goes
    eligible = List.of(widget.bank.guessable(length));
    guesses.clear();
    marks.clear();
    feedback.clear();
    _befores.clear();
    _lands.clear();
    _tokens.clear();
    _open.clear();
    hint = 0;
    hintsUsed = 0;
    _recorded = false;
    _earned = const [];
    input.clear();
    keyMarks.clear();
    message = '';
    _game++;
    _startPosition();
  }

  Map<String, int>? get _law => widget.bank.law(length, appState.learnDraw);

  /// Starts the analysis of the position the words that fit now make: the best
  /// guesses, for the hints and for grading the next guess.
  void _startPosition() {
    _landNow = null;
    _bestReport = null;
    final game = _game;
    final words = eligible;
    final land = analyseOffThread(
      words,
      widget.bank.guessable(length),
      k: 3,
      weights: _law,
    );
    _land = land;
    land.then((l) {
      if (!mounted || game != _game || !identical(_land, land)) return;
      setState(() {
        _landNow = l;
        _bestReport = l.top.isEmpty
            ? null
            : reportBest(before: words, landscape: l, weights: _law);
      });
    }, onError: (_) {});
  }

  void _type(String ch) {
    if (solved) return;
    setState(() {
      input.type(ch, _letters);
      message = '';
    });
  }

  void _back() => setState(() {
    input.back();
    message = '';
  });

  void _submit() {
    if (solved) return;
    if (!input.complete) {
      setState(
        () => message = input.hasBlank
            ? 'fill the blanks'
            : _equations
            ? 'need $length tiles'
            : 'need $length letters',
      );
      return;
    }
    final word = input.word;
    if (!widget.bank.valid.contains(word)) {
      setState(
        () => message = _equations
            ? 'not in the equation list'
            : 'not in the word list',
      );
      return;
    }
    final List<Mark> m;
    if (_mastermind) {
      // as the game does: the marks one of the words still possible would give
      List<Mark>? reply;
      try {
        reply = mastermindReply(eligible, word, _rng);
      } catch (e) {
        appLog.w('learn', 'could not draw a reply: ${e.runtimeType}');
      }
      m = reply ?? evaluate(word, word);
    } else {
      m = evaluate(answer, word);
    }
    final before = eligible;
    final after = filterEligible(before, word, m);
    final index = guesses.length;
    final land = _land!;
    final token = ++_serial;
    setState(() {
      guesses.add(word);
      marks.add(m);
      for (var i = 0; i < word.length; i++) {
        final old = keyMarks[word[i]];
        if (old == null || m[i].index < old.index) keyMarks[word[i]] = m[i];
      }
      feedback.add(null);
      _befores.add(before);
      _lands.add(land);
      _tokens.add(token);
      eligible = after;
      hint = 0;
      _open.clear();
      input.next();
      message = '';
      if (solved) {
        _land = null;
        _landNow = null;
        _bestReport = null;
      } else {
        _startPosition();
      }
    });
    _grade(index, token, before, word, after, land);
  }

  Future<void> _grade(
    int index,
    int token,
    List<String> before,
    String word,
    List<String> after,
    Future<Landscape> land,
  ) async {
    final Landscape l;
    try {
      l = await land;
    } catch (_) {
      return;
    }
    if (!mounted || index >= _tokens.length || _tokens[index] != token) return;
    final report = reportGuess(
      before: before,
      guess: word,
      after: after,
      landscape: l,
      weights: _law,
      earlier: guesses.sublist(0, index),
      earlierMarks: marks.sublist(0, index),
    );
    setState(() {
      feedback[index] = report;
      _open.add(index);
    });
    _record();
  }

  /// Puts the word in the learn log once it is solved and every guess of it has
  /// been graded (the last grade can come after the solve).
  void _record() {
    if (_recorded || !solved || feedback.any((f) => f == null)) return;
    _recorded = true;
    final reports = [for (final f in feedback) f!];
    final earned = appState.recordLearn(
      LearnEvent(
        kind: LearnKind.free,
        language: widget.bank.language.code,
        length: length,
        date: DateTime.now().toIso8601String().substring(0, 10),
        questions: reports.length,
        right: reports.where((r) => r.asGoodAsAny).length,
        avgSkill: reports.fold(0.0, (s, r) => s + r.skill) / reports.length,
        hints: hintsUsed,
        mode: appState.learnMode,
      ),
    );
    if (earned.isNotEmpty) setState(() => _earned = earned);
  }

  /// Takes the last guess back, with the position it was made in.
  void _undo() {
    if (guesses.isEmpty) return;
    setState(() {
      guesses.removeLast();
      marks.removeLast();
      feedback.removeLast();
      _tokens.removeLast();
      eligible = _befores.removeLast();
      final land = _lands.removeLast();
      _open.clear();
      hint = 0;
      input.clear();
      message = '';
      _landNow = null;
      _bestReport = null;
      _land = land;
      land.then((l) {
        if (!mounted || !identical(_land, land)) return;
        setState(() {
          _landNow = l;
          _bestReport = l.top.isEmpty
              ? null
              : reportBest(before: eligible, landscape: l, weights: _law);
        });
      }, onError: (_) {});
    });
  }

  /// The next rung of the hint ladder: the first letter, the word, then why.
  void _hint() {
    if (solved || hint >= 3) return;
    setState(() {
      hint++;
      hintsUsed++;
    });
  }

  void _use(String word) => setState(() {
    if (!solved) input.setWord(word);
    message = '';
  });

  /// Moves the cursor of the row being typed (a drag along the space key).
  void _move(int by) => setState(() => input.move(by));

  void _clearRow() {
    if (solved) return;
    setState(() {
      if (input.clearTyped()) {
        message = '';
        Haptics.fire(Haptic.erase);
      }
    });
  }

  void _select(int i) {
    if (solved) return;
    // a second tap on a tile locks its letter, or lets it go
    setState(() {
      if (input.tap(i)) Haptics.lockToggled(locked: input.isLocked(i));
    });
  }

  void _toggleLockAtCursor() {
    if (solved) return;
    setState(() => input.toggleLock(input.cursor));
    Haptics.lockToggled(locked: input.isLocked(input.cursor));
  }

  /// A double tap on the guesses locks every green found so far.
  void _lockGreens() {
    if (solved) return;
    final greens = <(int, String)>[
      for (var r = 0; r < marks.length; r++)
        for (var i = 0; i < length; i++)
          if (marks[r][i] == Mark.correct) (i, guesses[r][i]),
    ];
    setState(() => input.lockAll(greens));
    Haptics.fire(Haptic.lock);
    showToast(
      context,
      greens.isEmpty
          ? 'no letters in place to lock'
          : 'locked the letters in place',
    );
  }

  late final _keys = TypingKeys(
    submit: _submit,
    back: _back,
    clearRow: _clearRow,
    move: _move,
    type: _type,
    toggleLock: _toggleLockAtCursor,
    equations: appState.learnMode == GameMode.equations,
  );

  KeyEventResult _onKey(FocusNode _, KeyEvent e) => _keys.handle(e);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lang = widget.bank.language.name.toLowerCase();
    final dim = TextStyle(
      fontSize: captionSize,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: AppBar(
          title: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FlagBadge(widget.bank.language.flag, size: 16),
              const SizedBox(width: 8),
              // the graduation hat: this is learn
              TablerIcon(
                'school',
                size: headerIconSize,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'learn · $lang · $length',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, letterSpacing: 1.5),
                ),
              ),
            ],
          ),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(19, 4, 19, 12),
                      children: [
                        Caption(
                          _mastermind
                              ? 'the opponent has no word yet. find the guess '
                                    'that splits the words that fit best'
                              : 'you know the answer. find the guess that cuts '
                                    'the ${thingOf(appState.learnMode)} that fit down the most',
                        ),
                        const SizedBox(height: 10),
                        if (!_mastermind)
                          Text(
                            'the answer: $answer',
                            key: const ValueKey('learn-answer'),
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              color: c.primary,
                            ),
                          ),
                        const SizedBox(height: 14),
                        LayoutBuilder(
                          builder: (context, box) {
                            const gap = 6.0;
                            final size = min(
                              44.0,
                              (box.maxWidth - gap * (length - 1)) / length,
                            );
                            Widget row(
                              List<String> chars,
                              List<Mark>? ms, {
                              bool typing = false,
                            }) {
                              final tiles = Row(
                                children: [
                                  for (var i = 0; i < length; i++) ...[
                                    if (i > 0) const SizedBox(width: gap),
                                    MarkTile(
                                      chars[i],
                                      mark: ms == null || chars[i].isEmpty
                                          ? null
                                          : ms[i],
                                      size: size,
                                      cursor: typing && i == input.cursor,
                                      locked: typing && input.isLocked(i),
                                      onTap: typing ? () => _select(i) : null,
                                    ),
                                  ],
                                ],
                              );
                              return Padding(
                                padding: const EdgeInsets.only(bottom: 4),
                                child: typing
                                    ? SwipeClear(
                                        onClear: _clearRow,
                                        child: tiles,
                                      )
                                    : tiles,
                              );
                            }

                            Widget submitted(int g) => Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                row(guesses[g].split(''), marks[g]),
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: _feedback(g, dim),
                                ),
                              ],
                            );
                            return Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // the submitted guesses, gaps included, are one
                                // place to double tap for the greens
                                if (!solved && guesses.isNotEmpty)
                                  GestureDetector(
                                    key: const ValueKey('greens-area'),
                                    behavior: HitTestBehavior.opaque,
                                    onDoubleTap: _lockGreens,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (var g = 0; g < guesses.length; g++)
                                          submitted(g),
                                      ],
                                    ),
                                  )
                                else
                                  for (var g = 0; g < guesses.length; g++)
                                    submitted(g),
                                if (!solved)
                                  row(input.slots, null, typing: true),
                              ],
                            );
                          },
                        ),
                        if (message.isNotEmpty)
                          Text(message, style: TextStyle(color: c.error)),
                        if (!solved || guesses.isNotEmpty) _tools(c, dim),
                        if (solved) ...[
                          const SizedBox(height: 8),
                          Text(
                            _mastermind
                                ? 'done in ${guesses.length}'
                                : 'solved in ${guesses.length}',
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (_earned.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            EarnedRows(_earned),
                          ],
                          const SizedBox(height: 8),
                          FilledButton(
                            key: const ValueKey('learn-next'),
                            onPressed: () => setState(_reset),
                            child: Text(
                              _equations ? 'another equation' : 'another word',
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        const Divider(),
                        const SizedBox(height: 12),
                        _words(c, dim),
                      ],
                    ),
                  ),
                  LetterKeyboard(
                    letters: _letters,
                    numberPad: appState.learnMode == GameMode.equations,
                    marks: keyMarks,
                    onLetter: _type,
                    onBlank: () => _type(GuessInput.blank),
                    onCursor: _move,
                    onEnter: _submit,
                    onBack: _back,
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

  /// The line under a guess: its skill and the best guesses; tap it to see
  /// why (how the guess and the best one split the words that fitted).
  Widget _feedback(int g, TextStyle dim) {
    final f = feedback[g];
    if (f == null) {
      return metricLine(
        context,
        'working out how it did…',
        'skill',
        key: ValueKey('learn-feedback-$g'),
        style: dim,
      );
    }
    final open = _open.contains(g);
    return InkWell(
      key: ValueKey('learn-feedback-tap-$g'),
      onTap: () => setState(() => open ? _open.remove(g) : _open.add(g)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          metricLine(
            context,
            learnVerdict(f),
            'skill',
            key: ValueKey('learn-feedback-$g'),
            style: dim,
          ),
          if (open)
            Padding(
              key: ValueKey('learn-why-$g'),
              padding: const EdgeInsets.only(top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in learnWhy(f))
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(line, style: dim),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// The hint and undo buttons, and the hint when one is asked for.
  Widget _tools(ColorScheme c, TextStyle dim) {
    final best = _landNow?.top.map((r) => r.word).toList() ?? const <String>[];
    final text = hint == 0
        ? ''
        : _landNow == null
        ? 'working out the best guess…'
        : learnHint(hint, best, _bestReport);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (!solved)
              TextButton(
                key: const ValueKey('learn-hint'),
                onPressed: hint >= 3 ? null : _hint,
                child: Text(hint == 0 ? 'hint' : 'more'),
              ),
            if (guesses.isNotEmpty)
              TextButton(
                key: const ValueKey('learn-undo'),
                onPressed: _undo,
                child: const Text('undo'),
              ),
          ],
        ),
        if (text.isNotEmpty && !solved)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: InkWell(
              onTap: best.isEmpty || hint < 2 ? null : () => _use(best.first),
              child: Text(
                text,
                key: const ValueKey('learn-hint-text'),
                style: TextStyle(color: c.primary),
              ),
            ),
          ),
      ],
    );
  }

  /// The words that still fit, at the bottom: tap one to use it.
  Widget _words(ColorScheme c, TextStyle dim) {
    final n = eligible.length;
    return Column(
      key: const ValueKey('learn-words'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Caption(
          '$n ${thingOf(appState.learnMode, plural: n != 1)} ${n == 1 ? 'fits' : 'fit'} the clues so far',
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (final w in eligible.take(120))
              InkWell(
                onTap: () => _use(w),
                child: Text(
                  w,
                  style: !_mastermind && w == answer && solved
                      ? TextStyle(color: c.primary, fontWeight: FontWeight.bold)
                      : null,
                ),
              ),
          ],
        ),
        if (n > 120) ...[
          const SizedBox(height: 6),
          Text('the 120 most common of them', style: dim),
        ],
      ],
    );
  }
}
