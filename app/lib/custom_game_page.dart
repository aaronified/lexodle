import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'app_log.dart';
import 'blitz.dart';
import 'blitz_page.dart' show BlitzPills;
import 'celebration.dart';
import 'custom_game.dart';
import 'custom_mode.dart';
import 'custom_words.dart';
import 'end_summary.dart';
import 'end_word_row.dart';
import 'equations.dart' show faceOf;
import 'game_header.dart';
import 'game_timer.dart';
import 'gesture_tips.dart';
import 'given_rows.dart';
import 'haptics.dart';
import 'hearts.dart';
import 'key_why.dart';
import 'l10n/tr.dart';
import 'lex_widgets.dart' show TimerPill;
import 'liar.dart';
import 'liar_mark.dart';
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'pinch_squish.dart';
import 'players_ui.dart' show LiveStrip, VersusLine;
import 'resizable_panel.dart';
import 'row_game.dart';
import 'screen_awake.dart';
import 'share_link.dart' show colourCode;
import 'sounds.dart';
import 'spoken.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart';
import 'versus_game.dart';
import 'versus_table.dart';
import 'words.dart';

/// A game of a custom mode, alone or in a duel. It is not scored: it is in no
/// statistics, streak, history or achievement, and has no hints.
class CustomGamePage extends StatefulWidget {
  const CustomGamePage({
    super.key,
    required this.words,
    required this.mode,
    this.puzzle,
    this.slot,
    this.versus,
    this.replay = const [],
    this.over = false,
    this.bare = false,
    this.random,
    this.clock,
  });

  final CustomWords words;
  final CustomMode mode;

  /// What to play, when it is given (a duel); null to draw one.
  final CustomPuzzle? puzzle;

  /// Which of the saved modes it is, to be kept under while it is played.
  final int? slot;

  /// The duel this game is, which is told how it went.
  final VersusGame? versus;

  /// The guesses of a game that ended, which opens as it was then.
  final List<String> replay;

  /// It ended, with the guesses of [replay]: none when they were not kept.
  final bool over;

  /// Only the boards: another player's, in the place of yours at the end of a
  /// duel.
  final bool bare;
  final Random? random;
  final Duration Function()? clock;

  @override
  State<CustomGamePage> createState() => _CustomGamePageState();
}

class _CustomGamePageState extends State<CustomGamePage>
    with TickerProviderStateMixin, RowGame, WidgetsBindingObserver {
  @override
  WordBank get bank => widget.words.bank;
  CustomMode get mode => widget.mode;
  @override
  late final int length = mode.length;

  late CustomGame _game;
  bool get _over => _game.over;

  bool get _blind => mode.has(CustomRule.blind);
  bool get _liar => mode.has(CustomRule.liar);
  bool get _lockdown => mode.has(CustomRule.lockdown);

  @override
  String get hiddenWord => _game.puzzle.answers.firstOrNull ?? '';
  // (a word that dodges is none yet)
  @override
  Iterable<String> get hiddenWords => mode.has(CustomRule.dodge)
      ? const []
      : [for (final b in _game.boards) b.word];
  @override
  bool get canType => !_over && !_covered && !widget.bare;
  @override
  Iterable<String> get spentWords => _game.spent;

  /// The colours the player gave the tiles of a row, by its board and place: in
  /// a blind game any of them, in a liar the one tile taken for the lie.
  final _notes = <int, List<Mark?>>{};
  final _lies = <int, LiarTile?>{};

  /// The board is covered: a run's clock is stopped, and so is its board.
  bool _covered = false;

  /// A word of a run is over: its row is on show before the next one comes.
  Timer? _next;

  /// The clock rings when it has run out.
  Timer? _alarm;
  bool _timeUp = false;

  /// What the line over the keys of a run says of the last guess, and what it
  /// added.
  String Function() _note = () => tr.blitzClockStarts;
  int _gain = 0;

  /// What the keys showed before the row that is turning.
  _Keys? _keysBefore;

  late final GameTimer _timer = GameTimer(
    elapsedMs: _saveKey == null ? 0 : appState.savedElapsedMs(_saveKey!),
    now: widget.clock,
    // (a live duel runs on for both, whatever happens here)
    played: (widget.versus?.live ?? false) && !widget.over
        ? widget.versus!.played
        : null,
  );

  /// The time there is; null for no limit.
  Duration? get _limit {
    if (mode.run) return Duration(seconds: blitzSeconds + _game.gained);
    final own = mode.has(CustomRule.limit)
        ? Duration(seconds: mode.seconds)
        : null;
    if (!(widget.versus?.live ?? false)) return own;
    return own == null || own > liveTime ? liveTime : own;
  }

  int get _left => (_limit?.inMilliseconds ?? 0) - _timer.elapsedMs;

  late final _end = GameEnd(
    vsync: this,
    context: () => context,
    onChange: () {
      if (mounted) setState(() {});
    },
  );

  @override
  void initState() {
    super.initState();
    _start(widget.puzzle);
    if (widget.over || widget.bare) {
      _game
        ..replay(widget.replay)
        ..stop();
    } else {
      _resume();
    }
    _timer.addListener(_tick);
    WidgetsBinding.instance.addObserver(this);
    if (_over) {
      _timer.stop();
      return;
    }
    ScreenAwake.poke();
    if (_timer.elapsedMs > 0 && _limit != null) {
      if (_left <= 0) {
        // left as the clock ran out: it is over
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_over) _runOut();
        });
      } else if (mode.run) {
        _covered = true;
      }
    }
  }

  @override
  void dispose() {
    // (the clock too: leaving is no way to have the time back)
    if (!_over && _timer.elapsedMs > 0) saveGame();
    WidgetsBinding.instance.removeObserver(this);
    _next?.cancel();
    _alarm?.cancel();
    _timer.removeListener(_tick);
    _timer.dispose();
    if (!widget.bare) ScreenAwake.release();
    _end.dispose();
    _table?.dispose();
    super.dispose();
  }

  void _start(CustomPuzzle? puzzle) {
    final random = widget.random ?? Random();
    _game = CustomGame(
      // (the page is opened only for a mode with enough words)
      puzzle ?? CustomPuzzle.draw(mode, widget.words, random)!,
      pool:
          mode.has(CustomRule.dodge) ||
              (mode.run && mode.has(CustomRule.rescue))
          ? widget.words.answers(length, Draw.equal).words
          : const [],
      plain: bank.language.code == 'en',
    );
    _end.reset();
    _next?.cancel();
    _next = null;
    _notes.clear();
    _lies.clear();
    rowKeys.clear();
    _covered = _timeUp = false;
    _gain = 0;
    _note = () => tr.blitzClockStarts;
    _keysBefore = null;
    message = null;
    input.clear();
  }

  void _again() {
    _timer.reset();
    setState(() => _start(null));
    if (boardScroll.hasClients) boardScroll.jumpTo(0);
  }

  // --- the clock ---

  /// Starts the clock, or lets it go on after a guess.
  void _go() {
    if (_over || _covered || _next != null) return;
    _timer.start();
    _setAlarm();
  }

  void _setAlarm() {
    _alarm?.cancel();
    if (_timer.running && _limit != null) {
      _alarm = Timer(Duration(milliseconds: max(1, _left)), _tick);
    }
  }

  void _stopClock() {
    _alarm?.cancel();
    _timer.pause();
  }

  void _tick() {
    if (!mounted || _over || !_timer.running || _limit == null) return;
    if (_left <= 0) {
      _runOut();
    } else if (!(_alarm?.isActive ?? false)) {
      _setAlarm();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // a run stops with the app out of sight, and its board is covered: it goes
    // on when the player says so
    if (!mode.run || _over || _timer.elapsedMs == 0) return;
    if (state == AppLifecycleState.detached) return;
    _stopClock();
    if (!_covered) {
      setState(() => _covered = true);
      saveGame();
    }
  }

  void _uncover() {
    setState(() => _covered = false);
    ScreenAwake.poke();
    focus.requestFocus();
    if (!flip.running) _go();
  }

  void _runOut() {
    _next?.cancel();
    _next = null;
    setState(() {
      _game.stop();
      _timeUp = true;
      _covered = false;
    });
    _finish();
    _end.play();
  }

  // --- playing ---

  @override
  void onTyped() {
    // a letter typed while a word that is over is on show brings the next one
    if (_next != null) _advance();
    if (mode.run && _timer.elapsedMs == 0 && _game.guesses.isEmpty) {
      _note = () => tr.blitzWordNumber(1);
    }
    if (!mode.run || !flip.running) _go();
  }

  @override
  bool get tellsUnknown => !_lockdown;

  @override
  bool refuseUnknown(String word) {
    if (!_lockdown || !_game.refuse(word)) return false;
    Haptics.fire(Haptic.heartBreak);
    Sounds.crack();
    setState(() => message = _over ? null : () => lockdownBadWord);
    if (_over) {
      _finish();
      _end.play();
    }
    saveGame();
    return true;
  }

  @override
  void playWord(String word) {
    if (_next != null) return;
    if (mode.run) _stopClock();
    final row = _nextRow;
    final on = [
      for (var i = 0; i < _game.boards.length; i++)
        if (_game.isLive(i)) i,
    ];
    setState(() {
      _keysBefore = _keys;
      _gain = 0;
      final step = _game.guess(word);
      startFlip(row, done: () => _turned(step, on, row, word));
      if (step.solved.isNotEmpty || _over || step.missed) {
        input.clear();
      } else {
        input.next();
      }
      input.lockFixed(_game.fixed);
      if (!flip.running) _keysBefore = null;
    });
    // (a board out of play has no colours in this row)
    // (the server keeps no more rows than that)
    if (_game.guesses.length <= 60) {
      widget.versus?.row(
        _game.guesses.length - 1,
        [
          for (final (i, b) in _game.boards.indexed)
            on.contains(i)
                ? _seen(b.rows[row]).map(colourCode).join()
                : colourCode(null) * length,
        ].join('|'),
        word,
      );
    }
    if (_over) _finish();
    saveGame();
    // with nothing turning the end follows at once
    if (_over && !flip.running) _end.play();
  }

  /// The colours of a row as the player sees them: of a blind one its counts,
  /// the greens first.
  List<Mark> _seen(CustomRow r) {
    if (!_blind || r.won) return r.shown;
    return [...r.real]..sort((a, b) => a.index.compareTo(b.index));
  }

  /// The row has turned: the boards it solved, or in a run what it added and the
  /// next word.
  void _turned(CustomStep step, List<int> on, int row, String word) {
    if (!mounted) return;
    setState(() {
      _keysBefore = null;
      if (_over) return;
      if (step.solved.isNotEmpty) {
        Sounds.hint();
        Haptics.fire(Haptic.reward);
        for (final b in step.solved) {
          final key = rowKeys[RowGame.rowKey(mode.run ? 0 : b, row)];
          if (key != null) burstFrom(key);
        }
      }
      if (!mode.run) return;
      _gain = step.gain;
      if (step.solved.isNotEmpty) {
        _note = () => tr.blitzSolvedNext(word);
      } else if (step.missed) {
        final was = _game.boards.last.word;
        Haptics.fire(Haptic.lose);
        _note = () => tr.blitzWasNext(was);
      } else if (step.gain == 0) {
        _note = () => tr.blitzNothingNew;
      } else {
        final n = _game.boards.length;
        _note = () => tr.blitzWordNumber(n);
      }
      if (_game.wordOver) {
        input.clear();
        _next = Timer(const Duration(milliseconds: 900), _advance);
      }
    });
    if (_over) {
      _end.play();
    } else if (mode.run && !_game.wordOver) {
      _go();
    }
  }

  void _advance() {
    _next?.cancel();
    _next = null;
    if (!mounted || _over) return;
    setState(() {
      _game.advance();
      rowKeys.clear();
      _notes.clear();
      _lies.clear();
      input.clear();
    });
    if (boardScroll.hasClients) boardScroll.jumpTo(0);
    saveGame();
    _go();
  }

  /// The game is over: its clock stops, and a duel is told how it went.
  void _finish() {
    _timer.stop();
    _alarm?.cancel();
    ScreenAwake.release();
    message = null;
    input.clear();
    final good = mode.run ? _game.solvedCount > 0 : _game.won;
    Haptics.fire(good ? Haptic.win : Haptic.lose);
    _end.begin(won: good);
    widget.versus?.recorded({
      'score': _game.score,
      'skill': null,
      'luck': null,
      'risk': null,
      'game': {'g': _game.guesses},
    });
    saveGame();
  }

  void _lockGreens(int board) {
    if (!canType || !_game.isLive(board)) return;
    setState(() => input.lockAll(_game.boards[board].greens));
    appState.gestureUsed(Gesture.lockGreens);
    Haptics.fire(Haptic.lock);
    saveGame();
  }

  /// A tap on tile [i] of row [r] of a board gives it the next colour.
  void _tap(int board, int r, int i) {
    if (!canType) return;
    Haptics.fire(Haptic.key);
    final at = RowGame.rowKey(board, r);
    final row = _game.boards[board].rows[r];
    setState(() {
      if (_liar) {
        _lies[at] = tapLie(_lies[at], i, row.shown[i]);
      } else {
        final notes = _notes[at] ??= List.filled(length, null);
        notes[i] = switch (notes[i]) {
          null => Mark.absent,
          Mark.absent => Mark.present,
          Mark.present => Mark.correct,
          Mark.correct => null,
        };
      }
    });
    saveGame();
  }

  // --- kept while it is played ---

  /// A duel is kept under its own identity, also once it is over: it is not
  /// played twice. Any other game is kept with its slot, until it is over.
  /// (A game with a pack for adults leaves nothing behind.)
  String? get _saveKey => widget.over || widget.bare || bank.adult
      ? null
      : widget.versus != null
      ? 'f|${widget.versus!.linkKey}'
      : widget.slot == null
      ? null
      : 'c|${widget.slot}';

  @override
  void saveGame() {
    widget.versus?.typed(
      [
        for (var i = 0; i < length; i++)
          if (input.isLetter(i)) i,
      ].length,
    );
    final key = _saveKey;
    if (key == null) return;
    if (_over && widget.versus == null) {
      appState.clearProgress(key);
      return;
    }
    appState.saveProgress(key, {
      if (widget.versus == null) ...{
        'l': bank.language.code,
        'c': mode.code,
        'p': _game.puzzle.text,
      },
      'g': _game.guesses,
      if (_lockdown) 'x': _game.refused.toList(),
      if (_over) 'o': _timeUp ? 2 : 1,
      if (_notes.isNotEmpty)
        'n': {
          for (final e in _notes.entries)
            '${e.key}': [for (final m in e.value) m?.index ?? -1],
        },
      if (_lies.isNotEmpty)
        'k': {
          for (final MapEntry(:key, :value) in _lies.entries)
            if (value != null) '$key': [value.at, value.mark.index],
        },
      'in': input.toJson(),
    }, ms: _timer.elapsedMs);
  }

  void _resume() {
    final key = _saveKey;
    if (key == null) return;
    try {
      final kept = appState.progressFor(key);
      if (kept == null) return;
      if (widget.versus == null) {
        final puzzle = CustomPuzzle.parse(kept['p'] as String?);
        if (puzzle == null ||
            kept['l'] != bank.language.code ||
            kept['c'] != mode.code) {
          // (the slot has another mode in it now)
          appState.clearProgress(key);
          _timer.reset();
          return;
        }
        _start(puzzle);
      }
      _game.replay([for (final g in kept['g'] as List) g as String]);
      if (_game.wordOver) _game.advance();
      for (final w in kept['x'] as List? ?? const []) {
        _game.refuse(w as String);
      }
      if (kept['o'] case final int how) {
        _timeUp = how == 2;
        _game.stop();
        return;
      }
      if (mode.run && _game.guesses.isNotEmpty) {
        final n = _game.boards.length;
        _note = () => tr.blitzWordNumber(n);
      }
      for (final MapEntry(:key, :value)
          in (kept['n'] as Map? ?? const {}).entries) {
        _notes[int.parse(key as String)] = [
          for (final m in value as List) m as int < 0 ? null : Mark.values[m],
        ];
      }
      for (final MapEntry(:key, :value)
          in (kept['k'] as Map? ?? const {}).entries) {
        final [at as int, mark as int] = value as List;
        _lies[int.parse(key as String)] = (at: at, mark: Mark.values[mark]);
      }
      if (kept['in'] case final Map typed) {
        input.restore(typed.cast<String, dynamic>());
      }
      input.lockFixed(_game.fixed);
    } catch (e) {
      appLog.w('custom', 'could not resume: ${e.runtimeType}');
    }
  }

  // --- the keys ---

  /// The rows of a liar's [board], and the tile the player marked in each.
  List<LiarRow> _liarRows(int board) => [
    for (final r in _game.boards[board].rows) LiarRow(r.guess, r.real, r.lie),
  ];
  List<LiarTile?> _marksOf(int board) => [
    for (var r = 0; r < _game.boards[board].rows.length; r++)
      _lies[RowGame.rowKey(mode.run ? 0 : board, r)],
  ];

  /// What the rows of [board] say of each letter, as the player reads them. A
  /// liar's letter that the rows disagree on has the colour here: see [_keys].
  Map<String, Mark> _lettersOf(int board) {
    final rows = _game.boards[board].rows;
    if (_liar) {
      final keys = liarKeys(_liarRows(board), _marksOf(board));
      return {...keys.marks, ...keys.split};
    }
    final out = <String, Mark>{};
    for (final (r, row) in rows.indexed) {
      final marks = _blind && !row.won
          ? _notes[RowGame.rowKey(board, r)] ??
                // (a row with nothing in the word needs no colouring)
                (row.count(Mark.absent) == length ? row.real : null)
          : row.real;
      if (marks == null) continue;
      for (final (i, m) in marks.indexed) {
        final ch = row.guess[i], old = out[ch];
        if (m != null && (old == null || m.index < old.index)) out[ch] = m;
      }
    }
    return out;
  }

  Set<String> _ruled(int board) {
    final rows = _game.boards[board].rows;
    return mode.pencilled || rows.isEmpty
        ? const {}
        : ruledOut(
            [for (final r in rows) r.guess],
            [for (final r in rows) r.real],
            length,
            letters,
          );
  }

  /// The board the keys are for, when they are for one: the one that is on, or
  /// the last of a duo's two.
  int? get _keyBoard {
    if (_game.active case final on?) return on;
    if (!mode.multi) return 0;
    if (!mode.has(CustomRule.duo)) return null;
    final open = [
      for (final (i, b) in _game.boards.indexed)
        if (!b.solved) i,
    ];
    return open.length == 1 ? open.single : null;
  }

  _Keys get _keys {
    if (_keyBoard case final b?) {
      // (a letter the liar's rows disagree on has its key split in two)
      final splits = _liar
          ? liarKeys(_liarRows(b), _marksOf(b)).split
          : const <String, Mark>{};
      final marks = {
        for (final l in _ruled(b)) l: Mark.absent,
        ..._lettersOf(b),
      }..removeWhere((l, _) => splits.containsKey(l));
      return (marks: marks, boards: const {}, splits: splits);
    }
    final n = _game.boards.length;
    final by = [for (var b = 0; b < n; b++) _lettersOf(b)];
    return (
      marks: const {},
      boards: quartetKeys(
        guessed: {
          for (final l in {for (final m in by) ...m.keys})
            l: [for (final m in by) m[l]],
        },
        live: [for (var b = 0; b < n; b++) _game.isLive(b)],
        solved: [for (final b in _game.boards) b.solved],
        ruled: [
          for (var b = 0; b < n; b++) _game.isLive(b) ? _ruled(b) : <String>{},
        ],
      ),
      splits: const {},
    );
  }

  void _keyWhy(String ch) {
    if (!mounted) return;
    appState.gestureUsed(Gesture.longPressKey);
    explainKey(context, ch, () {
      final said = [
        for (final (i, b) in _game.boards.indexed)
          if (_keyBoard == null ? !b.solved : i == _keyBoard)
            for (final l in keyLines(
              ch,
              [for (final r in b.rows) r.guess],
              [for (final r in b.rows) r.real],
              ruled: _ruled(i).contains(ch),
            ))
              _keyBoard == null ? '${tr.gameBoardNumber(i + 1)} · $l' : l,
      ];
      return said.isEmpty ? notGuessed : said.join('\n');
    });
  }

  Widget _keyboard() {
    final keys = _keysBefore ?? _keys;
    return rowKeyboard(
      marks: keys.marks,
      split: keys.boards,
      splits: keys.splits,
      halves: mode.has(CustomRule.duo) && _keyBoard == null,
      onInfo: mode.pencilled ? null : _keyWhy,
    );
  }

  // --- the boards ---

  Widget _boards() {
    // a run's words are over the board, which ends above them as a blitz's does
    final floats = mode.run && !_over;
    final under = floats ? max(0.0, floatHeight - BoardFloat.fade) : 0.0;
    return Padding(
      padding: EdgeInsets.only(bottom: under),
      child: _boardsAbove(floats),
    );
  }

  Widget _boardsAbove(bool floats) => LayoutBuilder(
    builder: (context, box) {
      final multi = mode.multi;
      final gap = multi ? 3.0 : 6.0;
      // the counts of a blind row are two more tiles
      final cells = length + (_blind ? 2 : 0);
      final wide = multi ? (box.maxWidth - 22 - 24) / 2 : box.maxWidth - 32;
      var tile = min(
        multi ? 40.0 : 56.0,
        (wide - gap * (cells - 1) - (_blind ? gap : 0)) / cells,
      );
      if (floats) {
        // the line over the rows of a blitz, and the edges around them
        var over = 21.0;
        if (mode.has(CustomRule.blitz)) {
          over += MediaQuery.textScalerOf(context).scale(20) + 10;
        }
        // (with no limit six rows show, and the rest are scrolled to)
        final fit = (box.maxHeight - over) / (mode.unlimited ? 6 : mode.tries);
        tile = min(tile, max(40.0, fit - gap));
      }
      final shown = mode.run ? [_game.boards.length - 1] : null;
      Widget board(int i) => _board(i, tile, gap);
      final on = [
        for (var i = 0; i < _game.boards.length; i++)
          if (_game.isLive(i)) i,
      ];
      final row = _nextRow;
      return rowBoard(
        row: row,
        rows: [
          // (before the first guess the boards are left at the top)
          if (row > 0 || !multi)
            for (final b in on) RowGame.rowKey(mode.run ? 0 : b, row),
        ],
        foot: floats
            ? 0
            : _over
            ? ResizablePanel.restHeight(context)
            : floatHeight,
        cover: !floats && canType ? floatHeight : 0,
        children: [
          // (the chain of a blitz, as the blitz of the app tells it)
          if (mode.has(CustomRule.blitz))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Caption(
                _game.boards.length == 1
                    ? tr.blitzFirst
                    : tr.blitzLast(faceOf(_game.chainLetter!)),
                key: const ValueKey('custom-previous'),
                textAlign: TextAlign.center,
              ),
            ),
          if (shown != null)
            board(shown.single)
          else if (!multi)
            board(0)
          else
            for (var b = 0; b < _game.boards.length; b += 2)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [board(b), board(b + 1)],
                ),
              ),
        ],
      );
    },
  );

  /// The place of the next guess on the boards that take it.
  int get _nextRow {
    for (var i = 0; i < _game.boards.length; i++) {
      if (_game.isLive(i)) return _game.boards[i].rows.length;
    }
    return _game.boards.map((b) => b.rows.length).reduce(max);
  }

  /// How many rows [b] shows: all its tries, or with no limit one more than it
  /// has.
  int _rowsOf(CustomBoard b, bool live) => !mode.unlimited
      ? mode.tries
      : _over || b.solved
      ? b.rows.length
      : max(6, b.rows.length + 1);

  Widget _board(int i, double tile, double gap) {
    final c = Theme.of(context).colorScheme;
    final b = _game.boards[i];
    final live = _game.isLive(i) && !_game.wordOver;
    // the board's place among the keys of the rows: a run has one
    final at = mode.run ? 0 : i;
    final waits = mode.relay && !_over && !b.solved && !live;
    final rows = Column(
      children: [
        // (the words a rescue starts with, on a panel of their own)
        if (b.given > 0)
          GivenRows(
            child: Column(
              children: [
                for (var r = 0; r < b.given; r++)
                  _row(b, at, r, tile, gap, live),
              ],
            ),
          ),
        if (live && b.rows.isNotEmpty && !mode.pencilled)
          GestureDetector(
            key: ValueKey('greens-area-$i'),
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () => _lockGreens(i),
            child: Column(
              children: [
                for (var r = b.given; r < b.rows.length; r++)
                  _row(b, at, r, tile, gap, live),
              ],
            ),
          )
        else
          for (var r = b.given; r < b.rows.length; r++)
            _row(b, at, r, tile, gap, live),
        for (var r = b.rows.length; r < _rowsOf(b, live); r++)
          _row(b, at, r, tile, gap, live),
      ],
    );
    if (!mode.multi) return rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Caption(
            color: waits ? disabledArrowColor(c) : null,
            b.solved
                ? '${i + 1} · ${tr.gameSolvedIn(b.rows.length - b.given)}'
                : live && mode.relay
                ? '${i + 1} · ${tr.gameNow}'
                : '${i + 1}',
          ),
        ),
        Opacity(opacity: waits ? .35 : 1, child: rows),
      ],
    );
  }

  /// Whether the board tells the true colours of every row: the game is over and
  /// its last row has turned.
  bool get _told => _over && !flip.running;

  Widget _row(
    CustomBoard b,
    int board,
    int r,
    double tile,
    double gap,
    bool live,
  ) {
    final made = r < b.rows.length ? b.rows[r] : null;
    final typing = live && canType && _next == null && r == b.rows.length;
    final at = RowGame.rowKey(board, r);
    final lie = _lies[at];
    final open = _told || (b.solved && _blind);
    Mark? mark(int i) => made == null
        ? null
        : (open || made.won)
        ? made.real[i]
        : _blind
        ? _notes[at]?.elementAt(i)
        : lie?.at == i
        ? lie!.mark
        : made.shown[i];
    Mark? said(int i) => made == null || !_liar
        ? null
        : _told
        ? (made.lie?.at == i ? made.lie!.mark : null)
        : (lie?.at == i ? made.shown[i] : null);
    final taps = made != null && !made.won && live && mode.pencilled;
    final squished = !mode.pencilled && appState.squishIn(mode.boardMode);
    // (tiles of two marked rows that cannot both be right)
    final red = _liar && live && canType
        ? liarRed(
            _liarRows(_game.boards.indexOf(b)),
            _marksOf(_game.boards.indexOf(b)),
          )
        : const <LiarPlace>{};
    final caught =
        _told &&
        made != null &&
        _liar &&
        LiarRow(made.guess, made.real, made.lie).caught(lie);
    final dots = [
      for (var i = 0; i < length; i++)
        if (red.contains((row: r, at: i))) faceOf(made!.guess[i]),
    ];
    final row = gameRow(
      r,
      board: board,
      squished: squished,
      tile: tile,
      gap: gap,
      typing: typing,
      letter: (i) => made?.guess[i] ?? (typing ? input.slot(i) : ''),
      mark: mark,
      seed: (i) => tileSeed(_game.puzzle.seed, _game.boards.indexOf(b), r, i),
      hop: _over && _game.won && made != null && r == b.rows.length - 1
          ? _end.hop
          : null,
      sounding: made != null && !_told,
      onTap: taps ? (i) => _tap(board, r, i) : null,
      said: said,
      wrong: (i) => red.contains((row: r, at: i)),
      over: _liar
          ? (i, said, face) => LiarMark(
              said: said,
              caught: caught && said != null,
              size: tile,
              child: face,
            )
          : null,
      label: made != null
          ? [
              guessRowLabel(
                r + 1,
                made.guess,
                [for (var i = 0; i < length; i++) mark(i)],
                board: mode.multi ? tr.gameBoardNumber(board + 1) : '',
                counts: _blind
                    ? (made.count(Mark.correct), made.count(Mark.present))
                    : null,
              ),
              if (caught) tr.liarSpokenCaught,
              if (dots.isNotEmpty) tr.liarSpokenRed(dots.join(', ')),
            ].join('. ')
          : typing
          ? typedRowLabel(
              input,
              board: mode.multi ? tr.gameBoardNumber(board + 1) : '',
            )
          : null,
      actions: !taps
          ? null
          : {
              for (var i = 0; i < length; i++)
                CustomSemanticsAction(
                  label: tr.liarSpokenAction(i + 1, faceOf(made.guess[i])),
                ): () =>
                    _tap(board, r, i),
            },
    );
    if (!_blind) return row;
    Widget count(Mark m) => made == null
        ? Container(
            width: tile,
            height: tile,
            decoration: BoxDecoration(
              color: tonesOf(context).s2,
              borderRadius: BorderRadius.circular(3),
            ),
          )
        : CountSquare(made.count(m), m, size: tile);
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row,
        SizedBox(width: gap * 2),
        ExcludeSemantics(
          child: Row(
            spacing: gap,
            children: [count(Mark.correct), count(Mark.present)],
          ),
        ),
      ],
    );
  }

  // --- the page ---

  bool get _panelUp => _told && !_end.holding;

  /// Who plays this duel, and whose boards are on show once it is over here.
  late final VersusTable? _table = switch (widget.versus) {
    final v? => VersusTable(
      v,
      bank: bank,
      answers: _game.puzzle.answers,
      length: length,
      tries: mode.tries,
      custom: CustomTable(mode, _coloursOf),
      mine: () => (boards: _coloursIn(_game), score: _game.score),
    ),
    _ => null,
  };

  /// The colours of the boards of [g], of the player's own guesses; a run has
  /// no board to compare.
  static List<BoardColours> _coloursIn(CustomGame g) => g.mode.run
      ? const []
      : [
          for (final b in g.boards)
            [for (final r in b.rows.skip(b.given)) r.real],
        ];

  /// What the [guesses] of another player looked like.
  List<BoardColours> _coloursOf(List<String> guesses) => _coloursIn(
    CustomGame(_game.puzzle, pool: _game.pool, plain: _game.plain)
      ..replay(guesses)
      ..stop(),
  );

  Widget _boardsOf(VersusSeat seat) => CustomGamePage(
    words: widget.words,
    mode: mode,
    puzzle: _game.puzzle,
    replay: seat.guesses,
    bare: true,
  );

  PreferredSizeWidget? _strip() {
    if (_table case final t? when _panelUp && !t.alone && !mode.run) {
      return VersusWheel(t);
    }
    if (widget.versus case final v? when v.live) return LiveStrip(v);
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final board = PinchSquish(mode: mode.boardMode, builder: (_) => _boards());
    if (widget.bare) return board;
    final panel = _panelUp;
    return rowPage(
      maxWidth: mode.multi ? 560 : 480,
      onTouch: _end.release,
      bar: AppBar(
        actions: [
          HeaderButton(
            key: const ValueKey('custom-rules'),
            icon: 'info-circle',
            spoken: tr.helpRulesSpoken,
            tooltip: tr.helpRulesSpoken,
            onTap: () => showCustomRules(context, mode),
          ),
        ],
        bottom: _strip(),
        centerTitle: true,
        title: gameTitle(
          context,
          language: bank.language,
          mode: mode.boardMode,
          icon: mode.icon,
          name: mode.name,
          text: gameTitleText(
            date: '',
            length: length,
            tries: mode.tries,
            endless: mode.unlimited,
          ),
        ),
      ),
      board: VersusBoards(
        table: _table,
        up: panel,
        page: _boardsOf,
        child: board,
      ),
      floating: _over ? null : _floating(),
      keyboard: _over ? null : _keyboard(),
      panel: panel
          ? _panel()
          : _covered
          ? _cover()
          : null,
    );
  }

  Widget _cover() => Material(
    color: Theme.of(context).colorScheme.surface,
    child: InkWell(
      key: const ValueKey('custom-paused'),
      onTap: _uncover,
      child: Semantics(
        button: true,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                tr.blitzPaused,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Caption(tr.blitzPausedLine),
              const SizedBox(height: 16),
              Text(
                tr.blitzResume,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _floating() {
    final c = Theme.of(context).colorScheme;
    final left = mode.unlimited
        ? tr.gameGuessCount(_game.guesses.length)
        : tr.gameTriesLeft(mode.tries - _game.guesses.length);
    final status = mode.run
        ? _note()
        : mode.relay
        ? '${tr.gameWordOfBoards(_game.active! + 1, mode.boards)} · $left'
        : mode.multi
        ? '${tr.gameBoardsSolved(_game.solvedCount, mode.boards)} · $left'
        : left;
    return BoardFloat(
      onHeight: setFloatHeight,
      status: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_lockdown) ...[
            HeartsRow(total: mode.hearts, left: _game.hearts),
            const SizedBox(height: 4),
          ],
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              message?.call() ?? status,
              key: const ValueKey('custom-status'),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: message == null ? c.onSurfaceVariant : c.error,
              ),
            ),
          ),
          if (mode.run)
            Caption(
              tr.blitzRate(
                blitzClueGain(_game.solvedCount),
                blitzSolveGain(
                  _game.solvedCount,
                  chained: _game.mode.has(CustomRule.blitz),
                ),
              ),
              textAlign: TextAlign.center,
            ),
        ],
      ),
      pills: mode.run
          ? BlitzPills(
              timer: _timer,
              limit: _limit!,
              gain: _gain,
              solved: _game.solvedCount,
            )
          : Row(
              children: [
                TimerPill(_timer, limit: _limit),
                const Expanded(child: SizedBox(height: 44)),
              ],
            ),
    );
  }

  Widget _panel() {
    final n = _game.guesses.length;
    final solved = _game.solvedCount;
    final boards = mode.run ? _game.boards.reversed : _game.boards;
    final told = _table;
    return ResizablePanel(
      header: Row(
        children: [
          Expanded(
            child: Text(
              mode.run
                  ? tr.blitzSolvedCount(solved)
                  : mode.multi
                  ? (_game.won
                        ? mode.unlimited
                              ? tr.gameSolvedIn(n)
                              : tr.gameSolvedAllIn(mode.boards, n, mode.tries)
                        : tr.gameSolvedSome(solved, mode.boards))
                  : _game.won
                  ? mode.unlimited
                        ? tr.gameSolvedIn(n)
                        : tr.gameSolvedInOf(n, mode.tries)
                  : tr.gameNotSolved,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (widget.versus == null) smallButton(tr.gameReplay, _again),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          PraiseLine(
            mode.run && solved > 0
                ? tr.blitzWellRun
                : praiseLine(
                    won: _game.won,
                    used: n,
                    tries: mode.unlimited ? null : mode.tries,
                  ),
          ),
          if (widget.versus case final v?) VersusLine(v),
          if (_timeUp && !mode.run) Caption(tr.gameTimeUp),
          if (!widget.over)
            Caption(tr.gameTime(formatElapsed(_timer.elapsedMs))),
          Caption(tr.customNotCounted),
          if (told != null && !told.alone) ...[
            const SizedBox(height: 10),
            VersusList(told),
          ],
          ...ruled([
            Column(
              children: [
                for (final (i, b) in boards.indexed)
                  EndWordRow(
                    word: b.word,
                    language: bank.language,
                    prefix: mode.run
                        ? '${b.solved ? tr.blitzWordIn(b.rows.length - b.given) : tr.gameNotSolved} · '
                        : mode.multi
                        ? '${tr.gameBoardNumber(i + 1)} · '
                        : '',
                    solved: b.solved,
                    saveable: appState.stepOpen('my words') && !bank.adult,
                  ),
              ],
            ),
          ]),
        ],
      ),
    );
  }
}

/// What the rules of [mode] do, in a sheet.
Future<void> showCustomRules(BuildContext context, CustomMode mode) =>
    showAppSheet<void>(
      context,
      builder: (_) => SheetFrame(
        title: mode.name,
        child: GroupedList(
          rows: [
            if (mode.rules.isEmpty)
              GroupRow(
                leading: TonalTile(mode.icon),
                title: Text(GameMode.classic.label),
                subtitle: Text(GameMode.classic.sub),
              ),
            for (final r in mode.ordered)
              GroupRow(
                key: ValueKey('rule-${r.name}'),
                leading: TonalTile(r.icon),
                title: Text(r.label),
                subtitle: Text(
                  mode.unlimited
                      ? r.sub
                      : switch (r) {
                          CustomRule.trial =>
                            '${r.sub} ${tr.customTriesEach(mode.tries)}',
                          // (the word that opens a board takes one of its rows)
                          CustomRule.blitz =>
                            '${r.sub} ${tr.customBlitzTries(mode.tries - 1)}',
                          _ => r.sub,
                        },
                ),
              ),
            if (mode.pencilled)
              GroupRow(
                leading: const TonalTile('contrast'),
                title: Text(tr.customPencil),
                subtitle: Text(
                  mode.has(CustomRule.liar)
                      ? '${tr.liarHelpMark} ${tr.liarHelpRed}'
                      : tr.customPencilSub,
                ),
              ),
          ],
        ),
      ),
    );

/// The colours of the keys: one a letter, or one a letter of each board, and
/// those of a liar that are split in two.
typedef _Keys = ({
  Map<String, Mark> marks,
  Map<String, List<Mark?>> boards,
  Map<String, Mark> splits,
});
