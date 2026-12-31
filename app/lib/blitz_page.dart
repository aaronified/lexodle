import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'blitz.dart';
import 'celebration.dart';
import 'compare_section.dart';
import 'daily.dart';
import 'difficulty.dart';
import 'end_summary.dart';
import 'end_word_row.dart';
import 'equations.dart' show faceOf;
import 'flip_reveal.dart';
import 'game_header.dart';
import 'game_timer.dart';
import 'gesture_tips.dart';
import 'given_rows.dart';
import 'haptics.dart';
import 'help.dart';
import 'history.dart';
import 'key_why.dart';
import 'l10n/tr.dart';
import 'lex.dart' show LexCarry;
import 'lex_widgets.dart';
import 'link_gate.dart' show SendersStrip, gameKeyOf, sendersOf;
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'motion.dart';
import 'other_players.dart';
import 'players_ui.dart' show SignInToCompare;
import 'puzzle.dart';
import 'resizable_panel.dart';
import 'row_game.dart';
import 'screen_awake.dart';
import 'share_link.dart';
import 'share_sheet.dart';
import 'sounds.dart';
import 'spoken.dart';
import 'store.dart';
import 'tiles/reveal.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show BoardFloat, floatShadow;
import 'words.dart';

/// What the game modes popup and the mode settings show for blitz, in the
/// place of the difficulty: the word length, its one choice, and the rules of
/// the clock.
Widget blitzSetup({
  required Language lang,
  required int length,
  required ValueChanged<int> onLength,
}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    DifficultyMatrix(
      compact: true,
      cellHeight: 22,
      key: const ValueKey('blitz-matrix'),
      tries: blitzMisses,
      levels: const [('normal', blitzMisses)],
      length: length,
      lengths: lang.lengths,
      available: lang.counts[length],
      onChanged: (_, n) => onLength(n),
    ),
    const SizedBox(height: 8),
    const BlitzRules(),
  ],
);

/// The clock of blitz in three numbers: what a run starts with, and what a
/// clue and a solved word add, from the first word to the last.
class BlitzRules extends StatelessWidget {
  const BlitzRules({super.key});

  @override
  Widget build(BuildContext context) {
    final dim = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: dimAlpha);
    String range(int Function(int solved) gain) =>
        '+${gain(0)} … ${tr.blitzGain(gain(1000))}';
    return Row(
      key: const ValueKey('blitz-rules'),
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        for (final (gives, what) in [
          (tr.blitzRuleSeconds(blitzSeconds), tr.blitzRuleStart),
          (range(blitzClueGain), tr.blitzRuleClue),
          (range(blitzSolveGain), tr.blitzRuleSolve),
        ])
          Expanded(
            child: Column(
              children: [
                Text(
                  gives,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    height: 1.2,
                  ),
                ),
                Text(
                  what,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: captionSize,
                    height: 1.15,
                    color: dim,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The page of a daily of blitz: today's, one of an earlier day, or a day
/// played back from the history ([day].replay).
Widget? blitzDailyPage(WordBank bank, DailyDay? day) {
  final back = day != null && day.replay.isNotEmpty && day.answers.isNotEmpty;
  if (back) {
    return BlitzPage(
      bank: bank,
      date: day.date,
      answers: day.answers,
      replay: day.replay,
      practice: true,
      past: day.past,
    );
  }
  final d = DailyBlitz.of(bank, day?.date);
  if (d == null) return null;
  return BlitzPage(
    bank: bank,
    date: d.date,
    daily: d,
    practice: day?.practice ?? false,
    past: day?.past ?? false,
  );
}

/// A finished run opened from the history.
Widget blitzHistoryPage(WordBank bank, History history, GameRow g) => BlitzPage(
  bank: bank,
  date: g.daily,
  answers: g.answers,
  replay: [for (final r in history.guessesOf(g.id)) r.word],
  practice: true,
  past: g.past,
  played: g,
);

/// A blitz run: word after word against a clock that a new clue and a solved
/// word add to (see blitz.dart).
class BlitzPage extends StatefulWidget {
  const BlitzPage({
    super.key,
    required this.bank,
    this.date = '',
    this.daily,
    this.answers = const [],
    this.replay = const [],
    this.practice = false,
    this.past = false,
    this.played,
    this.random,
    this.clock,
  });

  final WordBank bank;

  /// The day of a daily run, '' for any other, and its words.
  final String date;
  final DailyBlitz? daily;

  /// A finished run opened again: its words and its guesses.
  final List<String> answers;
  final List<String> replay;

  /// Listed in the history as not scored; nothing else is saved or counted.
  final bool practice;

  /// The daily of an earlier day, opened from a shared link: an ordinary scored
  /// run, which leaves that day's record and streak alone.
  final bool past;

  /// The history row of a run opened again.
  final GameRow? played;
  final Random? random;
  final Duration Function()? clock;

  @override
  State<BlitzPage> createState() => _BlitzPageState();
}

class _BlitzPageState extends State<BlitzPage>
    with TickerProviderStateMixin, RowGame, WidgetsBindingObserver {
  static const mode = GameMode.blitz;

  @override
  WordBank get bank => widget.bank;
  @override
  late final int length =
      widget.daily?.length ??
      (widget.answers.isEmpty ? appState.length : widget.answers.first.length);
  @override
  String get hiddenWord => _run.word;
  @override
  bool get canType => !_over && !_covered;
  @override
  Iterable<String> get spentWords => [for (final (w, _) in _run.rows) w];

  late BlitzRun _run;

  /// Whether a run begun now has each word start with the last letter of the
  /// one before it: all have, but a daily from before that rule and a run opened
  /// again that was not.
  late final bool _chained = widget.played != null
      ? widget.played!.tries == blitzChainTries
      : !_daily || dailyBlitzChained(widget.date);

  /// What the words of a run that is no daily are drawn from.
  late final _words = BlitzChain(
    bank.answers(length),
    bank.drawWeights(length, _draw),
    plain: _lang == 'en',
  );
  final _stepEnds = <int?>[];
  bool _over = false;

  /// The board is covered: the app was left with the clock running, or the run
  /// was closed half played.
  bool _covered = false;

  /// A word is over: its row is on show for a moment before the next one comes.
  Timer? _next;

  /// The clock rings when it has run out.
  Timer? _alarm;

  /// What the line over the keys says of the last guess, and what it added.
  String Function() _note = () => tr.blitzClockStarts;
  int _gain = 0;

  /// The keys as they were before the row that is turning.
  Map<String, Mark>? _keysBefore;

  /// The best of the runs before this one.
  int _best = 0;

  bool get _daily => widget.date.isNotEmpty;
  bool get _again => widget.replay.isNotEmpty;
  String get _lang => bank.language.code;
  late final Draw _draw = _daily ? Draw.sigmoid : appState.draw;

  late final String? _linkKey = widget.past && !widget.practice
      ? dailyGameKey(_lang, mode, widget.date)
      : null;
  bool get _counted =>
      _linkKey != null && appState.linkGames.counted.containsKey(_linkKey);

  late final GameTimer _timer = GameTimer(
    elapsedMs: _saveKey == null ? 0 : appState.savedElapsedMs(_saveKey!),
    now: widget.clock,
  );
  Duration get _limit => Duration(seconds: blitzSeconds + _run.gained);
  int get _left => _limit.inMilliseconds - _timer.elapsedMs;

  late final _end = GameEnd(
    vsync: this,
    context: () => context,
    onChange: () {
      if (mounted) setState(() {});
    },
  );

  List<Achievement> _earned = const [];
  List<LexCarry> _carried = const [];
  GameRow? _kept;

  @override
  void initState() {
    super.initState();
    _best = appState.history.blitzBest(_lang, length);
    _start(widget.answers);
    _resume();
    // (after the timer: what it does as the app comes back is undone here)
    _timer.addListener(_tick);
    WidgetsBinding.instance.addObserver(this);
    if (_over) {
      _timer.stop();
      _loadRow();
      _others.finished();
      return;
    }
    ScreenAwake.poke();
    if (_timer.elapsedMs > 0) {
      if (_left > 0) {
        _covered = true;
      } else {
        // left as the clock ran out: it is over, and counts once
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !_over) _runOut();
        });
      }
    }
    if (_daily && !widget.practice && !widget.past) {
      introduceDaily(mode, widget.date);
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
    ScreenAwake.release();
    _end.dispose();
    _others.dispose();
    super.dispose();
  }

  void _start([List<String> chain = const [], bool? chained]) {
    final random = widget.random ?? Random();
    _run = BlitzRun(
      widget.daily?.next ??
          (before) => _words.next(
            before,
            (under) => (random.nextDouble() * under).floor(),
          ),
      chain: chain,
      plain: _lang == 'en',
      chained: chained ?? _chained,
    );
    _end.reset();
    _next?.cancel();
    _next = null;
    _stepEnds.clear();
    rowKeys.clear();
    _over = false;
    _covered = false;
    _gain = 0;
    _note = () => tr.blitzClockStarts;
    _keysBefore = null;
    _earned = const [];
    _carried = const [];
    _kept = null;
    message = null;
    input.clear();
  }

  void _replay() {
    _best = appState.history.blitzBest(_lang, length);
    _timer.reset();
    setState(_start);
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
    if (_timer.running) {
      _alarm = Timer(Duration(milliseconds: max(1, _left)), _tick);
    }
  }

  void _stopClock() {
    _alarm?.cancel();
    _timer.pause();
  }

  void _tick() {
    if (!mounted || _over || !_timer.running) return;
    if (_left <= 0) {
      _runOut();
    } else if (!(_alarm?.isActive ?? false)) {
      _setAlarm();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_over || _timer.elapsedMs == 0) return;
    if (state == AppLifecycleState.detached) return;
    // the clock stops with the app out of sight, and the board is covered: it
    // goes on when the player says so, not when the app is back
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

  // --- playing ---

  @override
  void onTyped() {
    // a letter typed while a word that is over is on show brings the next one
    if (_next != null) _advance();
    final first = _timer.elapsedMs == 0 && _run.guesses.isEmpty;
    if (first) _note = () => tr.blitzWordNumber(1);
    if (!flip.running) _go();
  }

  @override
  void playWord(String word) {
    if (_next != null) return;
    // the clock waits while the row turns
    _stopClock();
    _stepEnds.add(_timer.elapsedMs);
    setState(() {
      _keysBefore = _keys;
      _gain = 0;
      final step = _run.play(word);
      startFlip(_run.rows.length - 1, done: () => _turned(step, word));
      input.next();
      if (!flip.running) _keysBefore = null;
    });
    saveGame();
    _saveDaily();
  }

  /// The row has turned: what the guess added, and the next word once this one
  /// is over.
  void _turned(BlitzStep step, String word) {
    if (!mounted || _over) return;
    setState(() {
      _keysBefore = null;
      _gain = step.gain;
      if (step.solved) {
        Sounds.hint();
        Haptics.fire(Haptic.reward);
        _note = () => tr.blitzSolvedNext(word);
        final key = rowKeys[_run.rows.length - 1];
        if (key != null) burstFrom(key);
      } else if (step.missed) {
        final was = _run.word;
        Haptics.fire(Haptic.lose);
        _note = () => tr.blitzWasNext(was);
      } else if (step.gain == 0) {
        _note = () => tr.blitzNothingNew;
      } else {
        final n = _run.words.length;
        _note = () => tr.blitzWordNumber(n);
      }
      if (step.over) {
        input.clear();
        _next = Timer(const Duration(milliseconds: 900), _advance);
      }
    });
    // (inside startFlip the clock may still be waiting for this)
    if (!step.over) _go();
  }

  void _advance() {
    _next?.cancel();
    _next = null;
    if (!mounted || _over) return;
    setState(() {
      _run.advance();
      rowKeys.clear();
      input.clear();
    });
    if (boardScroll.hasClients) boardScroll.jumpTo(0);
    saveGame();
    _go();
  }

  void _runOut() {
    _timer.stop();
    _alarm?.cancel();
    _next?.cancel();
    _next = null;
    final solved = _tally.solved;
    setState(() {
      _over = true;
      _covered = false;
      message = null;
      input.clear();
      _end.begin(won: solved > 0);
    });
    if (solved == 0) Haptics.fire(Haptic.lose);
    _finish(solved);
    _end.play();
  }

  // --- kept while it is played ---

  String? get _saveKey {
    if (widget.practice || _again) return null;
    if (widget.past) return 'f|$_lang|${widget.date}|${mode.name}';
    return _daily
        ? 'd|$_lang|${widget.date}|${mode.name}'
        : 'p|$_lang|${mode.name}|$length|$blitzMisses';
  }

  void _saveDaily() {
    if (!_daily || widget.practice || widget.past) return;
    appState.saveDaily(
      _lang,
      widget.date,
      _run.guesses,
      won: _over ? _tally.solved > 0 : null,
      mode: mode,
    );
  }

  @override
  void saveGame() {
    final key = _saveKey;
    if (key == null) return;
    if (_over) {
      appState.clearProgress(key);
      return;
    }
    appState.saveProgress(key, {
      if (!_daily) 'ah': [for (final w in _run.words) savedAnswerHash(w)],
      if (!_daily && _run.chained) 'ch': true,
      'g': _run.guesses,
      'in': input.toJson(),
      'sm': _stepEnds,
    }, ms: _timer.elapsedMs);
  }

  void _resume() {
    try {
      if (_again) {
        _playThrough(widget.replay);
        _over = true;
        return;
      }
      final key = _saveKey;
      if (key == null) return;
      final kept = appState.progressFor(key);
      final day = _daily && !widget.past
          ? appState.dailyFor(_lang, widget.date, mode)
          : null;
      if (day != null && day.over) {
        // (with the words it had, whatever version of the app it was played in)
        final row = appState.history.dailyRow(widget.date, _lang, mode);
        if (row != null) _start(row.answers, row.tries == blitzChainTries);
      }
      if (!_daily) {
        final hashes = kept?['ah'];
        if (hashes is! List || hashes.isEmpty) return;
        final words = savedAnswersIn(bank.answers(length), [
          for (final h in hashes) h as String,
        ]);
        if (words == null) {
          appLog.w('blitz', 'saved words not in the list');
          return;
        }
        // (a run left before the words were a chain goes on as it was)
        _start(words, kept?['ch'] == true);
      }
      _playThrough(
        day?.guesses ?? [for (final g in kept?['g'] ?? []) g as String],
      );
      if (day != null && day.over) {
        _over = true;
        return;
      }
      if (kept == null) return;
      final n = _run.words.length;
      if (_run.guesses.isNotEmpty) _note = () => tr.blitzWordNumber(n);
      final sm = kept['sm'];
      if (sm is List && sm.length == _stepEnds.length) {
        for (var i = 0; i < sm.length; i++) {
          _stepEnds[i] = sm[i] is int ? sm[i] as int : null;
        }
      }
      final typed = kept['in'];
      if (typed is Map) input.restore(typed.cast<String, dynamic>());
    } catch (e) {
      appLog.w('blitz', 'could not resume: ${e.runtimeType}');
    }
  }

  void _playThrough(List<String> guesses) {
    for (final g in guesses) {
      if (g.length != length) break;
      if (_run.wordOver) _run.advance();
      _run.play(g);
      _stepEnds.add(null);
    }
    if (_run.wordOver && !_again) _run.advance();
  }

  void _loadRow() {
    try {
      final row =
          widget.played ??
          appState.history.dailyRow(
            widget.date,
            _lang,
            mode,
            past: widget.past,
          );
      if (row == null) return;
      _kept = row;
      _earned = earnedFrom(row.earned);
    } catch (e) {
      appLog.w('blitz', 'could not read what it earned: ${e.runtimeType}');
    }
  }

  int? _stepMs(int i) {
    final end = _stepEnds[i], start = i == 0 ? 0 : _stepEnds[i - 1];
    return end == null || start == null || end < start ? null : end - start;
  }

  BlitzTally get _tally => blitzTally(_run.words, _run.guesses, [
    for (var i = 0; i < _stepEnds.length; i++) _stepMs(i),
  ], _run.tries);

  void _finish(int solved) {
    ScreenAwake.release();
    if (_counted) return;
    try {
      _saveDaily();
      final run = _tally;
      final pool = bank.answers(length).length;
      // (a run with no guess in it has nothing to list)
      final id = _run.guesses.isEmpty
          ? null
          : appState.recordHistory(
              lang: _lang,
              mode: mode,
              length: length,
              tries: _run.tries,
              pool: pool,
              draw: _draw,
              answers: _run.words,
              won: solved > 0,
              guesses: [
                for (final (i, g) in _run.guesses.indexed)
                  GuessRow(game: 0, n: i, word: g, ms: _stepMs(i)),
              ],
              daily: widget.date,
              ms: _timer.elapsedMs,
              unscored: widget.practice,
              past: widget.past,
            );
      if (widget.practice) return;
      final counts = _daily && !widget.past;
      GameResult result({int streak = 0}) => GameResult(
        lang: _lang,
        length: length,
        tries: _run.tries,
        used: _run.guesses.length,
        won: solved > 0,
        pool: pool,
        mode: mode,
        ms: _timer.elapsedMs,
        run: run,
        daily: counts,
        date: counts ? widget.date : '',
        dailyStreak: streak,
      );
      final streak = !counts
          ? 0
          : appState.recordDaily(
              widget.date,
              result().dailyTier,
              lang: _lang,
              mode: mode,
            );
      _earned = topLevels(appState.recordGame(result(streak: streak)));
      _carried = List.of(appState.lex.lastCarried);
      _end.medals(_earned, appState.lex.lastPaid);
      if (id != null) appState.markEarned(id, _earned);
      if (_linkKey case final link?) appState.countLinkGame(link, id);
      if (_earned.isNotEmpty) {
        Haptics.fireLater(Haptic.reward, const Duration(milliseconds: 600));
      }
    } catch (e) {
      appLog.w('blitz', 'could not record the run: ${e.runtimeType}');
    }
    saveGame();
  }

  // --- view ---

  /// What the guesses at the word that is on say of each letter.
  Map<String, Mark> get _keys => blitzKeys(_run, letters);

  @override
  Widget build(BuildContext context) {
    final panel = _over && !_end.holding;
    return rowPage(
      onTouch: _end.release,
      bar: AppBar(
        actions: [
          if (panel && _shareLink != null)
            HeaderShareButton(onTap: _share)
          else
            ModeHelpButton(mode: mode, daily: _daily),
        ],
        bottom: _others.senders.isEmpty
            ? null
            : SendersStrip(
                senders: _others.senders,
                answers: const [],
                label: _others.label,
                states: {
                  for (final MapEntry(key: s, value: n)
                      in _others.known.entries)
                    s.id: '${n.solved ? n.guesses : 0}',
                },
              ),
        centerTitle: true,
        title: gameTitle(
          context,
          language: bank.language,
          mode: mode,
          daily: _daily,
          text: _daily
              ? dailyDateLabel(widget.date)
              : tr.blitzTitle(length, blitzSeconds),
        ),
      ),
      board: BlitzBoard(
        game: this,
        run: _run,
        typing: !_over && _next == null,
        onLockGreens: _over ? null : _lockGreens,
        foot: _over ? ResizablePanel.restHeight(context) : floatHeight,
        floats: !_over,
      ),
      floating: _over ? null : _floating(),
      keyboard: _over
          ? null
          : rowKeyboard(marks: _keysBefore ?? _keys, onInfo: _keyWhy),
      panel: panel
          ? _panel()
          : _covered
          ? _cover()
          : null,
    );
  }

  void _lockGreens() {
    if (!canType) return;
    setState(() => input.lockAll(blitzGreens(_run)));
    appState.gestureUsed(Gesture.lockGreens);
    Haptics.fire(Haptic.lock);
    saveGame();
  }

  void _keyWhy(String ch) {
    if (!mounted) return;
    appState.gestureUsed(Gesture.longPressKey);
    final rows = _run.rows;
    explainKey(context, ch, () {
      final lines = keyLines(
        ch,
        [for (final (w, _) in rows) w],
        [for (final (_, m) in rows) m],
        ruled: _keys[ch] == Mark.absent,
      );
      return lines.isEmpty ? notGuessed : lines.join('\n');
    });
  }

  /// The clock is stopped and the board out of sight, so a pause is no time to
  /// think.
  Widget _cover() => Material(
    color: Theme.of(context).colorScheme.surface,
    child: InkWell(
      key: const ValueKey('blitz-paused'),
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
    final said = message;
    return BoardFloat(
      onHeight: setFloatHeight,
      status: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Text(
              said == null ? _note() : said(),
              key: const ValueKey('blitz-note'),
              textAlign: TextAlign.center,
              style: said == null ? null : TextStyle(color: c.error),
            ),
          ),
          Caption(
            tr.blitzRate(
              blitzClueGain(_run.solved),
              blitzSolveGain(_run.solved, chained: _run.chained),
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
      pills: BlitzPills(
        timer: _timer,
        limit: _limit,
        gain: _gain,
        solved: _tally.solved,
      ),
    );
  }

  late final OtherPlayers _others =
      (!_daily
            ? OtherPlayers.none()
            : OtherPlayers(
                lang: _lang,
                mode: mode,
                date: widget.past ? '' : widget.date,
                linked: () => sendersOf(
                  gameKeyOf(
                    lang: _lang,
                    mode: mode,
                    date: widget.date,
                    length: length,
                    tries: blitzMisses,
                    answers: const [],
                  ),
                ),
              ))
        ..addListener(() {
          if (mounted) setState(() {});
        });

  /// How many words the others solved, the most first.
  Widget _compare(int solved) => CompareSection(
    key: const ValueKey('compare'),
    bank: bank,
    senders: [
      // (a run cannot be replayed from a link)
      for (final s in _others.senders)
        if (_others.known.containsKey(s)) s,
    ],
    known: _others.known,
    everyone: _others.everyone,
    stats: _others.stats,
    measures: false,
    words: true,
    game: GameRow(
      id: 0,
      at: 0,
      lang: _lang,
      mode: mode,
      length: length,
      tries: 0,
      pool: 0,
      answers: const [],
      won: solved > 0,
      daily: widget.date,
    ),
    mine: CompareNumbers(guesses: solved, solved: solved > 0),
  );

  /// The link of a share: the day of a daily; any other run has no puzzle to
  /// name, so its share opens the app.
  String? get _shareLink => !_over || _run.guesses.isEmpty
      ? null
      : _daily
      ? dailyLink(_lang, mode, widget.date)
      : puzzleBase;

  void _share() {
    final link = _shareLink;
    if (link == null) return;
    showShareSheet(
      context,
      result: ShareResult(
        mode: mode,
        date: widget.date,
        result: tr.blitzSolvedCount(_tally.solved),
        tries: const [],
      ),
      link: link,
      guesses: const [],
    );
  }

  Widget _panel() {
    final kept = _kept;
    final solved = _tally.solved;
    final medals = appState.stepOpen('achievements');
    final words = _run.all.reversed.toList();
    Widget stat(int n, String what) => Expanded(
      child: Column(
        children: [
          Text(
            '$n',
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Caption(what, textAlign: TextAlign.center),
        ],
      ),
    );
    return ResizablePanel(
      header: Row(
        children: [
          Expanded(
            child: Text(
              tr.blitzTimeUp,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (!_daily && !_again)
            smallButton(tr.gameReplay, _replay)
          else if (_daily && !widget.practice && !widget.past)
            ?nextDailyButton(mode),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          PraiseLine(
            solved == 0
                ? tr.endPraiseLost
                : kept == null && !widget.practice && solved > _best
                ? tr.blitzNewBest
                : tr.blitzWellRun,
          ),
          if (_daily)
            Caption(
              widget.past
                  ? tr.gameDailyOf(dailyDateLabel(widget.date))
                  : widget.practice
                  ? tr.gameNotScored
                  : tr.gameDailyNextWords(
                      dailyDateLabel(widget.date),
                      appState.dailyStreakAt(_lang, mode, widget.date),
                      dailyChangeTime(),
                    ),
            ),
          const SizedBox(height: 10),
          Row(
            key: const ValueKey('blitz-stats'),
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              stat(solved, tr.blitzStatSolved),
              stat(words.length, tr.blitzStatPlayed),
              stat(
                widget.practice ? _best : max(solved, _best),
                tr.blitzStatBest,
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (medals)
            EarnedFold(
              _earned,
              carried: _carried,
              paid: kept == null ? null : paidFrom(kept.earned),
              hinted: kept == null ? null : false,
              full: kept == null ? null : fullFrom(kept.earned),
            ),
          ...ruled([
            Column(
              children: [
                for (final w in words)
                  EndWordRow(
                    word: w.word,
                    language: bank.language,
                    prefix:
                        '${w.solved ? tr.blitzWordIn(w.guesses) : tr.gameNotSolved} · ',
                    solved: w.solved,
                    saveable: appState.stepOpen('my words'),
                  ),
              ],
            ),
            if (medals) ?tileUnlockSection(_earned),
            if (_shareLink != null)
              Align(
                alignment: Alignment.centerRight,
                child: smallButton(
                  tr.gameShare,
                  _share,
                  key: const ValueKey('share-result'),
                ),
              ),
            if (_daily && !_again)
              if (_others.known.isNotEmpty || _others.everyone != null)
                _compare(solved)
              else if (_others.offersSignIn && !widget.practice)
                const SignInToCompare(),
          ]),
        ],
      ),
    );
  }
}

/// What the guesses at the word that is on in [run] say of each letter; once
/// every letter of it is found, the others are out.
Map<String, Mark> blitzKeys(BlitzRun run, Set<String> letters) {
  final guesses = [for (final (w, _) in run.rows) w];
  final marks = [for (final (_, m) in run.rows) m];
  final out = <String, Mark>{
    if (guesses.isNotEmpty)
      for (final l in ruledOut(guesses, marks, run.word.length, letters))
        l: Mark.absent,
  };
  final seen = <String>{};
  for (final (r, guess) in guesses.indexed) {
    for (var i = 0; i < guess.length; i++) {
      final old = out[guess[i]];
      if (seen.add(guess[i]) || old == null || marks[r][i].index < old.index) {
        out[guess[i]] = marks[r][i];
      }
    }
  }
  return out;
}

/// The letters in place, for a double tap on the guesses.
List<(int, String)> blitzGreens(BlitzRun run) => [
  for (final (guess, marks) in run.rows)
    for (var i = 0; i < guess.length; i++)
      if (marks[i] == Mark.correct) (i, guess[i]),
];

/// The clock, what the last guess added to it and the words solved.
class BlitzPills extends StatelessWidget {
  const BlitzPills({
    super.key,
    required this.timer,
    required this.limit,
    required this.gain,
    required this.solved,
  });
  final GameTimer timer;
  final Duration limit;
  final int gain, solved;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Row(
      children: [
        TimerPill(timer, limit: limit, warn: const Duration(seconds: 15)),
        const SizedBox(width: 10),
        Expanded(
          child: AnimatedSwitcher(
            duration: Motion.off(context) ? Duration.zero : Flips.quick,
            child: Align(
              key: ValueKey(gain),
              alignment: Alignment.centerLeft,
              child: gain == 0
                  ? null
                  : Text(
                      tr.blitzGain(gain),
                      key: const ValueKey('blitz-gain'),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: c.secondary,
                      ),
                    ),
            ),
          ),
        ),
        Semantics(
          label: tr.blitzSolvedCount(solved),
          excludeSemantics: true,
          child: Container(
            key: const ValueKey('blitz-solved'),
            height: 40,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: tonesOf(context).s1,
              borderRadius: BorderRadius.circular(20),
              boxShadow: floatShadow(context),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TablerIcon('bolt', size: 16, color: c.onSurfaceVariant),
                const SizedBox(width: 6),
                Text(
                  '$solved',
                  style: TextStyle(
                    fontFamily: steadyFamily(context),
                    fontSize: 13,
                    height: 1,
                    color: c.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The board of a blitz run: the six rows of the word that is on, the first of
/// them the word before, with its colours. (In a run of before that rule the
/// word before is only named over them.)
class BlitzBoard extends StatelessWidget {
  const BlitzBoard({
    super.key,
    required this.game,
    required this.run,
    required this.typing,
    required this.foot,
    this.floats = false,
    this.onLockGreens,
  });
  final RowGame game;
  final BlitzRun run;

  /// Whether a row takes the letters typed.
  final bool typing;
  final double foot;

  /// Whether what takes [foot] is words over the board. The board then ends
  /// above them, its tiles smaller if that lets all six rows show.
  final bool floats;
  final VoidCallback? onLockGreens;

  @override
  Widget build(BuildContext context) {
    final length = game.length;
    final rows = run.rows;
    // the float's words and what is under them are not the board's to use
    final under = floats ? max(0.0, foot - BoardFloat.fade) : 0.0;
    final board = LayoutBuilder(
      builder: (context, box) {
        const gap = 6.0;
        var tile = min(
          54.0,
          (box.maxWidth - 2 * 16 - gap * (length - 1)) / length,
        );
        if (floats) {
          // the line over the rows, and the edges around them
          final over = MediaQuery.textScalerOf(context).scale(20) + 31;
          final fit = (box.maxHeight - over) / blitzMisses - gap;
          tile = min(tile, max(40.0, fit));
        }
        Widget row(int r) {
          final made = r < rows.length ? rows[r] : null;
          final now = typing && r == rows.length;
          return game.gameRow(
            r,
            tile: tile,
            gap: gap,
            typing: now,
            letter: (i) => made?.$1[i] ?? (now ? game.input.slot(i) : ''),
            mark: (i) => made?.$2[i],
            seed: (i) => tileSeed(run.words.length, r, i),
            label: made != null
                ? r < run.given
                      ? tilesLabel(made.$1, made.$2)
                      : guessRowLabel(r + 1, made.$1, made.$2)
                : now
                ? typedRowLabel(game.input)
                : null,
          );
        }

        final before = run.previous;
        final given = run.given > 0;
        return game.rowBoard(
          row: rows.length,
          foot: floats ? 0 : foot,
          cover: !floats && game.canType ? game.floatHeight : 0,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Caption(
                before == null
                    ? tr.blitzFirst
                    : given
                    ? tr.blitzLast(faceOf(run.word[0]))
                    : tr.blitzPrevious(before),
                key: const ValueKey('blitz-previous'),
                textAlign: TextAlign.center,
              ),
            ),
            if (rows.isNotEmpty)
              GestureDetector(
                key: const ValueKey('greens-area'),
                behavior: HitTestBehavior.opaque,
                onDoubleTap: onLockGreens,
                child: Column(
                  children: [
                    if (given) GivenRows(child: row(0)),
                    for (var r = run.given; r < rows.length; r++) row(r),
                  ],
                ),
              ),
            for (var r = rows.length; r < blitzMisses; r++) row(r),
          ],
        );
      },
    );
    return Padding(
      padding: EdgeInsets.only(bottom: under),
      child: board,
    );
  }
}
