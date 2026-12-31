import 'dart:math';

import 'package:flutter/material.dart';

import '../app_log.dart';
import '../blitz.dart';
import '../blitz_page.dart';
import '../game_header.dart';
import '../game_timer.dart';
import '../l10n/tr.dart';
import '../liar.dart';
import '../liar_page.dart';
import '../logic.dart' show Mark;
import '../modes.dart';
import '../row_game.dart';
import '../ui.dart';
import '../words.dart';
import 'first_game_engine.dart';
import 'mode_lesson_page.dart' show LessonBank, loadLessonBank;

/// The lessons of liar and blitz: a short game on the mode's own board, with a
/// quiet line that explains it as it goes. Nothing of it is saved.

/// Loads the words of a lesson, then shows what [builder] makes of them.
class RowLesson extends StatefulWidget {
  const RowLesson({
    super.key,
    required this.mode,
    required this.onClose,
    required this.builder,
  });
  final GameMode mode;
  final VoidCallback onClose;
  final Widget Function(LessonBank bank) builder;

  @override
  State<RowLesson> createState() => _RowLessonState();
}

class _RowLessonState extends State<RowLesson> {
  late final Future<LessonBank> _bank = loadLessonBank(widget.mode);

  @override
  Widget build(BuildContext context) => FutureBuilder<LessonBank>(
    future: _bank,
    builder: (context, snap) {
      if (snap.data case final bank?) return widget.builder(bank);
      if (snap.hasError) {
        appLog.w('lesson', 'no words: ${snap.error.runtimeType}');
      }
      return Scaffold(
        appBar: _bar(context, widget.mode, null, widget.onClose),
        body: Center(
          child: snap.hasError ? Caption(tr.firstrunWordsNotLoaded) : null,
        ),
      );
    },
  );
}

AppBar _bar(
  BuildContext context,
  GameMode mode,
  Language? language,
  VoidCallback onClose,
) => AppBar(
  centerTitle: true,
  automaticallyImplyLeading: false,
  title: language == null
      ? Text(tr.firstrunLesson, key: const ValueKey('game-title'))
      : gameTitle(
          context,
          language: language,
          mode: mode,
          text: tr.firstrunLesson,
        ),
  actions: [
    IconButton(
      key: const ValueKey('lesson-close'),
      tooltip: tr.firstrunClose,
      onPressed: onClose,
      icon: const Icon(Icons.close),
    ),
  ],
);

/// The line of the lesson, and once it is over the button that ends it.
class _Coach extends StatelessWidget {
  const _Coach(this.line, {this.bad = false, this.onDone});
  final String line;
  final bool bad;
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ConstrainedBox(
      // long lines on a small phone scroll, the board and keys keep room
      constraints: BoxConstraints(
        minHeight: 64,
        maxHeight: MediaQuery.sizeOf(context).height * .3,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          children: [
            Semantics(
              container: true,
              liveRegion: true,
              child: Text(
                line,
                key: const ValueKey('coach'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  color: bad
                      ? c.error
                      : c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
            ),
            if (onDone case final done?)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: FilledButton(
                  key: const ValueKey('lesson-got-it'),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(160, 44),
                  ),
                  onPressed: done,
                  child: Text(tr.firstrunGotIt),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The lesson of liar: spotting the lie of a row and marking it. Unlike a game
/// it says at once whether the tile marked is the one that lied. [onTaught]
/// when it was played through, [onClose] when it was left.
class LiarLessonPage extends StatelessWidget {
  const LiarLessonPage({
    super.key,
    required this.onTaught,
    required this.onClose,
  });
  final VoidCallback onTaught, onClose;

  @override
  Widget build(BuildContext context) => RowLesson(
    mode: GameMode.liar,
    onClose: onClose,
    builder: (bank) =>
        _LiarLesson(lesson: bank, onTaught: onTaught, onClose: onClose),
  );
}

class _LiarLesson extends StatefulWidget {
  const _LiarLesson({
    required this.lesson,
    required this.onTaught,
    required this.onClose,
  });
  final LessonBank lesson;
  final VoidCallback onTaught, onClose;

  @override
  State<_LiarLesson> createState() => _LiarLessonState();
}

class _LiarLessonState extends State<_LiarLesson>
    with TickerProviderStateMixin, RowGame {
  @override
  WordBank get bank => widget.lesson.bank;
  @override
  int get length => 5;
  @override
  bool get canType => !_over;
  @override
  Iterable<String> get spentWords => [for (final r in _rows) r.guess];

  /// Chosen at the first guess, so that its row has something to tell.
  String _answer = '';
  @override
  String get hiddenWord => _answer;

  final _rows = <LiarRow>[];
  final _marks = <LiarTile?>[];

  /// The row last tapped, which the line speaks of; null after a new guess.
  int? _tapped;

  bool get _over => _rows.isNotEmpty && _rows.last.won;

  @override
  void playWord(String word) {
    setState(() {
      if (_answer.isEmpty) {
        _answer = widget.lesson.engine.pick(word, Shape.classic);
      }
      _tapped = null;
      startFlip(_rows.length, done: () {});
      _rows.add(LiarRow.of(_answer, word, plain: bank.language.code == 'en'));
      _marks.add(null);
      _over ? input.clear() : input.next();
    });
  }

  void _tapTile(int r, int i) => setState(() {
    message = null;
    _marks[r] = tapLie(_marks[r], i, _rows[r].shown[i]);
    _tapped = _marks[r] == null ? null : r;
  });

  String get _line {
    if (_over) return tr.liarLessonDone;
    if (_rows.isEmpty) return tr.liarLessonStart;
    if (liarRed(_rows, _marks).isNotEmpty) return tr.liarLessonRed;
    if (_tapped case final r?) {
      final row = _rows[r], mark = _marks[r]!;
      return row.caught(mark)
          ? tr.liarLessonRight
          : mark.at == row.lie?.at
          ? tr.liarLessonColour
          : tr.liarLessonWrong;
    }
    if (liarKeys(_rows, _marks).split.isNotEmpty) return tr.liarLessonSplit;
    return _rows.length == 1 && _marks.first == null
        ? tr.liarLessonTap
        : tr.liarLessonCompare;
  }

  @override
  Widget build(BuildContext context) {
    final told = _over && !flip.running;
    // (the keys wait for the row that is turning)
    final keys = liarKeys(
      flip.running ? _rows.sublist(0, _rows.length - 1) : _rows,
      _marks,
    );
    return rowPage(
      bar: _bar(context, GameMode.liar, bank.language, widget.onClose),
      board: LiarBoard(
        game: this,
        rows: _rows,
        marks: _marks,
        told: told,
        seedOf: 'lesson',
        onTap: _over ? null : _tapTile,
        foot: 0,
      ),
      floating: null,
      keyboard: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _Coach(
            message?.call() ?? _line,
            bad: message != null,
            onDone: _over ? widget.onTaught : null,
          ),
          if (!_over) rowKeyboard(marks: keys.marks, splits: keys.split),
        ],
      ),
      panel: null,
    );
  }
}

/// The lesson of blitz: the clock, what adds to it, and the chain, over three
/// words. Its clock never runs out. [onTaught] when it was played through,
/// [onClose] when it was left.
class BlitzLessonPage extends StatelessWidget {
  const BlitzLessonPage({
    super.key,
    required this.onTaught,
    required this.onClose,
  });
  final VoidCallback onTaught, onClose;

  @override
  Widget build(BuildContext context) => RowLesson(
    mode: GameMode.blitz,
    onClose: onClose,
    builder: (bank) =>
        _BlitzLesson(lesson: bank, onTaught: onTaught, onClose: onClose),
  );
}

class _BlitzLesson extends StatefulWidget {
  const _BlitzLesson({
    required this.lesson,
    required this.onTaught,
    required this.onClose,
  });
  final LessonBank lesson;
  final VoidCallback onTaught, onClose;

  @override
  State<_BlitzLesson> createState() => _BlitzLessonState();
}

class _BlitzLessonState extends State<_BlitzLesson>
    with TickerProviderStateMixin, RowGame {
  /// The words the lesson goes through.
  static const _count = 2;

  @override
  WordBank get bank => widget.lesson.bank;
  @override
  int get length => 5;
  @override
  bool get canType => !_over;

  /// The first word is chosen at the first guess, so that it has something to
  /// show; the run is empty until then.
  BlitzRun? _run;
  @override
  String get hiddenWord => _run?.word ?? '';
  @override
  Iterable<String> get spentWords => [
    for (final (w, _) in _run?.rows ?? const <(String, List<Mark>)>[]) w,
  ];

  final _random = Random();
  final _timer = GameTimer();
  String Function() _said = () => tr.blitzLessonStart;
  int _gain = 0;

  bool get _over => (_run?.done.length ?? 0) >= _count;

  @override
  void dispose() {
    _timer.dispose();
    super.dispose();
  }

  @override
  void onTyped() => _timer.start();

  late final _words = BlitzChain(
    bank.answers(length),
    bank.drawWeights(length, Draw.sigmoid),
    plain: bank.language.code == 'en',
  );

  String _next(List<String> before, String guess) => before.isEmpty
      ? FirstGameEngine.shapePick(
          guess,
          widget.lesson.engine.pool.where(_words.goesOn).toList(),
          Shape.classic,
          const [],
        )
      : _words.next(before, (under) => (_random.nextDouble() * under).floor());

  @override
  void playWord(String word) {
    setState(() {
      final run = _run ??= BlitzRun(
        (before) => _next(before, word),
        plain: bank.language.code == 'en',
      );
      _timer.pause();
      final step = run.play(word);
      startFlip(run.rows.length - 1, done: () => _turned(step));
      input.next();
    });
  }

  void _turned(BlitzStep step) {
    if (!mounted) return;
    final run = _run!;
    setState(() {
      _gain = step.gain;
      final gain = step.gain, word = run.word;
      if (step.over) {
        run.advance();
        rowKeys.clear();
        input.clear();
        _said = _over
            ? () => tr.blitzLessonDone
            : step.solved
            ? () => tr.blitzLessonSolved(gain, word)
            : () => tr.blitzLessonMissed(word);
      } else {
        _said = gain == 0
            ? () => tr.blitzLessonNothing
            : () => tr.blitzLessonNew(gain);
      }
    });
    if (!_over) _timer.resume();
  }

  @override
  Widget build(BuildContext context) {
    final run = _run ?? BlitzRun((_) => '');
    return rowPage(
      bar: _bar(context, GameMode.blitz, bank.language, widget.onClose),
      board: BlitzBoard(game: this, run: run, typing: !_over, foot: 0),
      floating: null,
      keyboard: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: BlitzPills(
              timer: _timer,
              // (it never runs out here)
              limit: Duration(
                seconds: max(
                  blitzSeconds + run.gained,
                  _timer.elapsedMs ~/ 1000 + 20,
                ),
              ),
              gain: _gain,
              solved: run.solved,
            ),
          ),
          _Coach(
            message?.call() ?? _said(),
            bad: message != null,
            onDone: _over ? widget.onTaught : null,
          ),
          if (!_over) rowKeyboard(marks: blitzKeys(run, letters)),
        ],
      ),
      panel: null,
    );
  }
}
