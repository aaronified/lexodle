import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'background.dart';
import 'daily.dart';
import 'end_summary.dart';
import 'end_word_row.dart';
import 'flip_reveal.dart';
import 'follow_row.dart';
import 'daily_intro.dart';
import 'reignite.dart';
import 'game_header.dart';
import 'game_tile.dart';
import 'game_timer.dart';
import 'l10n/tr.dart';
import 'screen_awake.dart';
import 'gesture_tip_line.dart';
import 'gesture_tips.dart';
import 'guess_input.dart';
import 'spoken.dart';
import 'swipe_clear.dart';
import 'haptics.dart';
import 'hint_pick.dart';
import 'history.dart';
import 'key_why.dart';
import 'keyboard.dart';
import 'lex.dart';
import 'lex_widgets.dart';
import 'answer_lookup.dart';
import 'app_log.dart';
import 'celebration.dart';
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'other_players.dart';
import 'players.dart' show resultOf;
import 'players_ui.dart' show LiveStrip, SignInToCompare, VersusLine, faceName;
import 'versus_game.dart';
import 'versus_table.dart';
import 'motion.dart';
import 'multi_analysis.dart';
import 'multi_review.dart';
import 'pinch_squish.dart';
import 'diy.dart' show DiyPuzzle;
import 'compare_section.dart';
import 'link_gate.dart' show gameKeyOf, sendersOf;
import 'sender_boards.dart';
import 'sender_marks.dart';
import 'puzzle.dart';
import 'share_link.dart';
import 'share_sheet.dart';
import 'resizable_panel.dart';
import 'sounds.dart';
import 'review_maths.dart' show MeasureBasics;
import 'review_text.dart';
import 'routes.dart';
import 'today_page.dart' show nextDailyOf, openNextDaily;
import 'store.dart';
import 'tiles/look.dart';
import 'tiles/reveal.dart';
import 'tiles/still.dart';
import 'tiles/view.dart';
import 'ui.dart';
import 'ui_kit.dart' show BoardFloat;
import 'wiktionary.dart';
import 'words.dart';

part 'multi_game_resume.dart';
part 'multi_game_boards.dart';
part 'multi_game_end.dart';
part 'multi_game_status.dart';

/// Duo, quartet and relay race: two or four boards that share every guess and
/// one pool of tries. A duo and a quartet play them all at once; a relay race
/// opens them one at a time.
///
/// While it is played, everything the end screen and the review need is worked
/// out in the background: the Wiktionary entry of every answer is looked up
/// and each guess is analysed as soon as it is made.
class MultiGamePage extends StatefulWidget {
  const MultiGamePage({
    super.key,
    required this.bank,
    this.random,
    this.daily,
    this.practice = false,
    this.past = false,
    this.linkKey,
    this.replay = const [],
    this.clock,
    this.limit,
    this.draw,
    this.diy,
    this.theirs,
    this.theirName,
    this.played,
    this.versus,
    this.bare = false,
  });

  /// Set for the page of a sender's game, played back from the guesses in
  /// their link: the strip to show under the bar. Nothing of that game is
  /// yours, so it has no time, medals, share or comparison.
  final PreferredSizeWidget? theirs;

  /// The friend whose game this is (with [theirs]): their name, which the
  /// review of their guesses speaks by. Null for the player's own game.
  final String? theirName;

  /// Set when a game finished on this phone is played back from its history
  /// row (see played_page.dart): its time and medals are the row's.
  final GameRow? played;
  final WordBank bank;

  /// The versus this game is: no hints, a clock of the server's when it is live,
  /// and it is told how the game goes.
  final VersusGame? versus;

  /// Only the boards of the game: no bar, no panel (another player's, in the
  /// place of yours on the page of a versus).
  final bool bare;

  /// The made puzzle this game is, when a link opened one: its link is what
  /// a share of the game sends.
  final DiyPuzzle? diy;

  /// The clock of the game's timer; tests pass their own.
  final Duration Function()? clock;

  /// The time a made puzzle allows for the whole game, counted from the first
  /// key; when it runs out the game is lost. Null: no limit.
  final Duration? limit;

  /// How the answers of a made puzzle were drawn, so that its scores are worked
  /// out under the pool the maker chose; null for the usual rule.
  final Draw? draw;

  /// Set to play the daily quartet or relay race: its four words and the fixed
  /// daily difficulty, instead of a game drawn at random.
  final DailyMulti? daily;

  /// A missed day, a puzzle made here, or a link that shows guesses: played as
  /// practice. It is listed in the history, as not scored, and nothing else is
  /// saved or counted (no streak, statistics, achievements, lex or words).
  final bool practice;

  /// The daily of an earlier day, opened from a shared link (#284): an ordinary
  /// free game, scored, listed with its date, that leaves that day's record,
  /// streak and log alone. With [practice] it is that game played back.
  final bool past;

  /// The identity of the shared game this is (see wordsGameKey), when a link
  /// opened one that is not a daily: an ordinary scored game, kept under it
  /// while it is played, and counted once on this install.
  final String? linkKey;

  /// Guesses a link carries, played at once when the page opens.
  final List<String> replay;

  /// Where the answers are drawn from; tests pass a seeded one.
  final Random? random;

  @override
  State<MultiGamePage> createState() => _MultiGamePageState();
}

class _MultiGamePageState extends State<MultiGamePage>
    with TickerProviderStateMixin {
  /// [setState], for the parts of this state that are in the other files
  /// (the boards, the status, the end, and saving and resuming).
  void _set(VoidCallback fn) => setState(fn);

  late final Random _rng = widget.random ?? Random();
  final _focus = FocusNode();

  /// The time played: from the first key until the game is over.
  late final GameTimer _timer = GameTimer(
    elapsedMs: _saveKey == null ? 0 : appState.savedElapsedMs(_saveKey!),
    now: widget.clock,
    // (a live versus runs on for both, whatever happens here)
    played: (widget.versus?.live ?? false) && widget.played == null
        ? widget.versus!.played
        : null,
  );

  late final DailyMulti? _daily = widget.daily;

  /// The identity of the shared game being played (a past day's daily, or any
  /// other from a link), or null for a game that is not one, and for one only
  /// played back or not scored.
  late final String? _linkKey = widget.practice || widget.replay.isNotEmpty
      ? null
      : widget.linkKey ??
            (widget.past && _daily != null
                ? dailyGameKey(widget.bank.language.code, mode, _daily.date)
                : null);

  /// Whether that game has counted here already: it never counts again.
  bool get _counted =>
      _linkKey != null && appState.linkGames.counted.containsKey(_linkKey);

  /// Whether this is an ordinary game whose words a link gave: it is no daily.
  bool get _asFree => widget.past || widget.linkKey != null;

  late final GameMode mode = _daily?.mode ?? appState.mode;
  late final int length;
  late final int tries;

  /// Whether the daily is drawn by the curve from the whole list (from
  /// [dailyCurveFrom]) rather than the old way: the most common [dailyAnswers]
  /// words, each equally likely. A puzzle a link carries has no date.
  late final bool _curveDaily =
      _daily != null && _daily.date.isNotEmpty && dailyUsesCurve(_daily.date);

  /// How the answers are drawn, and so the chances their scores are worked out
  /// under: the setting, the curve for a daily, equal chances for the old
  /// daily, and for a puzzle from a link the draw the link names.
  late final Draw draw = widget.draw != null
      ? widget.draw!
      : _daily == null
      ? appState.draw
      : _curveDaily
      ? Draw.sigmoid
      : Draw.equal;

  /// How many words the answers were drawn from: every word of the length, and
  /// for an old daily the most common [dailyAnswers] of them.
  late final int pool = _daily == null || _daily.date.isEmpty || _curveDaily
      ? _wordsBank.answers(length).length
      : min(dailyAnswers, _wordsBank.answers(length).length);

  /// The words a daily is drawn from: the whole list, so the day does not
  /// change (see GamePage).
  WordBank get _wordsBank =>
      _daily == null || _daily.date.isEmpty ? widget.bank : widget.bank.daily;
  late final List<String> _pool;
  late final Set<String> _letters;

  late MultiGame game;
  late final input = GuessInput(length);

  /// The line under the tries, asked when shown so it follows the language.
  String Function()? message;

  /// What the finished game earned.
  List<Achievement> unlocked = [];

  /// The streak lex this game paid for levels reached before it.
  List<LexCarry> _carried = const [];

  /// What a daily opened again, and already over, earned (see game.dart).
  Map<String, int>? _earnedPaid;
  bool _earnedHinted = false;
  Set<String> _earnedFull = const {};

  /// The hints bought in this game, what each revealed (in the same order),
  /// whether the tray of hints is open in place of the keyboard, and the board
  /// a quartet player has picked to hint at (null: the first one still live).
  var _hints = GameHints();
  final _picks = <HintPick>[];
  bool _tray = false;
  int? _picked;

  /// Fingers down on the tray, and whether it closes once they are lifted.
  int _fingers = 0;
  bool _closeOnUp = false;

  /// The toast of a hint bought while a finger still holds the tray: it shows
  /// once the tray has closed, above the keyboard that comes back.
  String? _trayToast;

  /// The analysis of each guess, begun the moment it was made.
  var _jobs = JobQueue();

  /// Writes the finished game down, while that still waits for the analysis of
  /// its guesses: leaving the page, or starting another game, loses nothing.
  VoidCallback? _toRecord;
  final _analysis = <Future<MultiLandscape>?>[];
  bool _analysisFailed = false;

  /// Counts the games begun, so work for an earlier one is ignored.
  var _epoch = 0;

  /// Whether the game was lost to its time limit.
  bool _timeUp = false;

  /// Whether this is a shared game that has counted here and has no history row
  /// to show: it opens over.
  bool _ended = false;

  /// Whether the game is over: played out, or lost to its time limit.
  bool get _over => game.over || _timeUp || _ended;

  /// Whether the time limit has run out and the game is not over yet.
  bool get _expired =>
      widget.limit != null &&
      !_over &&
      _timer.elapsedMs >= widget.limit!.inMilliseconds;

  /// The time counted for the record: a game lost to its limit took the limit.
  int get _ms => _timeUp ? widget.limit!.inMilliseconds : _timer.elapsedMs;

  void _tick() {
    try {
      if (mounted && _expired) setState(_runOut);
    } catch (e) {
      appLog.w('multi', 'time limit: ${e.runtimeType}');
    }
  }

  /// Ends the game as a loss: the time is up.
  void _runOut({bool live = true}) {
    _timeUp = true;
    message = null;
    input.clear();
    if (live) {
      Haptics.fire(Haptic.lose);
      _end.begin(won: false);
    }
    _finish();
    _end.play();
    final d = _daily;
    if (d != null && !widget.practice && !_asFree) {
      appState.saveDaily(
        widget.bank.language.code,
        d.date,
        game.guesses,
        won: false,
        mode: mode,
      );
    }
    _save();
  }

  @override
  void initState() {
    super.initState();
    unawaited(Sounds.hold(tileLook.reveals));
    length = _daily?.length ?? appState.length;
    tries = _daily?.tries ?? triesFor(mode, appState.tries);
    _pool = widget.bank.answers(length);
    _letters = widget.bank.letters(length);
    _reset();
    _resume();
    _replay();
    // a game played back has ended, however it did (its time ran out)
    if ((widget.theirs != null || widget.played != null) && !_over) {
      _ended = true;
      input.clear();
    }
    // a game opened already over shows its answers: have their entries ready
    _lookupAnswers();
    // a day played back from the history shows what it earned then
    if (widget.played case final row?) {
      _loadRow(row);
    } else if (_over &&
        widget.theirs == null &&
        widget.replay.isNotEmpty &&
        _daily != null) {
      _loadEarned(_daily.date);
    }
    // a shared game left between its last guess and its record counts now
    // (after the frame: the record tells the screens)
    if (_linkKey != null && !_counted && (_over || _expired)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (!mounted || _counted) return;
          setState(() => _expired ? _runOut(live: false) : _finish());
        } catch (e) {
          appLog.w('multi', 'could not count a game: ${e.runtimeType}');
        }
      });
    } else if (_expired) {
      // a game saved past its time limit opens over, and is recorded once
      _runOut(live: false);
    }
    // a game already over when opened shows its time frozen
    if (_over) {
      _timer.stop();
    } else {
      ScreenAwake.poke();
    }
    _timer.addListener(_tick);
    if (_over) _others.finished();
    _introduce();
  }

  /// The one-time introduction to the daily, on the first daily opened.
  void _introduce() {
    final d = _daily;
    if (d == null ||
        d.date.isEmpty ||
        widget.practice ||
        widget.past ||
        _over) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      void refocus() {
        try {
          if (mounted) _focus.requestFocus();
        } catch (e) {
          appLog.w('game', 'could not refocus: ${e.runtimeType}');
        }
      }

      // the streak is asked about before the daily starts
      await maybeShowReignite(context, d.mode, d.date, onClosed: refocus);
      if (!mounted) return;
      await maybeShowDailyIntro(context, d.mode, onClosed: refocus);
    });
  }

  /// The guesses a link carried are played at once, as if the page had been
  /// left half played. Nothing is saved or counted: it is practice.
  void _replay() {
    for (final g in widget.replay) {
      if (_over || g.length != length || !widget.bank.had(g)) {
        break;
      }
      _apply(g, restoring: true);
    }
  }

  /// The sounds and the celebration of the game's end (see [GameEnd]).
  late final _end = GameEnd(
    vsync: this,
    context: () => context,
    onChange: () {
      if (mounted) setState(() {});
    },
  );

  /// The row whose guess has just been made, while its tiles flip, and what
  /// the keys showed before it: a key takes its new colours as the tile of its
  /// letter turns. Nothing waits for the flip but the end panel, which comes
  /// when the last tile is round.
  final _flip = RowFlip();

  /// The height of the floating field over the foot of the boards (the tries,
  /// the hints bought, the pills): the boards leave that much room under them.
  double _floatH = BoardFloat.room;
  String _flipWord = '';
  Map<String, List<Mark?>>? _quadBefore;
  Map<String, Mark>? _marksBefore;

  /// One key for each row of each board, so a row keeps its tiles (and their
  /// flips) when it moves into the area of the guesses made.
  final _rowKeys = <(int, int), GlobalKey>{};

  /// The rows at rest as they were last built, each with all that it was built
  /// from (see [_board]).
  final _stillRows = <(int, int), (Object, Widget)>{};
  final _scroll = ScrollController();

  /// Keeps the rows being typed in view above what floats over the boards.
  late final _follower = RowFollower(_scroll);

  /// The shake of the row being typed when enter is refused: 0 at rest, 1 to 0.
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: Motion.nudge,
  );

  /// Begins the flip of the guess about to be made ([word]). A flip still
  /// running from the guess before is over at once: nothing queues.
  void _startFlip(String word) {
    _flip.stop();
    // a board solved by the guess before, whose flip is cut short
    _flipOver();
    _quadBefore = null;
    _marksBefore = null;
    // with nothing to turn the row is shown at once, with one sound for it
    if (Motion.off(context)) {
      Sounds.tile();
      return;
    }
    _flipWord = word;
    if (mode == GameMode.relay && game.active != null) {
      _marksBefore = {
        ..._greyKeys,
        ..._ruledOutKeys,
        ...game.marksOf(game.active!),
      };
    } else {
      _quadBefore = _quadMarks;
    }
    _flip.start(
      game.guesses.length,
      length,
      onChange: () {
        if (!mounted) return;
        // (a tile has just shown its colour)
        // (a styled tile sounds for itself, see FlipReveal)
        if (_flip.running && tileLook.bare) Sounds.tile();
        // (while it turns only the keys change, and they listen to it)
        if (_flip.running) return;
        setState(() {
          _quadBefore = null;
          _marksBefore = null;
        });
        _flipOver();
      },
    );
  }

  /// The boards the last guess solved, until its row has turned.
  List<(int, int)> _solvedNow = const [];

  /// What waits for the last tile: the burst and the click of a board solved,
  /// or the end of the game.
  void _flipOver() {
    try {
      final solved = _solvedNow;
      _solvedNow = const [];
      if (solved.isNotEmpty) {
        Sounds.hint();
        for (final at in solved) {
          final key = _rowKeys[at];
          if (key != null) burstFrom(key);
        }
      }
      _end.play();
    } catch (e) {
      appLog.w('multi', 'could not celebrate: ${e.runtimeType}');
    }
  }

  /// What the keys show while a row flips: [before] (what they showed before
  /// the guess), with the keys of the letters whose tiles have turned as they
  /// are [now].
  Map<String, T> _keysSoFar<T>(Map<String, T>? before, Map<String, T> now) {
    if (before == null || !_flip.running) return now;
    try {
      final shown = Map.of(before);
      for (var i = 0; i < _flip.turned && i < _flipWord.length; i++) {
        final k = _flipWord[i];
        final v = now[k];
        if (v == null) {
          shown.remove(k);
        } else {
          shown[k] = v;
        }
      }
      return shown;
    } catch (e) {
      appLog.w('flip', 'could not colour the keys ${e.runtimeType}');
      return now;
    }
  }

  /// Shakes the row being typed a little, to the side, for a refused enter.
  void _shakeRow() {
    if (!Motion.off(context)) _nudge.forward(from: 0);
  }

  /// Whether the word typed (every letter in) is not in the list: its tiles
  /// go red, as the enter that follows will refuse it.
  bool get _typedUnknown {
    try {
      if (!input.complete) return false;
      final word = widget.bank.resolve(
        input.word,
        answers: [for (final b in game.boards) b.answer],
      );
      // a word added to the list for this game (an answer not in the list)
      // is red like any other word not in the list: it must not stand out
      return !game.guesses.contains(word) &&
          (!widget.bank.valid.contains(word) ||
              widget.bank.added.contains(word));
    } catch (e) {
      appLog.w('multi', 'could not check the typed word ${e.runtimeType}');
      return false;
    }
  }

  /// The messenger the game's toasts (a hint bought) go to, kept to clear them
  /// when the game ends or is left: a toast must not outlive its game.
  ScaffoldMessengerState? _messenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.maybeOf(context);
  }

  /// Takes the game's toasts away (after the frame, never while building).
  void _clearToasts() {
    final m = _messenger;
    if (m == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        m.clearSnackBars();
      } catch (e) {
        appLog.w('toast', 'could not clear the toasts ${e.runtimeType}');
      }
    });
  }

  @override
  void dispose() {
    _clearToasts();
    for (final l in _looks) {
      l.stop();
    }
    // (a finished game not yet written needs its analysis: see _toRecord)
    if (_toRecord == null) _jobs.close();
    _follower.dispose();
    _scroll.dispose();
    _timer.removeListener(_tick);
    _timer.dispose();
    ScreenAwake.release();
    _nudge.dispose();
    _end.dispose();
    _others.dispose();
    _table?.dispose();
    _flip.stop();
    _focus.dispose();
    super.dispose();
  }

  /// The replay of free play: a new game, its time from zero.
  void _replayFree() {
    // the game before, if it still waits for its analysis, is written first,
    // with what is known of it and while its time still stands
    final record = _toRecord;
    _toRecord = null;
    record?.call();
    // the senders were of the game before
    _sendersGone = true;
    try {
      _timer.reset();
    } catch (e) {
      appLog.w('timer', 'could not reset the time: ${e.runtimeType}');
    }
    setState(_reset);
  }

  void _reset({List<String>? answers}) {
    _end.reset();
    _solvedNow = const [];
    for (final l in _looks) {
      l.stop();
    }
    _looks = [];
    _solvedLooked.clear();
    _jobs.close(); // work on the last game's guesses is no longer wanted
    _jobs = JobQueue();
    _analysis.clear();
    _analysisFailed = false;
    _epoch++;
    _hints = GameHints();
    _picks.clear();
    _tray = false;
    _picked = null;
    _fingers = 0;
    _closeOnUp = false;
    _trayToast = null;
    unlocked = [];
    _carried = const [];
    _timeUp = false;
    _practiceListed = false;
    game = MultiGame(
      plain: widget.bank.language.code == 'en',
      mode,
      answers ??
          _daily?.answers ??
          chooseTargets(
            _pool,
            widget.bank.drawWeights(length, draw),
            mode.boards,
            appState.share,
            _rng,
          ),
      tries,
      words: widget.bank.guessable(length),
      possible: _daily == null || _daily.date.isEmpty || _curveDaily
          ? (widget.bank.narrowed ? _pool : null)
          : _wordsBank.answers(length).take(dailyAnswers).toList(),
      provisional: analyseWhilePlaying,
      weights: _law,
    );
    input.clear();
    message = null;
  }

  void _type(String ch) {
    if (_over) return;
    _timer.start();
    ScreenAwake.poke();
    setState(() {
      if (input.type(ch, _letters) >= 0) message = null;
    });
    _save();
  }

  void _back() {
    if (_over) return;
    ScreenAwake.poke();
    setState(() {
      if (input.back() >= 0) message = null;
    });
    _save();
  }

  final _shift = ShiftTap();

  /// Shift locks the letter under the cursor, or unlocks it.
  void _toggleLockAtCursor() {
    if (_over) return;
    setState(() => input.toggleLock(input.cursor));
    Haptics.lockToggled(locked: input.isLocked(input.cursor));
    _save();
  }

  void _select(int i) {
    if (_over) return;
    setState(() {
      // a second tap on a tile locks its letter, or lets it go
      if (input.tap(i)) {
        Haptics.lockToggled(locked: input.isLocked(i));
        appState.gestureUsed(Gesture.lockTile);
      }
    });
    _save();
  }

  /// A double tap on the submitted guesses of board [b] locks every green found
  /// on it, replacing the locks the player had set. A double tap on the green
  /// hints bought for it (the strip under the boards) does the same with their
  /// letters added (see GamePage's).
  void _lockGreens(int b, {bool hints = false}) {
    if (_over || !game.isLive(b)) return;
    final marks = game.boards[b].marks;
    final greens = <(int, String)>[
      for (var r = 0; r < marks.length; r++)
        for (var i = 0; i < length; i++)
          if (marks[r][i] == Mark.correct) (i, game.guesses[r][i]),
      if (hints)
        for (final h in _picks)
          if (h.board == b && h.kind == HintKind.green) (h.pos, h.letter),
    ];
    setState(() => input.lockAll(greens));
    appState.gestureUsed(Gesture.lockGreens);
    Haptics.fire(Haptic.lock);
    _save();
    showToast(
      context,
      greens.isEmpty ? tr.gameNoLettersToLock : tr.gameLockedLetters,
    );
  }

  /// Erases the row being typed (a swipe from right to left over it, or shift
  /// and backspace).
  void _clearRow() {
    if (_over) return;
    setState(() {
      if (input.clearTyped()) Haptics.fire(Haptic.erase);
    });
    _save();
  }

  void _move(int by) {
    if (_over) return;
    setState(() => input.move(by));
    _save();
  }

  void _submit() {
    if (_over) return;
    ScreenAwake.poke();
    if (!input.complete) {
      Haptics.fire(Haptic.reject);
      Sounds.reject();
      _shakeRow();
      setState(
        () => message = input.hasBlank
            ? () => tr.gameFillBlanks
            : () => tr.gameNeedLetters(length),
      );
      return;
    }
    final word = widget.bank.resolve(
      input.word,
      answers: [for (final b in game.boards) b.answer],
    );
    if (game.guesses.contains(word)) {
      Sounds.reject();
      _shakeRow();
      setState(() => message = () => tr.gameAlreadyGuessed);
      return;
    }
    if (!widget.bank.valid.contains(word)) {
      Haptics.fire(Haptic.reject);
      Sounds.reject();
      _shakeRow();
      setState(() => message = () => tr.gameNotInWordList);
      return;
    }
    setState(() => _apply(word));
  }

  /// The time the game had counted when each guess was made, in milliseconds
  /// (null for one replayed from a save that did not keep it).
  final _stepEnds = <int?>[];

  /// How long step [i] took: from the guess before it, or the start.
  int? _stepMs(int i) {
    if (i >= _stepEnds.length) return null;
    final end = _stepEnds[i];
    final start = i == 0 ? 0 : _stepEnds[i - 1];
    if (end == null || start == null || end < start) return null;
    return end - start;
  }

  /// Plays [word], which has been checked. [restoring] replays a saved daily
  /// guess: it is not saved or recorded again.
  void _apply(String word, {bool restoring = false}) {
    final solvedBefore = game.solvedCount;
    final open = [
      for (var i = 0; i < game.boards.length; i++)
        if (!game.boards[i].solved) i,
    ];
    if (!restoring) _startFlip(word);
    final active = mode == GameMode.relay ? game.active : null;
    game.guess(word);
    // (a board out of play has no colours in this row)
    widget.versus?.row(
      game.guesses.length - 1,
      [
        for (final (i, b) in game.boards.indexed)
          open.contains(i) && (active == null || i == active)
              ? b.marks.last.map(colourCode).join()
              : colourCode(null) * length,
      ].join('|'),
      word,
    );
    // (the game going on; its end has a celebration of its own)
    if (!restoring && !game.over) {
      _solvedNow = [
        for (final i in open)
          if (game.boards[i].solved) (i, game.boards[i].solvedAt!),
      ];
    }
    _stepEnds.add(restoring ? null : _timer.elapsedMs);
    _lookAheadSoon();
    // nothing is kept once the game is over: no letter stays locked. Nor in a
    // relay race when a target is solved: the next one is a new word, and the
    // locks were for the last. In a quartet the same, when a board is solved
    if (game.over || game.solvedCount > solvedBefore) {
      input.clear();
    } else {
      input.next();
    }
    message = null;
    // analyse this guess in the background, at once: the best real split on
    // each board (for the skill) and the picks of the review
    final index = game.steps.length - 1;
    final step = game.steps[index];
    final epoch = _epoch;
    // (nothing is said of the scores of a game whose boards alone show)
    if (analyseWhilePlaying && !widget.bare) {
      final job = _jobs.add(() async {
        await _flip.rest();
        return analyseMulti(
          step.liveBefore,
          widget.bank.guessable(length),
          weights: _law,
        );
      });
      _analysis.add(job);
      job.then<void>(
        (land) {
          if (epoch != _epoch) return;
          void put() =>
              game.steps[index] = game.steps[index].withBests(land.bests);
          // (a page already left still writes the game with its skill)
          mounted ? setState(put) : put();
        },
        onError: (Object e) {
          appLog.w('multi', 'could not analyse a guess: ${e.runtimeType}');
          if (epoch == _epoch) _analysisFailed = true;
        },
      );
    } else {
      _analysis.add(null);
    }
    if (!restoring) _save();
    final d = _daily;
    if (d != null && !restoring && !widget.practice && !_asFree) {
      appState.saveDaily(
        widget.bank.language.code,
        d.date,
        game.guesses,
        won: game.over ? game.won : null,
        mode: mode,
      );
    }
    if (game.over && !restoring) {
      Haptics.fire(game.won ? Haptic.win : Haptic.lose);
      _end.begin(won: game.won);
      _finish();
    }
    // (with a flip running it follows the last tile)
    if (!restoring && !_flip.running) _flipOver();
  }

  /// The mean luck of the guesses so far, or null with none.
  double? get _luck => game.steps.isEmpty
      ? null
      : game.steps.map((s) => s.luck).reduce((a, b) => a + b) /
            game.steps.length;

  /// The mean risk of the guesses that had a choice, or null with none.
  double? get _risk {
    final ks = [
      for (final s in game.steps)
        if (s.risk != null) s.risk!,
    ];
    return ks.isEmpty ? null : ks.reduce((a, b) => a + b) / ks.length;
  }

  /// Whether this practice game is already in the history (it is there once).
  bool _practiceListed = false;

  /// Writes the finished practice game to the history, marked as not scored
  /// (see GamePage's): nothing that scores reads it. A link that carried
  /// guesses is someone else's game, and is not written.
  void _listPractice() {
    if (_practiceListed || widget.replay.isNotEmpty) return;
    _practiceListed = true;
    try {
      appState.recordHistory(
        lang: widget.bank.language.code,
        mode: mode,
        length: length,
        tries: tries,
        pool: pool,
        draw: draw,
        answers: [for (final b in game.boards) b.answer],
        won: game.won,
        guesses: [
          for (var i = 0; i < game.steps.length; i++)
            GuessRow(
              game: 0,
              n: i,
              word: game.guesses[i],
              skill: game.steps[i].skill,
              luck: game.steps[i].luck,
              risk: game.steps[i].risk,
              ms: _stepMs(i),
            ),
        ],
        ms: _ms,
        unscored: true,
        // a past daily played as practice keeps its date (see GamePage)
        daily: _daily?.date ?? '',
      );
    } catch (e) {
      appLog.w('multi', 'could not list a practice game: ${e.runtimeType}');
    }
  }

  /// The finished game counts towards the achievements of its mode. Skill is
  /// final only once every guess has been analysed, so that is waited for.
  /// Looks the answers up, once the game is over. A lookup names the word in
  /// its address, so before that only a solved board's answer is looked up
  /// (see [_lookupSolved]): one still hidden would show to anyone who watches
  /// the requests.
  void _lookupAnswers() {
    if (!_over || !prefetchDefinitions) return;
    final lang = widget.bank.language;
    for (var i = 0; i < game.boards.length; i++) {
      final b = game.boards[i];
      if (i < _looks.length) {
        _looks[i].finish(b.answer);
      } else {
        Wiktionary.shared.prefetch(b.answer, lang.code, lang.wikt);
      }
    }
  }

  /// One look-ahead per board (see [AnswerLookup]): each looks up only the
  /// words that the clues of its board still allow.
  var _looks = <AnswerLookup>[];
  Set<String>? _answerSet;

  /// The boards whose answers were looked up as they were solved.
  final _solvedLooked = <int>{};

  /// Board [i] is solved, so its answer is on the screen: its entry is fetched
  /// now, ahead of the speculative words. A root word of it that is another
  /// board's hidden answer waits for the end.
  void _lookupSolved(int i) {
    if (!_solvedLooked.add(i)) return;
    final hidden = {
      for (final b in game.boards)
        if (!b.solved) b.answer.toLowerCase(),
    };
    _looks[i].finish(game.boards[i].answer, without: hidden);
  }

  /// The look-ahead once the row has turned: nothing but the tiles is worked
  /// on while they move.
  void _lookAheadSoon() {
    if (!_flip.running) return _lookAhead();
    final epoch = _epoch;
    _flip.rest().then<void>((_) {
      if (mounted && epoch == _epoch) _lookAhead();
    });
  }

  void _lookAhead() {
    if (!prefetchDefinitions || _over || widget.theirs != null) return;
    try {
      final lang = widget.bank.language;
      if (_looks.length != game.boards.length) {
        for (final l in _looks) {
          l.stop();
        }
        _looks = [
          for (final _ in game.boards) AnswerLookup(lang.code, lang.wikt),
        ];
      }
      final answers = _answerSet ??= widget.bank.answers(length).toSet();
      for (var i = 0; i < game.boards.length; i++) {
        if (game.boards[i].solved) {
          _lookupSolved(i);
          continue;
        }
        if (i >= game.eligible.length) continue;
        _looks[i].offer(game.eligible[i].where(answers.contains));
      }
    } catch (e) {
      appLog.w('game', 'look-ahead failed: ${e.runtimeType}');
    }
  }

  void _finish() {
    _lookupAnswers();
    _timer.stop();
    ScreenAwake.release();
    _clearToasts();
    // practice is listed in the history and nothing else
    if (widget.practice) {
      _listPractice();
      return;
    }
    widget.versus?.ended(List.of(game.guesses), won: game.won);
    final epoch = _epoch;
    void record() {
      // (the same link can be open twice: it counts once)
      if (_counted) return;
      final d = _daily;
      final extra = _playedExtra();
      if (d != null && !_asFree) {
        players.note(
          dailyGameKey(widget.bank.language.code, mode, d.date),
          extra,
        );
      }
      final code = widget.bank.language.code;
      final result = GameResult(
        lang: code,
        length: length,
        tries: tries,
        used: game.guesses.length,
        won: game.won,
        pool: pool,
        mode: mode,
        skills: [for (final s in game.steps) s.skill],
        luck: _luck,
        risk: _risk,
        ms: _ms,
        freeRides: game.freeRides,
        lateSingles: game.lateSingles,
        daily: d != null && !_asFree,
        hints: _hints.kinds,
      );
      // a step's skill and luck are the means over the boards it was made for;
      // a quartet or relay race has no daring or pool sizes of its own
      // (a shared game that ran out of time before any guess has nothing to
      // review; any other keeps its row in the history)
      final savedId = game.guesses.isEmpty && _linkKey != null
          ? null
          : appState.recordHistory(
              lang: widget.bank.language.code,
              mode: mode,
              length: length,
              tries: tries,
              pool: pool,
              draw: draw,
              answers: [for (final b in game.boards) b.answer],
              won: game.won,
              guesses: [
                for (var i = 0; i < game.steps.length; i++)
                  GuessRow(
                    game: 0,
                    n: i,
                    word: game.guesses[i],
                    skill: game.steps[i].skill,
                    luck: game.steps[i].luck,
                    risk: game.steps[i].risk,
                    ms: _stepMs(i),
                  ),
              ],
              daily: d?.date ?? '',
              ms: _ms,
              hinted: _hints.kinds.isNotEmpty,
              past: widget.past,
            );
      final streak = d == null || _asFree
          ? 0
          : appState.recordDaily(
              d.date,
              result.dailyTier,
              lang: code,
              mode: mode,
            );
      unlocked = topLevels(
        appState.recordGame(
          GameResult(
            lang: code,
            length: length,
            tries: tries,
            used: game.guesses.length,
            won: game.won,
            pool: pool,
            mode: mode,
            skills: [for (final s in game.steps) s.skill],
            luck: _luck,
            risk: _risk,
            ms: _ms,
            freeRides: game.freeRides,
            lateSingles: game.lateSingles,
            daily: d != null && !_asFree,
            date: _asFree ? '' : d?.date ?? '',
            dailyStreak: streak,
            hints: _hints.kinds,
          ),
        ),
      );
      _carried = List.of(appState.lex.lastCarried);
      // (a page already left has no toast to show)
      if (mounted) _end.medals(unlocked, appState.lex.lastPaid);
      // what it earned stays with the game in the history
      if (savedId != null) appState.markEarned(savedId, unlocked);
      // (a game with no guess in it went as it ended: see VersusGame.ended)
      if (appState.history.byId(savedId ?? 0) case final row?) {
        widget.versus?.recorded(
          resultOf(row, appState.history.guessesOf(row.id), extra: extra),
        );
      }
      if (_linkKey case final link?) {
        appState.countLinkGame(link, savedId);
        _save();
      }
      if (mounted && unlocked.isNotEmpty) {
        // after the knocks of the win, or the buzz of the loss, are over
        Haptics.fireLater(Haptic.reward, const Duration(milliseconds: 600));
      }
    }

    final pending = _analysis.nonNulls.toList();
    if (pending.isEmpty) {
      record();
      return;
    }
    void done() {
      // (written already, as another game began: see _replayFree)
      if (_toRecord != record || epoch != _epoch) return;
      _toRecord = null;
      mounted ? setState(record) : record();
    }

    _toRecord = record;
    Future.wait(pending).then<void>((_) => done(), onError: (_) => done());
  }

  /// The law the answers were drawn by, as weights; null for equal chances.
  Map<String, int>? get _law => widget.bank.law(length, draw);

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (_shift.tapped(e)) {
      _toggleLockAtCursor();
      return KeyEventResult.handled;
    }
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter) {
      _submit();
    } else if (e.logicalKey == LogicalKeyboardKey.backspace ||
        e.logicalKey == LogicalKeyboardKey.delete) {
      if (HardwareKeyboard.instance.isShiftPressed) {
        _clearRow();
      } else {
        _back();
      }
    } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _move(-1);
    } else if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _move(1);
    } else if (e.character != null) {
      _type(e.character!.toLowerCase());
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  /// The app bar of the build before, kept while nothing in it has changed.
  final _bar = GameBarReuse();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (widget.bare) {
      return PinchSquish(mode: mode, builder: (_) => _boards(c));
    }
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: Scaffold(
        appBar: _bar(
          context,
          language: widget.bank.language,
          mode: mode,
          daily: _daily?.date.isNotEmpty ?? false,
          text: gameTitleText(
            date: _daily?.date ?? '',
            length: length,
            tries: tries,
          ),
          // the rules while playing; once the end sheet is up, its share in
          // their place (both do not fit a small phone, #300). A game with
          // nothing to share keeps the rules
          onShare: _panelUp && _shareLink != null ? _share : null,
          // the people who sent this game by link (#284)
          bottom: widget.theirs ?? _strip(),
        ),
        // a tap during the hop of a win brings the end panel at once
        body: Listener(
          behavior: HitTestBehavior.translucent,
          onPointerDown: (_) => _end.release(),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Stack(
                  children: [
                    Column(
                      children: [
                        // the tries left and the pills float over the foot of the
                        // boards, which run on beneath them (see [_boards]'
                        // padding); the panel is drawn over them too, so
                        // lowering it shows them
                        Expanded(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              VersusBoards(
                                table: _table,
                                up: _panelUp,
                                page: _boardsOf,
                                child: PinchSquish(
                                  mode: mode,
                                  builder: (_) => _boards(c),
                                ),
                              ),
                              if (!_over && !_trayOpen)
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  // (its clock ticks each second)
                                  child: RepaintBoundary(child: _floating(c)),
                                ),
                            ],
                          ),
                        ),
                        if (!_over && _trayOpen) ...[
                          Center(child: _status(c)),
                          _trayView(c),
                        ],
                        if (!_over && !_trayOpen)
                          RepaintBoundary(
                            child: ListenableBuilder(
                              listenable: _flip,
                              builder: (_, _) => _keyboard(),
                            ),
                          ),
                        const SizedBox(height: 12),
                      ],
                    ),
                    if (_panelUp) Positioned.fill(child: _overPanel(c)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The tiles of the build before, each kept while it is the same (a letter
  /// typed pops its tile; a tile turns over when its mark comes or changes,
  /// after its delay).
  final _tileReuse = GameTileReuse();

  /// The keyboard of the build before, kept while its keys are the same.
  final _keyboardReuse = KeyboardReuse();

  /// Who sent this game by link, kept when the link was opened (#284).
  /// With them the friends who played the same daily, or the players of the
  /// versus.
  late final OtherPlayers _others =
      (widget.theirs != null
            ? OtherPlayers.none()
            : OtherPlayers(
                lang: widget.bank.language.code,
                mode: mode,
                date: _asFree ? '' : _daily?.date ?? '',
                versus: widget.versus,
                linked: () => sendersOf(
                  widget.linkKey ??
                      gameKeyOf(
                        lang: widget.bank.language.code,
                        mode: mode,
                        date: _daily?.date ?? '',
                        length: length,
                        tries: tries,
                        answers: [for (final b in game.boards) b.answer],
                      ),
                ),
              ))
        ..addListener(() {
          if (mounted) setState(() {});
        });

  bool _sendersGone = false;

  /// Who plays this versus, and whose boards are on show once it is over here.
  late final VersusTable? _table = switch (widget.versus) {
    final v? => VersusTable(
      v,
      bank: widget.bank,
      answers: [for (final b in game.boards) b.answer],
      length: length,
      tries: tries,
      draw: draw,
      mine: () => (
        boards: [for (final b in game.boards) b.marks],
        score: game.won ? game.guesses.length : null,
      ),
    ),
    _ => null,
  };
}
