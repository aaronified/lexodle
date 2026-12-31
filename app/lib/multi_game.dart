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
import 'game_timer.dart';
import 'l10n/tr.dart';
import 'screen_awake.dart';
import 'gesture_tip_line.dart';
import 'gesture_tips.dart';
import 'guess_input.dart';
import 'help.dart';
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
import 'unkept.dart';
import 'ui.dart';
import 'ui_kit.dart' show BoardFloat;
import 'wiktionary.dart';
import 'words.dart';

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

  /// A daily left half played, or finished, comes back as it was, so that
  /// closing the page cannot reroll it. Nothing is recorded again: the game was
  /// counted when it ended.
  /// A daily opened again after it was played shows what it earned, from the
  /// history row kept with it.
  void _loadEarned(String date) {
    try {
      final row = appState.history.dailyRow(
        date,
        widget.bank.language.code,
        mode,
        past: widget.past,
      );
      if (row != null) _loadRow(row);
    } catch (e) {
      appLog.w('game', 'earned: ${e.runtimeType}');
    }
  }

  /// What the history [row] of this game kept: medals and times.
  void _loadRow(GameRow row) {
    try {
      unlocked = earnedFrom(row.earned);
      _carried = const [];
      _earnedPaid = paidFrom(row.earned);
      _earnedHinted = row.hinted;
      _earnedFull = fullFrom(row.earned);
      final ms = row.ms;
      if (ms != null) _timer.restore(ms);
      final limit = widget.limit;
      _timeUp =
          limit != null && !row.won && ms != null && ms >= limit.inMilliseconds;
      // the time of each step, from the rows kept with the game
      final rows = [...appState.history.guessesOf(row.id)]
        ..sort((x, y) => x.n.compareTo(y.n));
      if (rows.length == _stepEnds.length) {
        var t = 0;
        for (var i = 0; i < rows.length; i++) {
          final m = rows[i].ms;
          if (m == null) {
            _stepEnds[i] = null;
          } else {
            t += m;
            _stepEnds[i] = t;
          }
        }
      }
    } catch (e) {
      appLog.w('game', 'earned: ${e.runtimeType}');
    }
  }

  void _resume() {
    final key = _saveKey;
    if (key == null) return;
    final d = _daily;
    final extra = appState.progressFor(key);
    List<String> saved;
    if (d != null && _linkKey != null) {
      // one that has counted opens over: it is not played twice
      if (_counted) {
        final limit = widget.limit;
        _ended = true;
        _timeUp = limit != null && _timer.elapsedMs >= limit.inMilliseconds;
        return;
      }
      // (never the day's own save, played or half played)
      if (extra == null) return;
      try {
        saved = [for (final g in extra['g'] as List) g as String];
      } catch (e) {
        appLog.w('multi', 'saved shared game: ${e.runtimeType}');
        return;
      }
    } else if (d != null) {
      saved =
          appState.dailyFor(widget.bank.language.code, d.date, mode)?.guesses ??
          const [];
    } else {
      // any other game comes back with the words it was drawn with
      final a = extra == null ? null : _savedAnswers(extra);
      if (extra == null ||
          a == null ||
          a.length != mode.boards ||
          a.any((w) => w is! String || w.length != length)) {
        return;
      }
      _reset(answers: [for (final w in a) w as String]);
      saved = [for (final g in extra['g'] ?? []) g as String];
    }
    for (final g in saved) {
      // a damaged save stops the replay rather than breaking the game
      if (_over || g.length != length || !widget.bank.had(g)) {
        break;
      }
      _apply(g, restoring: true);
    }
    // the time of each step, as it was saved
    try {
      final sm = extra?['sm'];
      if (sm is List && sm.length == _stepEnds.length) {
        for (var i = 0; i < sm.length; i++) {
          _stepEnds[i] = sm[i] is int ? sm[i] as int : null;
        }
      }
    } catch (e) {
      appLog.w('multi', 'step times: ${e.runtimeType}');
    }
    if (_over && d != null && _linkKey == null) _loadEarned(d.date);
    if (extra == null) return;
    // the hints bought are back, not paid for again (a finished game shows
    // them on its boards and in its summary)
    final back = hintsFromJson(
      extra['hints'],
      boards: mode.boards,
      length: length,
      letters: _letters,
    );
    if (back.isNotEmpty) {
      _picks
        ..clear()
        ..addAll(back);
      if (!_over || _linkKey != null) {
        _hints = restoreHints(back, guesses: game.guesses.length);
      }
    }
    if (_over) return;
    // the row, its locks and its cursor as they were left
    try {
      final inp = extra['in'];
      if (inp is Map) input.restore(inp.cast<String, dynamic>());
    } catch (e) {
      appLog.w(
        'multi',
        'the saved input could not be restored: ${e.runtimeType}',
      );
    }
  }

  /// The words a game that is not a daily was saved with: hashed (`ah`), or in
  /// plain (`a`) when an older version saved them (they are saved hashed at the
  /// next save). Null when there are none, or one is no longer in the list.
  List<Object?>? _savedAnswers(Map<String, dynamic> extra) {
    try {
      final h = extra['ah'];
      if (h is List) {
        final w = savedAnswersIn(_pool, [for (final x in h) x as String]);
        if (w == null) appLog.w('multi', 'saved answer not in the list');
        return w;
      }
      final a = extra['a'];
      return a is List ? a : null;
    } catch (e) {
      appLog.w('multi', 'saved answers: ${e.runtimeType}');
      return null;
    }
  }

  /// Where this game is kept while it is played, or null when it is not kept (a
  /// practice, a puzzle from a link).
  String? get _saveKey {
    if (widget.practice || widget.replay.isNotEmpty) return null;
    final lang = widget.bank.language.code;
    final link = _linkKey;
    if (link != null) {
      // (a past day's puzzle is kept apart from the day's own save)
      return widget.past ? 'f|$lang|${_daily!.date}|${mode.name}' : 'f|$link';
    }
    final d = _daily;
    if (d != null) {
      if (d.date.isEmpty) return null;
      return 'd|$lang|${d.date}|${mode.name}';
    }
    return 'p|$lang|${mode.name}|$length|$tries';
  }

  /// Keeps the game as it stands, to be resumed; a finished game is not kept.
  void _save() {
    widget.versus?.typed(
      [
        for (var i = 0; i < length; i++)
          if (input.isLetter(i)) i,
      ].length,
    );
    final key = _saveKey;
    if (key == null) return;
    if (_counted) {
      // it opens again from the history; one with no guess made has nothing
      // there, and keeps what it ended with
      if (game.guesses.isEmpty && _over) {
        appState.saveProgress(key, {'g': const <String>[]}, ms: _ms);
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // (a shared game over but not yet counted is kept whole, to be counted)
    if (_over && _linkKey == null) {
      // a daily keeps the hints bought, to show them on its boards again
      final d = _daily;
      if (d != null && d.date.isNotEmpty && _picks.isNotEmpty) {
        appState.saveProgress(key, {'hints': hintsToJson(_picks)});
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // the words of a game that is not a daily are kept hashed, so they cannot
    // be read in the saved data; a daily needs none (drawn from the date)
    List<String>? hashed;
    if (_daily == null) {
      try {
        hashed = [for (final b in game.boards) savedAnswerHash(b.answer)];
      } catch (e) {
        appLog.w('multi', 'could not hash the answers: ${e.runtimeType}');
      }
    }
    appState.saveProgress(key, {
      'ah': ?hashed,
      'g': game.guesses,
      'in': input.toJson(),
      if (_picks.isNotEmpty) 'hints': hintsToJson(_picks),
      'sm': _stepEnds,
    }, ms: _timer.elapsedMs);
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
    if (_practiceListed || widget.replay.isNotEmpty || widget.bank.adult) {
      return;
    }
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
      if (widget.bank.adult) {
        endUnkept(
          widget.bank,
          mode: mode,
          length: length,
          tries: tries,
          answers: [for (final b in game.boards) b.answer],
          won: game.won,
          guesses: [
            for (final (i, s) in game.steps.indexed)
              GuessRow(
                game: 0,
                n: i,
                word: game.guesses[i],
                skill: s.skill,
                luck: s.luck,
                risk: s.risk,
              ),
          ],
          extra: extra,
          versus: widget.versus,
          linkKey: _linkKey,
        );
        _save();
        return;
      }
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

  MultiRecord _record() => MultiRecord(
    bank: widget.bank,
    mode: mode,
    length: length,
    tries: tries,
    answers: [for (final b in game.boards) b.answer],
    guesses: List.of(game.guesses),
    steps: List.of(game.steps),
    won: game.won,
    weights: _law,
    analysis: List.of(_analysis),
    kind: drawKindOf(draw, daily: _daily?.date ?? ''),
    daily: _daily != null && _daily.date.isNotEmpty,
    ms: _over && _timed ? _ms : null,
    // (a friend's guesses were replayed, not played: no step has a time)
    stepMs: widget.theirs != null
        ? const []
        : [for (var i = 0; i < game.steps.length; i++) _stepMs(i)],
    unscored:
        widget.played?.unscored ??
        (widget.theirs == null && widget.practice && !widget.past),
    theirName: widget.theirs == null ? null : widget.theirName,
  );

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
        appBar: AppBar(
          actions: [
            // the rules while playing; once the end sheet is up, its share in
            // their place (both do not fit a small phone, #300). A game with
            // nothing to share keeps the rules
            if (_panelUp && _shareLink != null)
              HeaderShareButton(onTap: _share)
            else
              ModeHelpButton(
                mode: mode,
                daily: _daily != null && _daily.date.isNotEmpty,
              ),
          ],
          // the people who sent this game by link (#284)
          bottom: widget.theirs ?? _strip(),
          centerTitle: true,
          title: gameTitle(
            context,
            language: widget.bank.language,
            mode: mode,
            daily: _daily?.date.isNotEmpty ?? false,
            text: gameTitleText(
              date: _daily?.date ?? '',
              length: length,
              tries: tries,
            ),
          ),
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

  Widget _status(ColorScheme c) {
    if (message case final said?) {
      return Text(said(), style: TextStyle(color: c.error));
    }
    if (_over) return const SizedBox();
    final n = tries - game.guesses.length;
    final left = tr.gameTriesLeft(n);
    final a = game.active;
    // a screen reader says it again when it changes
    return Semantics(
      container: true,
      liveRegion: true,
      child: Caption(
        a == null
            ? '${tr.gameBoardsSolved(game.solvedCount, mode.boards)} · $left'
            : '${tr.gameWordOfBoards(a + 1, mode.boards)} · $left',
      ),
    );
  }

  Widget _boards(ColorScheme c) {
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 3.0;
        final boardWidth = (box.maxWidth - 32 - 14) / 2;
        final tile = min(40.0, (boardWidth - gap * (length - 1)) / length);
        // the left board of a pair carries the senders' marks in the gap
        final between =
            box.maxWidth - 22 - 2 * (tile * length + gap * (length - 1));
        Widget board(int i) => _board(
          c,
          i,
          tile,
          gap,
          markGap: i.isEven && i + 1 < mode.boards && !_marks.isEmpty
              ? between
              : null,
        );
        // the rows being typed stay above the tries left and the pills
        _follower.follow(
          (
            game.guesses.length,
            input.slots.join(','),
            _floatH,
            box.maxHeight,
            _over,
            game.active,
          ),
          // (before the first guess the boards are left at the top: the letters
          // show on the upper boards)
          rows: () => [
            if (!_over && game.guesses.isNotEmpty)
              for (var i = 0; i < mode.boards; i++)
                if (game.isLive(i)) _rowKeys[(i, game.guesses.length)],
          ],
          cover: _trayOpen ? 0 : _floatH,
          animate: !Motion.off(context),
          // the guess flips first: the view moves on a little after
          turn: game.guesses.length,
          typed: input.slots.join(','),
          hold: _flip.running
              ? Flips.rowTime(length) + RowFollower.pause
              : Duration.zero,
        );
        return SingleChildScrollView(
          key: const ValueKey('boards-scroll'),
          controller: _scroll,
          // when the game is over the end panel covers the lower half: room
          // under the last board so it can be scrolled above it
          padding: EdgeInsets.fromLTRB(
            11,
            8,
            11,
            8 +
                (_over
                    ? ResizablePanel.restHeight(context)
                    : (_trayOpen ? 0 : _floatH)),
          ),
          child: PinchWheel(
            mode: mode,
            child: StillBoards(
              child: Column(
                children: [
                  for (var row = 0; row < mode.boards; row += 2)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          board(row),
                          if (row + 1 < mode.boards) board(row + 1),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _board(
    ColorScheme c,
    int i,
    double tile,
    double gap, {
    double? markGap,
  }) {
    final b = game.boards[i];
    final live = game.isLive(i);
    final locked = game.isLocked(i);
    // a finished game: the bulbs of the board's hints on the row that solved it
    final bulbs = _over && b.solved
        ? hintBulbs(b.answer, [
            for (final h in _picks)
              if (h.board == i) h,
          ])
        : const <int, HintKind>{};
    // a board that waits fades its rows, all as one, but one by one where there
    // are marks beside them, which do not fade; its caption takes a grey that
    // still reads in place of fading (#307). Each row is a layer of its own, so
    // that one can change without the others being painted
    Widget dim(Widget child) =>
        Opacity(opacity: locked ? .35 : 1, child: child);
    Widget marked(int r, Widget row) => markGap == null
        ? RepaintBoundary(child: row)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              dim(row),
              GapMarks(
                width: markGap,
                height: appState.squishIn(mode) && r != game.guesses.length
                    ? MarkTile.squishedHeight
                    : tile,
                marks: _marks.at(r),
                tries: tries,
              ),
            ],
          );
    // all that a row at rest shows, but its own guess
    final look = tileLook;
    final shared = (
      (game, tile, gap, locked, markGap, tries),
      (look.slug, look.font.family, uiLocale.value),
      _marks,
    );
    Widget rowAt(int r) {
      final typing = live && r == game.guesses.length;
      // only the row being typed is full size: the others are thin strips, so
      // the boards show at a glance. The row at the same place on a solved or
      // waiting board is open too (blank), so the boards line up
      final squished = appState.squishIn(mode) && r != game.guesses.length;
      final mine = r == _flip.row;
      // the row that solved the last of the boards
      final hops =
          _over && game.won && r == b.solvedAt && r == game.guesses.length - 1;
      // a row that is neither typed in nor moving is the very same widget as
      // the last time, so that a letter typed or a tile turned over builds the
      // rows it changes and no other
      final still = typing || mine || hops
          ? null
          : (
              shared,
              r < b.marks.length ? b.marks[r] : null,
              squished,
              r == b.solvedAt ? bulbs.toString() : '',
            );
      if (_stillRows[(i, r)] case (final key, final row)?
          when still != null && key == still) {
        return row;
      }
      Widget row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var k = 0; k < length; k++) ...[
            if (k > 0) SizedBox(width: gap),
            HopTile(
              hop: hops ? _end.hop : null,
              index: k,
              count: length,
              child: _tile(
                c,
                tile,
                r < b.marks.length
                    ? game.guesses[r][k]
                    : (typing ? input.slot(k) : ''),
                r < b.marks.length ? b.marks[r][k] : null,
                active: typing,
                cursor: typing && k == input.cursor,
                locked: typing && input.isLocked(k),
                seed: tileSeed(b.answer, r, k),
                onTap: typing ? () => _select(k) : null,
                squished: squished,
                hint: r == b.solvedAt ? bulbs[k] : null,
                bad: typing && _typedUnknown,
                flipDelay: mine ? Flips.delayOf(k, length) : Duration.zero,
                flipDuration: mine ? Flips.tile : Flips.quick,
                sounding: mine,
              ),
            ),
          ],
        ],
      );
      // a refused enter shakes the row being typed a little, to the side
      // (every row is built the same way: one that changed its place in the
      // tree when its guess was made would lose the flip that had just begun)
      row = AnimatedBuilder(
        animation: _nudge,
        child: row,
        builder: (context, child) {
          final t = typing ? _nudge.value : 0.0;
          return Transform.translate(
            offset: Offset(sin(t * pi * 4) * 4 * (1 - t), 0),
            child: child,
          );
        },
      );
      final whole = Padding(
        key: _rowKeys.putIfAbsent((i, r), GlobalKey.new),
        padding: EdgeInsets.only(bottom: gap),
        child: OnPixel(
          child: marked(
            r,
            SpokenRow(
              label: r < b.marks.length
                  ? guessRowLabel(
                      r + 1,
                      game.guesses[r],
                      b.marks[r],
                      board: _boardName(i),
                    )
                  : typing
                  ? typedRowLabel(input, board: _boardName(i))
                  : null,
              child: _swipeClear(typing, row),
            ),
          ),
        ),
      );
      if (still == null) {
        _stillRows.remove((i, r));
      } else {
        _stillRows[(i, r)] = (still, whole);
      }
      return whole;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // the caption never widens the board: it shrinks to the tiles' width
        SizedBox(
          width: tile * length + gap * (length - 1),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: GestureDetector(
                key: ValueKey('board-caption-$i'),
                behavior: HitTestBehavior.opaque,
                onTap: live && mode != GameMode.relay && _hintable
                    ? () => setState(() => _picked = i)
                    : null,
                child: Caption(
                  color: locked ? disabledArrowColor(c) : null,
                  b.solved
                      ? '${i + 1} · ${tr.gameSolvedIn(b.solvedAt! + 1)}'
                      : (live && mode == GameMode.relay
                            ? '${i + 1} · ${tr.gameNow}'
                            : '${i + 1}${_hintFor == i && mode != GameMode.relay && _hintable ? ' · ${tr.gameHint}' : ''}'),
                ),
              ),
            ),
          ),
        ),
        Opacity(
          opacity: locked && markGap == null ? .35 : 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // the board's submitted guesses, the gaps between the rows
              // included, are one place to double tap for its greens
              if (live && b.marks.isNotEmpty)
                GestureDetector(
                  key: ValueKey('greens-area-$i'),
                  behavior: HitTestBehavior.opaque,
                  onDoubleTap: () => _lockGreens(i),
                  child: Column(
                    children: [
                      for (var r = 0; r < b.marks.length; r++) rowAt(r),
                    ],
                  ),
                ),
              for (
                var r = live && b.marks.isNotEmpty ? b.marks.length : 0;
                r < tries;
                r++
              )
                rowAt(r),
            ],
          ),
        ),
      ],
    );
  }

  /// A swipe from right to left over [row], when it is the one being typed
  /// ([typing]), erases it.
  Widget _swipeClear(bool typing, Widget row) => SwipeClear(
    onClear: typing
        ? () {
            _clearRow();
            appState.gestureUsed(Gesture.swipeClear);
          }
        : null,
    child: row,
  );

  Widget _tile(
    ColorScheme c,
    double size,
    String ch,
    Mark? m, {
    required bool active,
    bool cursor = false,
    bool locked = false,
    bool squished = false,
    HintKind? hint,
    bool bad = false,
    bool sounding = false,
    int? seed,
    VoidCallback? onTap,
    Duration flipDelay = Duration.zero,
    Duration flipDuration = Flips.tile,
  }) {
    Widget face(Mark? mark) => MarkTile(
      ch,
      seed: seed,
      mark: mark,
      size: size,
      onTap: onTap,
      cursor: cursor,
      locked: locked,
      squished: squished,
      hint: hint,
      bad: bad,
    );
    // a letter typed pops its tile; a tile turns over when its mark comes (or
    // changes), after its delay
    return LetterPop(
      letter: active ? ch : '',
      child: FlipReveal(
        value: m,
        delay: flipDelay,
        duration: flipDuration,
        epoch: _flip.epoch,
        markOf: (v) => v as Mark?,
        sounding: sounding,
        builder: (context, v) => face(v as Mark?),
      ),
    );
  }

  /// Whether the player can buy hints here: the game is on and lex is shown.
  bool get _hintable => !_over && widget.versus == null && appState.lexUnlocked;

  /// The board a hint would be for: in a relay race the word that is on, in a
  /// duo or a quartet the board picked (a tap on its number), else the first
  /// still live.
  int? get _hintFor {
    final a = game.active;
    if (a != null) return a;
    final p = _picked;
    if (p != null && game.isLive(p)) return p;
    for (var i = 0; i < game.boards.length; i++) {
      if (game.isLive(i)) return i;
    }
    return null;
  }

  /// How a board is named in the tray and the hints bought.
  String _boardName(int i) => mode == GameMode.relay
      ? tr.gameWordNumber(i + 1)
      : tr.gameBoardNumber(i + 1);

  /// Whether the tray of hints is open in place of the pills and the keyboard.
  bool get _trayOpen => _hintable && _hintFor != null && _tray;

  /// The gestures this game offers now, for the tip under the tries left (see
  /// GamePage's): the greens lock once a board in play has one, the hints once
  /// they can be bought.
  Set<Gesture> get _gesturesHere => {
    Gesture.lockTile,
    if ([
      for (var b = 0; b < game.boards.length; b++)
        if (game.isLive(b)) ...game.boards[b].marks,
    ].any((row) => row.contains(Mark.correct)))
      Gesture.lockGreens,
    Gesture.swipeClear,
    Gesture.spaceDrag,
    if (_hintable && _hintFor != null) Gesture.holdHint,
    if (_keyMarks.isNotEmpty || _quadKeys.isNotEmpty) Gesture.longPressKey,
  };

  /// What floats over the foot of the boards: the hints bought, the status and
  /// the pills (see [BoardFloat]).
  Widget _floating(ColorScheme c) {
    final hintable = _hintable && _hintFor != null;
    // the hints of the boards still in play
    final shown = [
      for (final h in _picks)
        if (game.isLive(h.board)) h,
    ];
    return BoardFloat(
      onHeight: (h) {
        if (mounted && (h - _floatH).abs() > .5) setState(() => _floatH = h);
      },
      picks: shown.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    for (final g in groupHints(shown))
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (mode != GameMode.relay) ...[
                            Caption('${g.board + 1}'),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: HintMiniRow.group(
                              kind: g.kind,
                              picks: g.picks,
                              length: length,
                              // like a double tap on the board's greens, with
                              // these added
                              onDoubleTap: g.kind == HintKind.green
                                  ? () => _lockGreens(g.board, hints: true)
                                  : null,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
      status: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _status(c),
          GestureTipLine(available: _gesturesHere),
        ],
      ),
      pills: Row(
        children: [
          TimerPill(_timer, limit: widget.limit),
          Expanded(
            child: hintable
                ? HintBar(
                    free: appState.freeHints,
                    lex: appState.lexBalance,
                    onTap: () => setState(() {
                      _tray = true;
                      _fingers = 0;
                      _closeOnUp = false;
                    }),
                  )
                : const SizedBox(height: 44),
          ),
        ],
      ),
    );
  }

  void _trayFingerUp() {
    _fingers = max(0, _fingers - 1);
    if (_fingers == 0 && _closeOnUp) {
      _closeOnUp = false;
      if (mounted) setState(() => _tray = false);
      final text = _trayToast;
      _trayToast = null;
      if (text != null) _toastNextFrame(text);
    }
  }

  /// Shows [text] once the frame being built is laid out: a toast made as the
  /// hint tray closes then finds the keyboard, and sits above it.
  void _toastNextFrame(String text) =>
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (mounted) showToast(context, text);
        } catch (e) {
          appLog.w('hint', 'could not show a toast: ${e.runtimeType}');
        }
      });

  Widget _trayView(ColorScheme c) {
    final target = _hintFor;
    return Flexible(
      child: Listener(
        onPointerDown: (_) => _fingers++,
        onPointerUp: (_) => _trayFingerUp(),
        onPointerCancel: (_) => _trayFingerUp(),
        child: HintTray(
          onBack: () => setState(() => _tray = false),
          children: [
            if (target != null)
              Caption(
                mode == GameMode.relay
                    ? tr.gameForWord(target + 1)
                    : tr.gameForBoard(target + 1),
                key: const ValueKey('hint-target'),
              ),
            Caption(tr.gameHintCosts, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            for (final k in HintKind.values)
              HintHoldRow(
                key: ValueKey('hint-${k.name}'),
                kind: k,
                price: k.price,
                free: appState.freeHints,
                lex: appState.lexBalance,
                onBuy: () => _buyHint(k),
              ),
          ],
        ),
      ),
    );
  }

  /// Buys a hint of [kind] (a free one first) for the board in play, shows it
  /// above the keyboard. There is no undo: a hint is spent.
  void _buyHint(HintKind kind) {
    try {
      final target = _hintFor;
      if (_over || target == null) return;
      final pick = pickHint(
        kind,
        game.boards[target].answer,
        game.guesses,
        _letters,
        taken: [
          for (final h in _picks)
            if (h.board == target) h,
        ],
      )?.onBoard(target);
      if (pick == null) {
        showToast(context, noHintText(kind));
        return;
      }
      final bought = appState.buyHint(
        _hints,
        kind,
        guesses: game.guesses.length,
        free: appState.freeHints > 0,
      );
      if (bought == null) {
        showToast(context, tr.gameNotEnoughLex);
        return;
      }
      appState.gestureUsed(Gesture.holdHint);
      Sounds.hint();
      setState(() {
        _picks.add(pick);
        _save();
        if (_fingers > 0) {
          _closeOnUp = true;
        } else {
          _tray = false;
        }
      });
      final text = bought.free
          ? tr.gameFreeHintUsed
          : tr.gameHintBought(kind.price);
      // shown above the keyboard, once the tray has made way for it
      if (_closeOnUp) {
        _trayToast = text;
      } else {
        _toastNextFrame(text);
      }
    } catch (e) {
      appLog.w('hint', 'could not buy a hint: ${e.runtimeType}');
    }
  }

  /// The letters ruled out on the board that is on, once its word is found.
  Map<String, Mark> get _ruledOutKeys {
    final a = game.active;
    if (a == null) return const {};
    return {
      for (final l in ruledOut(
        game.guesses,
        game.boards[a].marks,
        game.boards[a].answer.length,
        _letters,
        known: knownFrom(
          _picks.where((h) => h.board == a),
          plain: widget.bank.language.code == 'en',
        ),
      ))
        l: Mark.absent,
    };
  }

  /// A grey hint rules its letter out on the keys of its board.
  Map<String, Mark> get _greyKeys => {
    for (final h in _picks)
      if (h.kind == HintKind.grey && h.board == game.active)
        h.letter: Mark.absent,
  };

  Map<String, List<Mark?>> get _quadMarks {
    final n = game.boards.length;
    return quartetKeys(
      guessed: game.letterMarks(),
      live: [for (var b = 0; b < n; b++) game.isLive(b)],
      // a solved board's played letters are grey
      solved: [for (var b = 0; b < n; b++) game.boards[b].solved],
      // once every letter of a board's word is found, the others are out on it
      ruled: [
        for (var b = 0; b < n; b++)
          game.isLive(b) && !game.boards[b].solved
              ? ruledOut(
                  game.guesses,
                  game.boards[b].marks,
                  game.boards[b].answer.length,
                  _letters,
                  known: knownFrom(
                    _picks.where((h) => h.board == b),
                    plain: widget.bank.language.code == 'en',
                  ),
                )
              : <String>{},
      ],
      hinted: {
        for (final h in _picks)
          if (h.kind == HintKind.grey && game.isLive(h.board))
            h.letter: {
              for (final o in _picks)
                if (o.kind == HintKind.grey &&
                    o.letter == h.letter &&
                    game.isLive(o.board))
                  o.board,
            },
      },
    );
  }

  /// The colours of the keys of a relay race.
  Map<String, Mark> get _keyMarks => mode == GameMode.relay
      ? _keysSoFar(_marksBefore, {
          ..._greyKeys,
          ..._ruledOutKeys,
          ...game.marksOf(game.active!),
        })
      : const {};

  /// The colours of the split keys of a duo or a quartet.
  Map<String, List<Mark?>> get _quadKeys =>
      mode == GameMode.relay ? const {} : _keysSoFar(_quadBefore, _quadMarks);

  /// The board of a duo the keys are for once the other is solved: they are
  /// whole then, as in a game of one board. Null while both are in play, and
  /// until the row that solved one has turned.
  int? get _duoLeft {
    if (mode != GameMode.duo) return null;
    final last = game.guesses.length - 1;
    bool open(Board b) => !b.solved || (_flip.running && b.solvedAt == last);
    if (game.boards.every(open)) return null;
    // (both solved: the one the keys were for)
    final left = game.boards.indexWhere(open);
    return left >= 0
        ? left
        : game.boards[0].solvedAt! > game.boards[1].solvedAt!
        ? 0
        : 1;
  }

  /// A long press on key [ch]: what each board says of it, in a relay race the
  /// one that is on (see key_why.dart).
  void _keyWhy(String ch) {
    if (!mounted) return;
    appState.gestureUsed(Gesture.longPressKey);
    // a row still turning is shown at once: the reason tells its colours
    setState(() {
      _flip.stop();
      _quadBefore = null;
      _marksBefore = null;
      _flipOver();
    });
    explainKey(context, ch, () {
      final relay = mode == GameMode.relay;
      final quad = relay ? null : _quadKeys[ch];
      final said = <int, List<String>>{
        for (var b = 0; b < game.boards.length; b++)
          if (relay ? b == game.active : !game.boards[b].solved)
            b: keyLines(
              ch,
              game.guesses,
              game.boards[b].marks,
              hints: [
                for (final h in _picks)
                  if (h.board == b) h,
              ],
              ruled: (relay ? _keyMarks[ch] : quad?[b]) == Mark.absent,
            ),
      };
      if (said.values.every((l) => l.isEmpty)) return notGuessed;
      return [
        for (var b = 0; b < game.boards.length; b++)
          if (said[b] case final lines?)
            for (final l in lines.isEmpty ? [notGuessed] : lines)
              '${_boardName(b)} · $l'
          else if (!relay)
            '${_boardName(b)} · ${tr.gameSolved}',
      ].join('\n');
    });
  }

  Widget _keyboard() {
    final left = _duoLeft;
    return left == null
        ? _keys(_keyMarks, _quadKeys)
        : _keys({
            for (final e in _quadKeys.entries) e.key: ?e.value[left],
          }, const {});
  }

  // a duo and a quartet split each key by board; a relay race colours the keys
  // by the board that is on, as a single game would, and so does a duo with one
  // board left
  Widget _keys(Map<String, Mark> marks, Map<String, List<Mark?>> quad) =>
      LetterKeyboard(
        letters: _letters,
        popups: !_over,
        marks: marks,
        quadMarks: quad,
        halves: mode == GameMode.duo && _duoLeft == null,
        onInfo: _keyWhy,
        onLetter: _type,
        onBlank: () => _type(GuessInput.blank),
        // a drag along the space key: the cursor moves, and the gesture is used
        onCursor: (by) {
          _move(by);
          appState.gestureUsed(Gesture.spaceDrag);
        },
        onEnter: _submit,
        onBack: _back,
      );

  /// Whether the game over panel says how the game was played: from the step
  /// of skill, luck and risk.
  bool get _showSummary =>
      game.steps.isNotEmpty && appState.stepOpen('skill, luck and risk');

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

  /// Whether the end sheet is up (see GamePage's).
  bool get _panelUp => _over && !_flip.running && !_end.holding;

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

  /// The boards of another player of this versus, as their game ended.
  Widget _boardsOf(VersusSeat seat) => MultiGamePage(
    bank: widget.bank,
    daily: _daily,
    practice: true,
    linkKey: widget.linkKey,
    draw: draw,
    replay: seat.guesses,
    theirs: const PreferredSize(
      preferredSize: Size.zero,
      child: SizedBox.shrink(),
    ),
    theirName: faceName(seat.face),
    bare: true,
  );

  /// Whether the time of this game is known (see GamePage's).
  bool get _timed =>
      widget.theirs == null &&
      (widget.played == null || widget.played!.ms != null);

  /// The strip of senders, and once the game is over the switch to their
  /// boards.
  PreferredSizeWidget? _strip() {
    if (_table case final t? when _panelUp && !t.alone) return VersusWheel(t);
    if (widget.versus case final v? when v.live) return LiveStrip(v);
    if (_others.senders.isEmpty || _sendersGone) return null;
    final answers = [for (final b in game.boards) b.answer];
    return sendersStrip(
      bank: widget.bank,
      senders: _others.senders,
      label: _others.label,
      states: _others.states,
      answers: answers,
      you: _over && !_flip.running
          ? (game.won
                ? '${game.guesses.length}'
                : tr.restSolvedOf(game.solvedCount, mode.boards))
          : null,
      game: GameRow(
        id: 0,
        at: 0,
        lang: widget.bank.language.code,
        mode: mode,
        length: length,
        tries: tries,
        pool: pool,
        answers: answers,
        won: game.won,
        daily: _daily?.date ?? '',
        draw: draw,
      ),
      page: (sender, strip) => MultiGamePage(
        bank: widget.bank,
        daily:
            _daily ??
            DailyMulti('', mode, answers, length: length, tries: tries),
        practice: true,
        past: widget.past,
        linkKey: widget.linkKey,
        draw: draw,
        replay: sender.guesses,
        theirs: strip,
        theirName: sender.shown,
      ),
    );
  }

  /// On which try each sender finished, marked between the boards.
  SenderMarks _marksOf(List<LinkSender> senders) => SenderMarks.of(
    bank: widget.bank,
    senders: senders,
    game: GameRow(
      id: 0,
      at: 0,
      lang: widget.bank.language.code,
      mode: mode,
      length: length,
      tries: tries,
      pool: pool,
      answers: [for (final b in game.boards) b.answer],
      won: game.won,
      daily: _daily?.date ?? '',
      draw: draw,
    ),
  );

  SenderMarks get _marks =>
      _sendersGone ? SenderMarks.none : _others.marks(_marksOf);

  /// How you compare with the senders of this game.
  Widget _compare() {
    final ready = game.steps.every((s) => s.ready);
    return CompareSection(
      key: const ValueKey('compare'),
      bank: widget.bank,
      senders: _others.senders,
      known: _others.known,
      everyone: _others.everyone,
      stats: _others.stats,
      measures: _showSummary,
      game: GameRow(
        id: 0,
        at: 0,
        lang: widget.bank.language.code,
        mode: mode,
        length: length,
        tries: tries,
        pool: pool,
        answers: [for (final b in game.boards) b.answer],
        won: game.won,
        daily: _daily?.date ?? '',
        draw: draw,
      ),
      mine: CompareNumbers(
        guesses: game.guesses.length,
        solved: game.won,
        skill: game.steps.isNotEmpty && ready
            ? game.steps.map((s) => s.skill).reduce((a, b) => a + b) /
                  game.steps.length
            : null,
        luck: _luck,
        pending: !ready,
      ),
    );
  }

  /// The link a share of this game sends (see GamePage's): a daily by its
  /// date, a made puzzle by its own link, any other game by its words.
  String? get _shareLink {
    if (!_over || game.steps.isEmpty || widget.theirs != null) return null;
    if (widget.bank.adult) return null;
    final d = _daily;
    final lang = widget.bank.language.code;
    if (d != null && d.date.isNotEmpty) return dailyLink(lang, mode, d.date);
    // a link's guesses are someone else's game; a game played back from the
    // history is the player's own, but its hints are not kept, so a share of a
    // hinted one would say none were used
    if (widget.replay.isNotEmpty && (widget.played?.hinted ?? true))
      return null;
    final diy = widget.diy;
    if (diy != null) return diy.link;
    return Puzzle.hashed(
      lang,
      mode,
      length: length,
      tries: tries,
      answers: [for (final b in game.boards) b.answer],
      draw: draw,
    ).link;
  }

  /// What the text of a share says of this game: no squares (#284); a
  /// quartet or a relay race has no risk.
  ShareResult _shareResult() {
    final n = game.guesses.length;
    final hintAt = {for (final h in _hints.bought) h.guesses};
    return ShareResult(
      mode: mode,
      date: _daily?.date ?? '',
      result: game.won
          ? tr.gameSolvedAllIn(mode.boards, n, tries)
          : tr.gameSolvedSomeIn(game.solvedCount, mode.boards, n),
      extra: [
        tr.gameBoardsSolvedAt(
          [
            for (final b in game.boards)
              b.solvedAt == null ? '✕' : '${b.solvedAt! + 1}',
          ].join(' · '),
        ),
      ],
      skill: game.steps.isEmpty
          ? null
          : game.steps.map((s) => s.skill).reduce((a, b) => a + b) /
                game.steps.length,
      luck: _luck,
      hasRisk: false,
      hints: _hints.bought.length,
      tries: [
        for (final (i, st) in game.steps.indexed)
          ShareTry(st.skill, luck: st.luck, hinted: hintAt.contains(i)),
      ],
    );
  }

  /// What the server is told of this game beside its guesses: the tries made
  /// after a hint.
  Map<String, Object?> _playedExtra() {
    final hinted = {
      for (final h in _hints.bought)
        if (h.guesses < game.guesses.length) h.guesses,
    };
    return {if (hinted.isNotEmpty) 'x': hinted.toList()};
  }

  /// Opens the share sheet of the finished game.
  void _share() {
    final link = _shareLink;
    if (link == null) return;
    try {
      // the text must not carry half-worked-out scores (unless the analysis
      // failed for good)
      if (!_analysisFailed && game.steps.any((s) => !s.ready)) {
        showToast(context, tr.gameStillWorkingSkill);
        return;
      }
      showShareSheet(
        context,
        result: _shareResult(),
        link: link,
        guesses: List.of(game.guesses),
      );
    } catch (e) {
      appLog.w('share', 'could not open the share sheet: ${e.runtimeType}');
    }
  }

  /// [oneLine]: a long label (a friend's name) is cut short, not wrapped.
  Widget _smallButton(
    String label,
    VoidCallback onPressed, {
    Key? key,
    bool oneLine = false,
  }) => OutlinedButton(
    key: key,
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    onPressed: onPressed,
    child: oneLine
        ? Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)
        : Text(label),
  );

  void _review() =>
      Navigator.pushNamed(context, Routes.review, arguments: _record());

  /// The share button of the end sheet, when the game can be shared.
  Widget? _shareButton() => _shareLink == null
      ? null
      : _smallButton(tr.gameShare, _share, key: const ValueKey('share-result'));

  /// The average skill and luck of the guesses (see multi_analysis.dart for how
  /// a guess is scored), each with a line on what it is; a quartet or a relay
  /// race has no risk. Once every mode is open, they open their maths and the
  /// review button comes with them.
  Widget _summary() {
    if (!_showSummary) return const SizedBox();
    double avg(double Function(MultiStep s) f) =>
        game.steps.map(f).reduce((a, b) => a + b) / game.steps.length;
    // a friend's game has its review too, named for them (see _record)
    final name = widget.theirs == null ? null : widget.theirName;
    final full =
        appState.allModesOpen && (widget.theirs == null || name != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EndNumbers(
          line: game.steps.every((s) => s.ready)
              ? plainLine(skill: avg((s) => s.skill), luck: avg((s) => s.luck))
              : null,
          numbers: MeasureBasics(
            skill: game.steps.every((s) => s.ready)
                ? avg((s) => s.skill).round().toString()
                : '…',
            luck: luckText(avg((s) => s.luck)),
            explain: full,
            theirName: name,
          ),
        ),
        // share joins review under the scores (#284)
        if (full || _shareButton() != null)
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ?_shareButton(),
                if (full && _shareButton() != null) const SizedBox(width: 8),
                if (full)
                  Flexible(
                    child: _smallButton(
                      name == null ? tr.gameReview : tr.reviewTheirButton(name),
                      _review,
                      oneLine: name != null,
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// The daily an end sheet's "next daily" opens: the first of the player's
  /// dailies not done today, as today lists them. None (so no button) when
  /// every other daily is done, or for a practice game or a shared one
  /// (decision for #308:
  /// what to offer then is still open).
  GameMode? _nextDaily() {
    if (_daily == null || widget.practice || _asFree) return null;
    try {
      return nextDailyOf(appState.lang, dailyDate(), except: mode);
    } catch (e) {
      appLog.w('daily', 'could not find the next daily: ${e.runtimeType}');
      return null;
    }
  }

  Widget _overPanel(ColorScheme c) {
    return ResizablePanel(
      header: Row(
        children: [
          Expanded(
            child: Text(
              game.won
                  ? tr.gameSolvedAllIn(mode.boards, game.guesses.length, tries)
                  : tr.gameSolvedSome(game.solvedCount, mode.boards),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          // a daily is played once: the next words come tomorrow, so its
          // place holds the way on to the next daily not done today
          if (_daily == null)
            OutlinedButton(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: _replayFree,
              child: Text(tr.gameReplay),
            )
          else if (_nextDaily() case final next?)
            OutlinedButton(
              key: const ValueKey('next-daily'),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
              onPressed: () => openNextDaily(context, next),
              child: Text(tr.gameNextDaily),
            ),
        ],
      ),
      // the classic panel's rhythm (game.dart): 10 · rule · 10 · summary ·
      // 10 · rule · 10, then a word row for each board
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          if (widget.theirs == null)
            PraiseLine(
              praiseLine(
                won: game.won,
                used: game.guesses.length,
                tries: tries,
                promise: _daily != null && !_asFree && !widget.practice,
                words: true,
              ),
            ),
          if (widget.versus case final v?) VersusLine(v),
          if (_timeUp) Caption(tr.gameTimeUp),
          if (_timed) Caption(tr.gameTime(formatElapsed(_ms))),
          if (_daily != null && widget.linkKey == null && widget.theirs == null)
            Caption(
              widget.past
                  ? tr.gameDailyOf(dailyDateLabel(_daily.date))
                  : widget.practice
                  ? tr.gameNotScored
                  : tr.gameDailyNextWords(
                      dailyDateLabel(_daily.date),
                      appState.dailyStreakAt(
                        widget.bank.language.code,
                        mode,
                        _daily.date,
                      ),
                      dailyChangeTime(),
                    ),
            ),
          if (_table case final t? when !t.alone) ...[
            const SizedBox(height: 10),
            VersusList(t, onReview: _review),
          ],
          const SizedBox(height: 10),
          // the hints bought, each with its board and what it gave
          for (final g in hintLines(_picks))
            HintEndLine(g, prefix: '${_boardName(g.board)} · '),
          if (widget.bank.adult)
            Caption(tr.darkNotKept)
          else if (widget.theirs == null && appState.stepOpen('achievements'))
            EarnedFold(
              unlocked,
              carried: _earnedPaid == null ? _carried : const [],
              paid: _earnedPaid,
              hinted: _earnedPaid == null ? null : _earnedHinted,
              full: _earnedPaid == null ? null : _earnedFull,
            ),
          const SizedBox(height: 10),
          const Divider(),
          const SizedBox(height: 10),
          // the words first, then how they were played
          for (var i = 0; i < game.boards.length; i++)
            EndWordRow(
              word: game.boards[i].answer,
              language: widget.bank.language,
              prefix: '${_boardName(i)} · ',
              solved: game.boards[i].solved,
              saveable: appState.stepOpen('my words'),
            ),
          for (final section in [
            if (widget.theirs == null && appState.stepOpen('achievements'))
              ?tileUnlockSection(unlocked),
            if (_showSummary)
              _summary()
            else if (_shareButton() case final share?)
              Align(alignment: Alignment.centerRight, child: share),
            if (_others.comparable && !_sendersGone)
              _compare()
            else if (_others.offersSignIn && !widget.practice)
              const SignInToCompare(),
          ]) ...[
            const SizedBox(height: 10),
            const Divider(),
            const SizedBox(height: 10),
            section,
          ],
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
