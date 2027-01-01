import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'analysis_worker.dart';
import 'answer_lookup.dart';
import 'app_log.dart';
import 'celebration.dart';
import 'background.dart';
import 'blind_pencil.dart';
import 'flip_reveal.dart';
import 'follow_row.dart';
import 'daily.dart';
import 'daily_intro.dart';
import 'reignite.dart';
import 'equations.dart';
import 'game_header.dart';
import 'game_timer.dart';
import 'given_rows.dart';
import 'l10n/tr.dart';
import 'screen_awake.dart';
import 'hearts.dart';
import 'modes.dart';
import 'other_players.dart';
import 'players.dart' show resultOf;
import 'players_ui.dart' show LiveStrip, SignInToCompare, VersusLine, faceName;
import 'versus_game.dart';
import 'versus_table.dart';
import 'motion.dart';
import 'diy.dart' show DiyPuzzle;
import 'compare_section.dart';
import 'link_gate.dart' show gameKeyOf, sendersOf;
import 'sender_boards.dart';
import 'sender_marks.dart';
import 'puzzle.dart';
import 'rescue.dart';
import 'share_link.dart';
import 'share_sheet.dart';
import 'geography.dart';
import 'gesture_tip_line.dart';
import 'gesture_tips.dart';
import 'place_info_view.dart';
import 'guess_input.dart';
import 'help.dart';
import 'hint_pick.dart';
import 'place_info.dart';
import 'pinch_squish.dart';
import 'haptics.dart';
import 'history.dart';
import 'key_why.dart';
import 'keyboard.dart';
import 'lex.dart';
import 'lex_widgets.dart';
import 'logic.dart';
import 'resizable_panel.dart';
import 'review.dart';
import 'review_maths.dart' show MeasureBasics;
import 'end_summary.dart';
import 'review_text.dart';
import 'routes.dart';
import 'today_page.dart' show nextDailyOf, openNextDaily;
import 'main.dart';
import 'save_word_button.dart';
import 'sounds.dart';
import 'spoken.dart';
import 'swipe_clear.dart';
import 'tiles/look.dart';
import 'tiles/still.dart';
import 'tiles/reveal.dart';
import 'tonal.dart';
import 'store.dart';
import 'ui.dart';
import 'ui_kit.dart' show BoardFloat;
import 'wiktionary.dart';
import 'word_info.dart';
import 'words.dart';

class GamePage extends StatefulWidget {
  const GamePage({
    super.key,
    required this.bank,
    this.random,
    this.daily,
    this.practice = false,
    this.past = false,
    this.linkKey,
    this.replay = const [],
    this.replayColours = const [],
    this.mode = GameMode.classic,
    this.chosen = false,
    this.hearts,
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

  /// How the answer of a made puzzle was drawn, so that its scores are worked
  /// out under the pool the maker chose; null for the usual rule.
  final Draw? draw;

  /// The hearts of a lockdown puzzle made by a friend (a link); null for the
  /// player's own setting.
  final int? hearts;

  /// Whether the word was chosen by a friend (a made wordle), not drawn.
  final bool chosen;

  final WordBank bank;

  /// Classic, or lockdown: one word either way.
  final GameMode mode;

  /// Where the answer is drawn from; tests pass a seeded one.
  final Random? random;

  /// Set to play the daily word: its answer, and the fixed difficulty, instead
  /// of a random word at the chosen settings. Read once, when the game begins.
  final Daily? daily;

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

  /// A blind game's colours on [replay], as the one who sent it left them (see
  /// [LinkSender.colours]).
  final List<String> replayColours;

  @override
  State<GamePage> createState() => _GamePageState();
}

class _GamePageState extends State<GamePage> with TickerProviderStateMixin {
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

  late final Daily? _daily = widget.daily;

  /// What tells this game's tiles from another's (see [tileSeed]): read once a
  /// game, as an equation's answer can settle on another way of writing it.
  int get _tilesId => _tiles ??= tileSeed(
    widget.bank.language.code,
    mode.name,
    length,
    mastermind ? _daily?.date : answer,
  );
  int? _tiles;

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

  late final int length;
  late final int tries;

  GameMode get mode => widget.mode;
  bool get lockdown => mode == GameMode.lockdown;

  /// The themed wordle (the words are places) and the blind one (a guess shows
  /// only how many letters are right).
  bool get themed => mode == GameMode.themed;
  bool get blind => mode == GameMode.blind;

  /// The rescue: a classic game with no limit on guesses, that opens with
  /// [_given] already played.
  bool get rescue => mode == GameMode.rescue;

  /// The equations: the tiles are digits and signs, scored and reviewed as
  /// words are. The mastermind is a word that dodges: each guess is scored
  /// against the words still possible, and reviewed against the word it settled
  /// on, which fits every reply it gave.
  bool get equations => mode == GameMode.equations;
  bool get mastermind => mode == GameMode.mastermind;

  /// Neither has a word of the language to look up.
  bool get _noDictionary => equations || mastermind;

  /// The mastermind daily has [mastermindDailyTries] tries; any other
  /// mastermind (free play) is endless, and so is every rescue.
  bool get _limitedDaily =>
      mastermind && _daily != null && _daily.date.isNotEmpty && tries > 0;
  bool get _endless => mode.unlimited || mastermind && !_limitedDaily;

  /// The tries the game is known by, where it is kept and in its links.
  int get _triesKept => mode.unlimited
      ? noLimitTries
      : _endless
      ? guesses.length.clamp(1, 40)
      : tries;

  /// The mastermind that always keeps the largest pool, as chosen when it began.
  late final bool largest =
      widget.played?.largest ??
      (mastermind && _daily == null && appState.mastermindLargest);

  /// The noun of what is hidden.
  /// The rows of the board: the tries, or in the endless mastermind one for
  /// each guess made and the one being typed.
  /// (A rescue has as many rows as a classic game, its given ones among them.)
  int get _boardRows => _endless
      ? max(
          rescue ? dailyTries - _given.length : 0,
          guesses.length + (over ? 0 : 1),
        )
      : tries;
  final _scroll = ScrollController();

  /// Keeps the row being typed in view above what floats over the boards.
  late final _follower = RowFollower(_scroll);

  /// The hearts of a lockdown game, and how many are left: a daily has its own
  /// number, any other game the one chosen in the game modes.
  late final int heartsTotal = !lockdown
      ? 0
      : (widget.hearts ??
            (_daily != null && _daily.date.isNotEmpty
                ? dailyHearts
                : appState.hearts));
  late int hearts = heartsTotal;

  /// The words lockdown has already refused in this game: entering one again
  /// costs nothing. Kept with the saved game, never logged.
  final _refused = <String>{};

  /// The shake of the board when a heart breaks: 0 at rest, then 1 to 0.
  late final AnimationController _rumble = AnimationController(
    vsync: this,
    duration: Motion.rumble,
  );

  /// The row whose guess has just been made, while its tiles flip, and what
  /// the keys showed before it: they take its colours tile by tile, as each
  /// tile turns. Nothing waits for it but the end panel, which comes when the
  /// last tile is round.
  final _flip = RowFlip();

  /// The height of the floating field over the foot of the boards (the tries,
  /// the hints bought, the pills): the boards leave that much room under them.
  double _floatH = BoardFloat.room;
  Map<String, Mark>? _keysBefore;

  /// One key for each row of the board, so a row keeps its tiles (and their
  /// flips) when it moves into the area of the guesses made.
  final _rowKeys = <int, GlobalKey>{};
  final _givenKey = GlobalKey();

  /// The shake of the row being typed when enter is refused: 0 at rest, 1 to 0.
  late final AnimationController _nudge = AnimationController(
    vsync: this,
    duration: Motion.nudge,
  );

  /// Whether the daily is drawn by the curve from the whole list (from
  /// [dailyCurveFrom]) rather than the old way: the most common [dailyAnswers]
  /// words, each equally likely. A puzzle a link carries has no date.
  late final bool _curveDaily =
      _daily != null && _daily.date.isNotEmpty && dailyUsesCurve(_daily.date);

  /// How the answer is drawn, and so the chances its scores are worked out
  /// under: the setting, the curve for a daily, equal chances for the old
  /// daily, and for a puzzle from a link the draw the link names.
  late final Draw draw = equations || mastermind
      ? Draw.equal
      : widget.draw != null
      ? widget.draw!
      : _daily == null
      ? appState.draw
      : _curveDaily
      ? Draw.sigmoid
      : Draw.equal;

  /// How many words the answer was drawn from: every word of the length, or for
  /// an old daily the most common [dailyAnswers] of them.
  late final int pool = _daily == null || _curveDaily
      ? _wordsBank.answers(length).length
      : min(dailyAnswers, _wordsBank.answers(length).length);

  /// The words a daily is drawn from and its replies are worked out against:
  /// the whole list, not the one without the words that are no words, so the
  /// day does not change. A game that is not a daily has the bank it was given.
  WordBank get _wordsBank =>
      _daily == null || _daily.date.isEmpty ? widget.bank : widget.bank.daily;
  late List<String> _pool;
  late final Set<String> _letters;

  late String answer;
  late List<String> eligible;

  /// The words a rescue opens with, and their colours. They are on the board
  /// and on the keys and rule words out, but are no guesses of the player's:
  /// they are not in [guesses], which is what counts and what is kept.
  final _given = <String>[];
  final _givenMarks = <List<Mark>>[];

  /// Every row that says something of the word: the given ones, then the
  /// guesses.
  List<String> get _known => [..._given, ...guesses];
  List<List<Mark>> get _knownMarks => [..._givenMarks, ...marks];
  final guesses = <String>[];
  final marks = <List<Mark>>[];

  /// The colours a player of a blind game has pencilled, by tapping letters of
  /// the guesses so far. With the colour logic on, [pencil] keeps them by
  /// letter and position under its rules; off, [notes] keeps one per tile, free.
  /// They are notes: nothing scores by them.
  late final pencil = BlindPencil(length);
  final notes = <List<Mark?>>[];

  /// Whether a blind game marks what the counts settle and keeps the player's
  /// colours possible: the colour logic of the game modes.
  // (a sender's board with colours shows those, not what this phone would
  // settle for itself)
  bool get _assist =>
      blind &&
      appState.blindAssist &&
      !(widget.theirs != null && widget.replayColours.isNotEmpty);
  final metrics = <GuessMetrics>[];

  /// The words still possible before each guess, for the post-game analysis.
  final befores = <List<String>>[];

  final keyMarks = <String, Mark>{};

  /// The hints bought in this game, what each revealed (in the same order),
  /// and whether the tray of hints is open in place of the keyboard.
  var _hints = GameHints();
  final _picks = <HintPick>[];
  bool _tray = false;

  /// Fingers down on the tray, and whether it closes once they are lifted: a
  /// row bought by holding must not be removed under the finger still on it.
  int _fingers = 0;
  bool _closeOnUp = false;

  /// The toast of a hint bought while a finger still holds the tray: it shows
  /// once the tray has closed, above the keyboard that comes back.
  String? _trayToast;

  /// Whether this game has a known word to hint at, and the player sees lex.
  /// Every mode with a fixed answer has hints; mastermind picks its word as it
  /// goes, so it has nothing to hint at.
  bool get _hintable =>
      !over && !mastermind && widget.versus == null && appState.lexUnlocked;
  late final input = GuessInput(length);

  /// The line under the tries, asked when shown so it follows the language.
  String Function()? message;
  bool over = false;
  bool won = false;
  List<Achievement> unlocked = [];

  /// The streak lex this game paid for levels reached before it.
  List<LexCarry> _carried = const [];

  /// What a daily opened again, and already over, earned: the lex each paid
  /// (null when this game was just played) and whether it had a hint.
  Map<String, int>? _earnedPaid;
  bool _earnedHinted = false;
  Set<String> _earnedFull = const {};

  /// The review's best picks for each guess, begun the moment it was made.
  var _jobs = JobQueue();

  /// Writes the finished game down, while that still waits for the analysis of
  /// its guesses: leaving the page, or starting another game, loses nothing.
  VoidCallback? _toRecord;
  final _analysis = <Future<Landscape>?>[];
  bool _analysisFailed = false;

  /// The sounds and the celebration of the game's end (see [GameEnd]).
  late final _end = GameEnd(
    vsync: this,
    context: () => context,
    onChange: () {
      if (mounted) setState(() {});
    },
  );

  /// Counts the games begun, so work for an earlier one is ignored.
  var _epoch = 0;

  @override
  void initState() {
    super.initState();
    unawaited(Sounds.hold(tileLook.reveals));
    length =
        _daily?.length ?? (equations ? appState.eqLength : appState.length);
    tries = mode.unlimited
        ? 0
        : _daily?.tries ??
              (mastermind
                  ? 0
                  : lockdown
                  ? lockdownTries
                  : blind
                  ? appState.blindTries
                  : equations
                  ? appState.eqTries
                  : appState.tries);
    _letters = widget.bank.letters(length);
    _reset();
    _resume();
    _replay();
    // a day of the history is a finished one: a lockdown that ran out of
    // hearts ends before its tries do
    if (lockdown && !over && _dayPlayedBack) {
      over = true;
      hearts = 0;
    }
    // a game played back has ended, however it did (hearts or time ran out)
    if (widget.theirs != null || widget.played != null) _closePlayedBack();
    // a game opened already over shows its answer: have its entry ready
    _lookupAnswer();
    // a day played back from the history shows what it earned then
    if (widget.played case final row?) {
      _loadRow(row);
    } else if (over &&
        widget.theirs == null &&
        widget.replay.isNotEmpty &&
        _daily != null) {
      _loadEarned(_daily.date);
    }
    // a shared game left between its last guess and its record counts now
    // (after the frame: the record tells the screens)
    if (_linkKey != null && !_counted && (over || _expired)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        try {
          if (!mounted || _counted) return;
          setState(() => _expired ? _runOut(live: false) : _finish());
        } catch (e) {
          appLog.w('game', 'could not count a game: ${e.runtimeType}');
        }
      });
    } else if (_expired) {
      // a game saved past its time limit opens over, and is recorded once
      _runOut(live: false);
    }
    // a game already over when opened shows its time frozen
    if (over) {
      _timer.stop();
    } else {
      ScreenAwake.poke();
    }
    _timer.addListener(_tick);
    if (over) _others.finished();
    _introduce();
  }

  /// Ends a game played back whose guesses alone did not end it, and gives a
  /// mastermind its word.
  void _closePlayedBack() {
    if (!over) {
      over = true;
      won = false;
      input.clear();
    }
    if (!mastermind) return;
    answer =
        widget.played?.answers.first ??
        (answer.isEmpty && eligible.isNotEmpty ? eligible.first : answer);
  }

  /// Whether this is a day already played, played back from the history.
  bool get _dayPlayedBack =>
      widget.replay.isNotEmpty && _daily != null && _daily.date.isNotEmpty;

  /// Whether the game has a time limit that has run out, and is not over yet.
  bool get _expired =>
      widget.limit != null &&
      !over &&
      _timer.elapsedMs >= widget.limit!.inMilliseconds;

  /// Whether the game was lost to its time limit.
  bool _timeUp = false;

  /// The time counted for the record: a game lost to its limit took the limit.
  int get _ms => _timeUp ? widget.limit!.inMilliseconds : _timer.elapsedMs;

  void _tick() {
    try {
      if (mounted && _expired) setState(_runOut);
    } catch (e) {
      appLog.w('game', 'time limit: ${e.runtimeType}');
    }
  }

  /// Ends the game as a loss: the time is up.
  void _runOut({bool live = true}) {
    over = true;
    won = false;
    _timeUp = true;
    message = null;
    input.clear();
    if (live) {
      Haptics.fire(Haptic.lose);
      _end.begin(won: false);
    }
    _finish();
    _end.play();
    _saveDaily();
  }

  /// The one-time introduction to the daily, on the first daily opened.
  void _introduce() {
    final d = _daily;
    if (d == null || d.date.isEmpty || widget.practice || widget.past || over) {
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
      await maybeShowReignite(context, mode, d.date, onClosed: refocus);
      if (!mounted) return;
      await maybeShowDailyIntro(context, mode, onClosed: refocus);
    });
  }

  /// The guesses a link carried are played at once, as if the page had been
  /// left half played. Nothing is saved or counted: it is practice.
  void _replay() {
    for (final g in widget.replay) {
      if (over || g.length != length || !widget.bank.had(g)) break;
      // a mastermind of the history answers as the word it settled on would
      // (it fits every reply the game gave)
      final word = widget.played?.answers.first;
      _apply(
        g,
        restoring: true,
        given: mastermind && word != null
            ? evaluate(word, g, plain: widget.bank.language.code == 'en')
            : null,
      );
    }
    if (blind) _colourReplay();
  }

  /// Puts the sender's colours on their guesses, both where the colour logic
  /// keeps them and where a game without it does.
  void _colourReplay() {
    // (with none to put, the pencil holds the player's own: leave it)
    if (widget.replayColours.isEmpty) return;
    final tiles = <String, dynamic>{};
    for (final (r, row) in widget.replayColours.indexed) {
      if (r >= notes.length || row.length != length) continue;
      for (var i = 0; i < length; i++) {
        final m = colourOf(row[i]);
        notes[r][i] = m;
        tiles['$r:$i'] = m?.index ?? -1;
      }
    }
    pencil.restore({'t': tiles});
  }

  /// The colours on the guesses of a blind game, as a share carries them.
  List<String> _sharedColours() {
    if (!blind) return const [];
    final facts = _facts;
    final rows = [
      for (var r = 0; r < marks.length; r++)
        [
          for (var i = 0; i < length; i++)
            colourCode(
              _assist ? pencil.shown(facts, guesses[r], r, i) : notes[r][i],
            ),
        ].join(),
    ];
    return rows.every((r) => r.split('').every((c) => c == '-'))
        ? const []
        : rows;
  }

  /// A daily left half played, or finished, comes back as it was, so that
  /// closing the page cannot reroll it. Nothing is recorded again: the game was
  /// counted when it ended.
  void _resume() {
    final key = _saveKey;
    if (key == null) return;
    final d = _daily;
    final extra = appState.progressFor(key);
    List<String> saved;
    List<List<Mark>>? savedMarks;
    DailyEntry? entry;
    if (d != null && _linkKey != null) {
      // one that has counted opens over: it is not played twice
      if (_counted) {
        _resumeCounted(extra);
        return;
      }
      // (never the day's own save, played or half played)
      if (extra == null) return;
      try {
        saved = [for (final g in extra['g'] as List) g as String];
      } catch (e) {
        appLog.w('game', 'saved shared game: ${e.runtimeType}');
        return;
      }
      // (a rescue has no limit either, but its colours are the word's own)
      if (mastermind) {
        savedMarks = _savedMarks(extra, saved.length);
        if (savedMarks == null) return;
      }
    } else if (d != null) {
      entry = appState.dailyFor(widget.bank.language.code, d.date, mode);
      saved = entry?.guesses ?? const [];
    } else {
      // any other game comes back with the answer it was drawn with
      if (extra == null) return;
      saved = [for (final g in extra['g'] ?? []) g as String];
      if (mastermind) {
        // the mastermind has no answer to come back to: what it said to each
        // guess is what is kept
        savedMarks = _savedMarks(extra, saved.length);
        if (savedMarks == null) return;
      } else {
        final a = _savedAnswer(extra);
        if (a == null || a.length != length) return;
        answer = a;
        if (rescue) _open(_savedGiven(extra));
      }
    }
    for (final (i, g) in saved.indexed) {
      // a damaged save stops the replay rather than breaking the game
      if (over || g.length != length || !widget.bank.had(g)) break;
      _apply(g, restoring: true, given: savedMarks?[i]);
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
      appLog.w('game', 'step times: ${e.runtimeType}');
    }
    // the hearts lost to words that are not in the list are not in the guesses
    final left = entry?.hearts ?? extra?['h'];
    if (lockdown && left is int && left >= 0 && left <= heartsTotal) {
      hearts = left;
    }
    if (lockdown) {
      try {
        _refused.addAll([for (final w in extra?['x'] ?? []) w as String]);
      } catch (e) {
        appLog.w('game', 'saved refused words: ${e.runtimeType}');
      }
    }
    // a shared lockdown can be over with tries to spare, and not yet counted
    if (_linkKey != null && lockdown && hearts == 0) over = true;
    // a lockdown daily can be over with tries to spare: no hearts left
    if (!over && entry != null && entry.over) {
      over = true;
      won = entry.won ?? false;
    } else if (over && _limitedDaily && entry != null && entry.over) {
      // a mastermind daily played before it had a limit may have run past it:
      // the replay stops at the limit, the result stays as it was stored
      won = entry.won ?? won;
    }
    if (over && d != null && _linkKey == null) _loadEarned(d.date);
    // a finished blind daily shows the colours it was left with
    if (over && blind && extra != null) _restoreColours(extra);
    if (extra == null) return;
    // the hints bought are back, not paid for again (a finished game shows
    // them on its board and in its summary)
    final back = hintsFromJson(
      extra['hints'],
      boards: 1,
      length: length,
      letters: _letters,
    );
    if (back.isNotEmpty) {
      _picks
        ..clear()
        ..addAll(back);
      if (!over || _linkKey != null) {
        _hints = restoreHints(back, guesses: guesses.length);
      }
    }
    if (over) return;
    // the row, its locks and a blind game's colours as they were left
    _restoreColours(extra, row: true);
  }

  /// What a mastermind said to each of its [n] guesses, as saved; null when it
  /// cannot be read.
  List<List<Mark>>? _savedMarks(Map<String, dynamic> extra, int n) {
    try {
      final out = [
        for (final row in extra['m'] as List)
          [for (final i in row as List) Mark.values[i as int]],
      ];
      return out.length == n && out.every((r) => r.length == length)
          ? out
          : null;
    } catch (e) {
      appLog.w('game', 'saved replies: ${e.runtimeType}');
      return null;
    }
  }

  /// Opens a shared game that has counted and has no history row to show (it
  /// was lost before any guess, or its row is gone): over, with its word.
  void _resumeCounted(Map<String, dynamic>? extra) {
    over = true;
    if (answer.isEmpty && eligible.isNotEmpty) answer = _settled;
    final left = extra?['h'];
    hearts = left is int && left >= 0 && left <= heartsTotal ? left : 0;
    final limit = widget.limit;
    _timeUp = limit != null && _timer.elapsedMs >= limit.inMilliseconds;
  }

  /// Puts back a blind game's colours (the pencil and the notes), and with
  /// [row] the typed row with its locks.
  void _restoreColours(Map<String, dynamic> extra, {bool row = false}) {
    try {
      final inp = extra['in'];
      if (row && inp is Map) input.restore(inp.cast<String, dynamic>());
      final pen = extra['p'];
      if (pen is Map) pencil.restore(pen.cast<String, dynamic>());
      final n = extra['n'];
      if (n is List && n.length == notes.length) {
        for (var r = 0; r < notes.length; r++) {
          final cells = n[r] as List;
          if (cells.length != length) continue;
          for (var i = 0; i < length; i++) {
            final v = cells[i] as int;
            notes[r][i] = v < 0 ? null : Mark.values[v];
          }
        }
      }
    } catch (e) {
      appLog.w(
        'game',
        'the saved notes could not be restored: ${e.runtimeType}',
      );
    }
  }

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

  /// The answer a game that is not a daily was saved with: hashed (`ah`), or in
  /// plain (`a`) when an older version saved it (it is saved hashed at the next
  /// save). Null when there is none, or its word is no longer in the list.
  String? _savedAnswer(Map<String, dynamic> extra) {
    try {
      final h = extra['ah'];
      if (h is String) {
        final w = savedAnswersIn(_pool, [h])?.first;
        if (w == null) appLog.w('game', 'saved answer not in the list');
        return w;
      }
      final a = extra['a'];
      return a is String ? a : null;
    } catch (e) {
      appLog.w('game', 'saved answer: ${e.runtimeType}');
      return null;
    }
  }

  /// The words a rescue that is not a daily was saved with. When they cannot be
  /// read, they are worked out from the answer: the ones drawn for the word
  /// this game was about to have must not stay on its board.
  List<String> _savedGiven(Map<String, dynamic> extra) {
    try {
      final words = [for (final w in extra['o'] as List) w as String];
      if (words.isNotEmpty && words.every((w) => w.length == length)) {
        return words;
      }
    } catch (e) {
      appLog.w('game', 'saved given words: ${e.runtimeType}');
    }
    return rescueOf(widget.bank, answer);
  }

  /// Where this game is kept while it is played, or null when it is not kept (a
  /// practice, a puzzle from a link).
  String? get _saveKey {
    if (widget.practice ||
        (widget.chosen && _linkKey == null) ||
        widget.replay.isNotEmpty) {
      return null;
    }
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
    return 'p|$lang|${mode.name}|$length|$tries${largest ? '|L' : ''}';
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
      if (guesses.isEmpty && over) {
        appState.saveProgress(key, {
          'g': const <String>[],
          'h': hearts,
        }, ms: _ms);
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // (a shared game over but not yet counted is kept whole, to be counted)
    if (over && _linkKey == null) {
      // a blind daily keeps the colours the player pencilled, to show again
      // when the day is opened later (nothing else of it is kept)
      final d = _daily;
      // a daily also keeps the hints bought, to show them on the board again
      if (blind && d != null && d.date.isNotEmpty) {
        appState.saveProgress(key, {
          'p': pencil.toJson(),
          'n': _notesJson(),
          if (_picks.isNotEmpty) 'hints': hintsToJson(_picks),
        });
      } else if (d != null && d.date.isNotEmpty && _picks.isNotEmpty) {
        appState.saveProgress(key, {'hints': hintsToJson(_picks)});
      } else {
        appState.clearProgress(key);
      }
      return;
    }
    // the answer of a game that is not a daily is kept hashed, so it cannot be
    // read in the saved data; a daily needs none (it is drawn from the date)
    String? hashed;
    if (_daily == null && !mastermind) {
      try {
        hashed = savedAnswerHash(answer);
      } catch (e) {
        appLog.w('game', 'could not hash the answer: ${e.runtimeType}');
      }
    }
    appState.saveProgress(key, {
      'ah': ?hashed,
      'g': guesses,
      if (_given.isNotEmpty) 'o': _given,
      'h': hearts,
      if (_refused.isNotEmpty) 'x': _refused.toList(),
      if (mastermind)
        'm': [
          for (final r in marks) [for (final m in r) m.index],
        ],
      'in': input.toJson(),
      'p': pencil.toJson(),
      // the hints bought, so a resumed game keeps them (and is not charged again)
      if (_picks.isNotEmpty) 'hints': hintsToJson(_picks),
      'n': _notesJson(),
      'sm': _stepEnds,
    }, ms: _timer.elapsedMs);
  }

  List<List<int>> _notesJson() => [
    for (final row in notes) [for (final m in row) m?.index ?? -1],
  ];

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
    _look?.stop();
    // (a finished game not yet written needs its analysis: see _toRecord)
    if (_toRecord == null) _jobs.close();
    _timer.removeListener(_tick);
    _timer.dispose();
    ScreenAwake.release();
    _rumble.dispose();
    _nudge.dispose();
    _end.dispose();
    _others.dispose();
    _table?.dispose();
    _flip.stop();
    _scroll.dispose();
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

  void _reset() {
    _end.reset();
    _tiles = null;
    // read with each new game: the equations' pool changes with the day
    _pool = widget.bank.answers(length);
    // the mastermind has no answer: it is whichever word is left at the end
    answer = mastermind
        ? ''
        : _daily?.answer ??
              chooseWord(_pool, widget.bank.drawWeights(length, draw), _rng);
    // Every word the game accepts counts as possible, so a real word that fits
    // every clue is never ruled out behind the player's back. A daily is the
    // exception: only its 3,000 words can be the answer, and the scores
    // (against the chance of each possible answer) are of those. So is a game
    // of packs: which words can be the answer is told before it starts.
    eligible = List.of(
      _daily == null || _daily.date.isEmpty || _curveDaily
          ? _wordsBank.answers(length)
          : _wordsBank.answers(length).take(dailyAnswers),
    );
    keyMarks.clear();
    _given.clear();
    _givenMarks.clear();
    if (rescue) _open(_drawGiven());
    _jobs.close(); // work on the last game's guesses is no longer wanted
    _jobs = JobQueue();
    _epoch++;
    _analysis.clear();
    _analysisFailed = false;
    _flip.stop();
    _keysBefore = null;
    guesses.clear();
    marks.clear();
    notes.clear();
    pencil.clear();
    _hints = GameHints();
    _picks.clear();
    _tray = false;
    _fingers = 0;
    _closeOnUp = false;
    _trayToast = null;
    metrics.clear();
    befores.clear();
    input.clear();
    message = null;
    over = won = _timeUp = false;
    _practiceListed = false;
    _look?.stop();
    _look = null;
    hearts = heartsTotal;
    _refused.clear();
    unlocked = [];
    _carried = const [];
    // score the opening while the first guess is being chosen
    // (nothing is said of the scores of a game whose boards alone show)
    if (analyseWhilePlaying && !widget.bare) {
      warmOpening(
        eligible,
        widget.bank.guessable(length),
        weights: _law,
        blind: blind,
      );
    }
  }

  /// The words this rescue opens with: those of the game played back or of the
  /// link, the ones the date gives a daily, or three drawn now.
  List<String> _drawGiven() {
    final d = _daily;
    if (widget.played case final row? when row.given.isNotEmpty) {
      return row.given;
    }
    if (d == null && widget.played == null) {
      final plain = widget.bank.language.code == 'en';
      return pickRescue(
        [answer],
        randomDraw(_pool, widget.bank.drawWeights(length, Draw.sigmoid), _rng),
        plain: plain,
      );
    }
    return d != null && d.given.isNotEmpty
        ? d.given
        : rescueOf(widget.bank, answer, d?.date ?? '');
  }

  /// Opens a rescue with [words] on its board, in the place of any that were
  /// there: they colour the keys, and leave the words that fit them.
  void _open(List<String> words) {
    if (words.isEmpty || words.any((w) => w.length != length)) return;
    if (_given.isNotEmpty) {
      eligible = List.of(_wordsBank.guessable(length));
      keyMarks.clear();
    }
    final plain = widget.bank.language.code == 'en';
    _given
      ..clear()
      ..addAll(words);
    _givenMarks.clear();
    for (final w in _given) {
      final m = evaluate(answer, w, plain: plain);
      _givenMarks.add(m);
      _colourKeys(w, m);
      eligible = filterEligible(eligible, w, m, plain: plain);
    }
  }

  /// Gives the keys the colours [m] of the row [word]: correct beats present
  /// beats absent.
  void _colourKeys(String word, List<Mark> m) {
    for (var i = 0; i < length; i++) {
      final old = keyMarks[word[i]];
      if (old == null || m[i].index < old.index) keyMarks[word[i]] = m[i];
    }
  }

  void _type(String ch) {
    if (over) return;
    _timer.start();
    ScreenAwake.poke();
    setState(() {
      if (input.type(ch, _letters) >= 0) message = null;
    });
    _save();
  }

  /// Erases the row being typed (a swipe from right to left over it, or shift
  /// and backspace).
  void _clearRow() {
    if (over) return;
    setState(() {
      if (input.clearTyped()) {
        message = null;
        Haptics.fire(Haptic.erase);
      }
    });
    _save();
  }

  void _back() {
    if (over) return;
    ScreenAwake.poke();
    setState(() {
      if (input.back() >= 0) message = null;
    });
    _save();
  }

  final _shift = ShiftTap();
  final _ctrl = ShiftTap.ctrl();

  /// Shift locks the letter under the cursor, or unlocks it.
  void _toggleLockAtCursor() {
    if (over) return;
    setState(() => input.toggleLock(input.cursor));
    Haptics.lockToggled(locked: input.isLocked(input.cursor));
    _save();
  }

  /// Control, in a blind game, cycles the colour of the letter under the
  /// cursor: the one typed there, as it was guessed at that slot, or with the
  /// slot empty the last guess's letter at it.
  void _cycleAtCursor() {
    if (!blind || over || guesses.isEmpty) return;
    Haptics.fire(Haptic.tap);
    final i = input.cursor;
    if (i >= length) return;
    var r = guesses.length - 1;
    if (input.isLetter(i)) {
      while (r >= 0 && guesses[r][i] != input.slot(i)) {
        r--;
      }
      if (r < 0) return;
    }
    _pencil(r, i);
  }

  void _select(int i) {
    if (over) return;
    setState(() {
      // a second tap on a tile locks its letter, or lets it go
      if (input.tap(i)) {
        Haptics.lockToggled(locked: input.isLocked(i));
        appState.gestureUsed(Gesture.lockTile);
      }
    });
    _save();
  }

  /// A double tap on the submitted guesses locks every green found so far,
  /// replacing the locks the player had set. A blind game has no board to tap
  /// (its tiles cycle colours), so it is a double tap on the counts, and the
  /// greens are those pencilled. A double tap on the green hints bought (the
  /// strip under the board) does the same with their letters added.
  void _lockGreens({bool hints = false}) {
    if (over) return;
    final facts = _facts;
    final greens = <(int, String)>[
      for (final (r, w) in _given.indexed)
        for (var i = 0; i < length; i++)
          if (_givenMarks[r][i] == Mark.correct) (i, w[i]),
      for (var r = 0; r < marks.length; r++)
        for (var i = 0; i < length; i++)
          if ((blind
                  ? (_assist
                        ? pencil.shown(facts, guesses[r], r, i)
                        : notes[r][i])
                  : marks[r][i]) ==
              Mark.correct)
            (i, guesses[r][i]),
      if (hints)
        for (final h in _picks)
          if (h.kind == HintKind.green) (h.pos, h.letter),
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

  void _move(int by) {
    if (over) return;
    setState(() => input.move(by));
    _save();
  }

  /// Whether the word typed (every letter in) is not in the list: its tiles go
  /// red, as the enter that follows will refuse it. Never in lockdown, where
  /// the enter costs a heart: red would tell before the guess what it costs.
  bool get _typedUnknown {
    try {
      if (lockdown || !input.complete) return false;
      final word = widget.bank.resolve(
        input.word,
        answers: mastermind ? const [] : [answer],
      );
      // a word added to the list for this game (an answer not in the list)
      // is red like any other word not in the list: it must not stand out
      return !_known.contains(word) &&
          (!widget.bank.valid.contains(word) ||
              widget.bank.added.contains(word));
    } catch (e) {
      appLog.w('game', 'could not check the typed word ${e.runtimeType}');
      return false;
    }
  }

  void _submit() {
    if (over) return;
    ScreenAwake.poke();
    if (!input.complete) {
      Haptics.fire(Haptic.reject);
      _shakeRow();
      setState(
        () => message = input.hasBlank
            ? () => tr.gameFillBlanks
            : equations
            ? () => tr.gameNeedTiles(length)
            : () => tr.gameNeedLetters(length),
      );
      return;
    }
    final word = widget.bank.resolve(
      input.word,
      answers: mastermind ? const [] : [answer],
    );
    if (guesses.contains(word) || _given.contains(word)) {
      Haptics.fire(Haptic.reject);
      _shakeRow();
      setState(() => message = () => tr.gameAlreadyGuessed);
      return;
    }
    // (a game open while its answer left the list can still be won)
    if (!widget.bank.valid.contains(word) && word != answer) {
      // in lockdown a word that is not in the list costs a heart, the first
      // time it is entered
      // (a heart breaking has its own crack)
      final breaks = lockdown && !_refused.contains(word);
      _shakeRow(sound: !breaks);
      if (lockdown) {
        if (_refused.add(word)) {
          setState(_loseHeart);
        } else {
          Haptics.fire(Haptic.reject);
          setState(() => message = () => tr.gameNotInWordList);
        }
        return;
      }
      Haptics.fire(Haptic.reject);
      setState(
        () => message = equations
            ? () =>
                  equationProblem(word, date: _daily?.date) ??
                  tr.gameNotAnEquation
            : themed
            ? () => tr.gameNotAPlaceName
            : () => tr.gameNotInWordList,
      );
      return;
    }
    setState(() => _apply(word));
  }

  /// A word that is not in the list: it costs a heart, which breaks with a
  /// rumble and a crack. With no hearts left the game is lost.
  void _loseHeart() {
    if (hearts <= 0) return;
    hearts--;
    message = () => lockdownBadWord;
    Haptics.fire(Haptic.heartBreak);
    Sounds.crack();
    if (!Motion.off(context)) _rumble.forward(from: 0);
    if (hearts == 0) {
      over = true;
      won = false;
      message = null;
      input.clear();
      _end.begin(won: false);
      _finish();
      _end.play();
    }
    _saveDaily();
  }

  /// Keeps a daily's progress, with the hearts it has left.
  void _saveDaily() {
    _save();
    final d = _daily;
    if (d == null || widget.practice || _asFree) return;
    appState.saveDaily(
      widget.bank.language.code,
      d.date,
      guesses,
      won: over ? won : null,
      mode: mode,
      hearts: lockdown ? hearts : null,
    );
  }

  /// Begins the flip of the row about to be made: its tiles turn over one
  /// after the other, the keys take their colours tile by tile ([keys] is what
  /// they showed) and the end panel comes when the last tile is round. A flip
  /// still running from the guess before is over at once: nothing queues.
  void _startFlip(Map<String, Mark> keys) {
    _flip.stop();
    _keysBefore = null;
    // with nothing to turn the row is shown at once, with one sound for it
    if (Motion.off(context)) {
      Sounds.tile();
      return;
    }
    _keysBefore = keys;
    _flip.start(
      guesses.length,
      length,
      onChange: () {
        if (!mounted) return;
        // (a tile has just shown its colour)
        // (a styled tile sounds for itself, see FlipReveal)
        if (_flip.running && (tileLook.bare || (blind && !won))) Sounds.tile();
        // (while it turns only the keys change, and they listen to it)
        if (_flip.running) return;
        setState(() => _keysBefore = null);
        _end.play();
      },
    );
  }

  /// What the keys show while a row flips: what they showed before it, and the
  /// colours of the tiles that have turned so far.
  Map<String, Mark> get _keysSoFar {
    final before = _keysBefore;
    if (before == null) return keyMarks;
    try {
      final r = _flip.row;
      if (r < 0 || r >= guesses.length) return keyMarks;
      final shown = Map.of(before);
      for (var i = 0; i < _flip.turned && i < length; i++) {
        final k = guesses[r][i];
        final old = shown[k];
        // correct beats present beats absent
        if (old == null || marks[r][i].index < old.index) {
          shown[k] = marks[r][i];
        }
      }
      return shown;
    } catch (e) {
      appLog.w('flip', 'could not colour the keys ${e.runtimeType}');
      return keyMarks;
    }
  }

  /// Shakes the row being typed a little, to the side, for a refused enter.
  void _shakeRow({bool sound = true}) {
    if (sound) Sounds.reject();
    if (!Motion.off(context)) _nudge.forward(from: 0);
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

  /// The word a lost mastermind had: the first of those left that can be one.
  String get _settled {
    final day = _daily == null || _daily.date.isEmpty ? null : _daily.date;
    return eligible.where((w) => widget.bank.canAnswer(w, day)).firstOrNull ??
        eligible.first;
  }

  /// Plays [word], which has been checked. [restoring] replays a saved daily
  /// guess: it is not saved or recorded again.
  void _apply(String word, {bool restoring = false, List<Mark>? given}) {
    final List<Mark> m;
    if (mastermind) {
      // the word dodges: it answers as one of the words still possible would
      // (a saved game gives what it said), and the guess that is that word wins
      m =
          given ??
          (largest
              ? mastermindLargest(eligible, word, can: widget.bank.canAnswer)
              : _daily != null && _daily.date.isNotEmpty
              // a daily draws its replies from the date: the same for everyone
              ? mastermindDailyAnswer(
                  widget.bank,
                  _daily.date,
                  guesses,
                  marks,
                  word,
                )
              : mastermindReply(
                  eligible,
                  word,
                  _rng,
                  can: widget.bank.canAnswer,
                ));
      if (m.every((x) => x == Mark.correct)) answer = word;
    } else {
      // an equation that is the answer with only what is commutative moved,
      // and that every clue so far allows, is the answer
      if (equations) {
        answer = settledEquation(answer, word, guesses, marks);
      }
      m = evaluate(
        answer,
        word,
        blind: blind,
        plain: widget.bank.language.code == 'en',
      );
    }
    if (!restoring) _startFlip(Map.of(keyMarks));
    guesses.add(word);
    _stepEnds.add(restoring ? null : _timer.elapsedMs);
    marks.add(m);
    widget.versus?.row(guesses.length - 1, m.map(colourCode).join(), word);
    if (blind) notes.add(List.filled(length, null));
    _colourKeys(word, m);
    final after = filterEligible(
      eligible,
      word,
      m,
      blind: blind,
      plain: widget.bank.language.code == 'en',
    );
    final measured = scoreGuess(
      eligible,
      word,
      after.length,
      // (an endless game has no tries to run out of)
      finalTry: !_endless && guesses.length >= tries,
      solved: word == answer,
      triesLeft: _endless ? 99 : tries - (guesses.length - 1),
      weights: _law,
      afterWords: after,
      // skill is measured against the best real guess, which the
      // background analysis is still finding out
      provisional: analyseWhilePlaying,
      fresh: freshLetters(word, _known.take(_known.length - 1)),
      // the places of a blind game's greens are not shown
      greens: blind ? 0 : knownGreens(_knownMarks.take(_knownMarks.length - 1)),
      blind: blind,
    );
    // a reply with no chance in it has no luck
    metrics.add(largest ? measured.withoutLuck() : measured);
    befores.add(eligible);
    eligible = after;
    _lookAheadSoon();
    // work the guess out now, in the background, one at a time: the best
    // real split (for its skill) and the picks and plots of the review
    final before = befores.last;
    final index = guesses.length - 1;
    final epoch = _epoch;
    if (analyseWhilePlaying && !widget.bare) {
      final job = _jobs.add(() async {
        await _flip.rest();
        return analyseOffThread(
          before,
          // in lockdown skill is measured against the guesses that were
          // allowed
          lockdown
              ? lockedGuesses(
                  widget.bank.guessable(length),
                  guesses.take(index).toList(),
                  marks.take(index).toList(),
                )
              : widget.bank.guessable(length),
          weights: _law,
          // (the mastermind's word is not settled until the end)
          answer: mastermind ? null : answer,
          blind: blind,
        );
      });
      _analysis.add(job);
      job.then<void>(
        (land) {
          if (epoch != _epoch) return;
          void put() => metrics[index] = metrics[index].withLandscape(land);
          // (a page already left still writes the game with its skill)
          mounted ? setState(put) : put();
        },
        onError: (Object e) {
          appLog.w('game', 'could not analyse a guess: ${e.runtimeType}');
          if (epoch == _epoch) _analysisFailed = true;
        },
      );
    } else {
      _analysis.add(null);
    }
    _afterGuess(word, m, restoring);
  }

  /// What follows a guess, scored or not: the row moves on, a lockdown locks its
  /// greens and the game may end.
  void _afterGuess(String word, List<Mark> m, bool restoring) {
    final solved = word == answer;
    input.next();
    // in lockdown a letter in the right place is locked for the rest of the game
    if (lockdown && !solved) {
      input.lockFixed([
        for (var i = 0; i < length; i++)
          if (m[i] == Mark.correct) (i, word[i]),
      ]);
    }
    message = null;
    if (solved || (tries > 0 && guesses.length >= tries)) {
      over = true;
      won = solved;
      // a mastermind daily lost has no word: the game settles on any word that
      // fits every reply
      if (!solved && mastermind && eligible.isNotEmpty) {
        answer = _settled;
      }
      // nothing is kept once the game is over: no letter stays locked
      input.clear();
      if (!restoring) {
        Haptics.fire(solved ? Haptic.win : Haptic.lose);
        _end.begin(won: solved);
        _finish();
        // (with a flip running it follows the last tile)
        if (!_flip.running) _end.play();
      }
    }
    if (!restoring) _saveDaily();
  }

  /// Whether this practice game is already in the history (it is there once).
  bool _practiceListed = false;

  /// Writes the finished practice game to the history, marked as not scored:
  /// it is in the list, and nothing that scores reads it. A link that carried
  /// guesses is someone else's game, and is not written.
  void _listPractice() {
    if (_practiceListed || widget.replay.isNotEmpty) return;
    _practiceListed = true;
    try {
      // the mastermind has no word when it ends unsolved: any word that fits
      // every reply stands in for it
      final word = answer.length == length
          ? answer
          : (eligible.isEmpty ? '' : eligible.first);
      if (word.length != length) return;
      appState.recordHistory(
        lang: widget.bank.language.code,
        mode: mode,
        length: length,
        tries: _triesKept,
        given: _given,
        pool: pool,
        answers: [word],
        won: won,
        guesses: [
          for (var i = 0; i < metrics.length; i++)
            guessRowOf(i, metrics[i]).withMs(_stepMs(i)),
        ],
        draw: draw,
        largest: largest,
        ms: _ms,
        unscored: true,
        // a past daily played as practice keeps its date, so the day is
        // known to have been played here (#284)
        daily: _daily?.date ?? '',
      );
    } catch (e) {
      appLog.w('game', 'could not list a practice game: ${e.runtimeType}');
    }
  }

  /// The finished game counts towards the statistics and achievements. Skill
  /// is final only once every guess has been analysed, so that is waited for.
  /// Looks the answer up when the game is over; before that only the words the
  /// clues still allow are looked up (see [AnswerLookup]), because a lookup
  /// names its word in its address and one made for the answer alone would show
  /// it to anyone who watches the requests.
  void _lookupAnswer() {
    if (!over || !prefetchDefinitions || _noDictionary || answer.isEmpty) {
      return;
    }
    final look = _look;
    if (look != null) {
      look.finish(answer);
    } else {
      final lang = widget.bank.language;
      Wiktionary.shared.prefetch(answer, lang.code, lang.wikt);
    }
  }

  /// Starts the look-ahead of the answer's entry once the clues leave only a
  /// few words that can be it.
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
    if (_noDictionary || over || !prefetchDefinitions) return;
    if (widget.theirs != null) return;
    try {
      final look = _look ??= AnswerLookup(
        widget.bank.language.code,
        widget.bank.language.wikt,
      );
      final answers = _answerSet ??= widget.bank.answers(length).toSet();
      look.offer(eligible.where(answers.contains));
    } catch (e) {
      appLog.w('game', 'look-ahead failed: ${e.runtimeType}');
    }
  }

  AnswerLookup? _look;
  Set<String>? _answerSet;

  void _finish() {
    _lookupAnswer();
    _timer.stop();
    ScreenAwake.release();
    _clearToasts();
    // practice is listed in the history and nothing else
    if (widget.practice) {
      _listPractice();
      return;
    }
    widget.versus?.ended(List.of(guesses), won: won);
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
      final traits = gameTraits(metrics);
      // an endless game is kept with the tries it took: a record has at least one
      final triesKept = _triesKept;
      GameResult result({
        int streak = 0,
        String? style,
        bool styleChanged = false,
        int stylesHeld = 0,
      }) => GameResult(
        mode: mode,
        hearts: heartsTotal,
        heartsLeft: hearts,
        lang: widget.bank.language.code,
        length: length,
        tries: triesKept,
        pool: pool,
        used: guesses.length,
        won: won,
        largest: largest,
        ms: _ms,
        skills: [for (final m in metrics) m.skill],
        // (a reply with no chance in it has no luck to average)
        luck: largest ? null : traits.luck,
        risk: traits.risk,
        maxBits: traits.maxBits,
        daily: d != null && !_asFree,
        date: _asFree ? '' : d?.date ?? '',
        dailyStreak: streak,
        style: style,
        styleChanged: styleChanged,
        stylesHeld: stylesHeld,
        hints: _hints.kinds,
      );
      final played = result();
      // the game goes in the history as it was played (the guesses are the
      // facts, the scores can be worked out again), then the playstyle is read
      // from the last 100 games with this one in them, and the day goes in the
      // log, so the streak and the style it leaves are known to the
      // achievements; skill is final here, so the double fire can be judged
      // (a lockdown game lost to bad words before any guess has nothing to review)
      int? savedId;
      if (guesses.isNotEmpty) {
        savedId = appState.recordHistory(
          lang: widget.bank.language.code,
          mode: mode,
          length: length,
          tries: triesKept,
          pool: pool,
          answers: [answer],
          won: won,
          guesses: [
            for (var i = 0; i < metrics.length; i++)
              guessRowOf(i, metrics[i]).withMs(_stepMs(i)),
          ],
          daily: d?.date ?? '',
          draw: draw,
          largest: largest,
          ms: _ms,
          hinted: _hints.kinds.isNotEmpty,
          past: widget.past,
          given: _given,
        );
      }
      final code = widget.bank.language.code;
      final rated = appState.updateStyle(lang: code, mode: mode);
      final streak = d == null || _asFree
          ? 0
          : appState.recordDaily(
              d.date,
              played.dailyTier,
              lang: code,
              mode: mode,
            );
      unlocked = topLevels(
        appState.recordGame(
          result(
            streak: streak,
            style: rated.style?.id,
            styleChanged: rated.changed,
            stylesHeld: appState.stylesHeldOf(code, mode).length,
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
      // the end panel lists what was earned: a knock for each step of it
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

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    if (_shift.tapped(e)) {
      _toggleLockAtCursor();
      return KeyEventResult.handled;
    }
    if (_ctrl.tapped(e) && blind) {
      _cycleAtCursor();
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
      final ch = e.character!.toLowerCase();
      _type(equations ? typedEquationChar(ch) : ch);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (widget.bare) {
      return PinchSquish(mode: mode, builder: (_) => _grid());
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
              endless: _endless,
              tiles: equations,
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
                constraints: const BoxConstraints(maxWidth: 480),
                child: Stack(
                  children: [
                    Column(
                      children: [
                        // the tries left and the pills float over the foot of the
                        // boards, which run on beneath them (see [_grid]'s padding)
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
                                  builder: (_) => _shake(_grid()),
                                ),
                              ),
                              if (!over && !(_hintable && _tray))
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
                        if (!over && _hintable && _tray) ...[
                          Center(child: _shake(_statusBlock(c))),
                          _trayView(c),
                        ],
                        if (!over && !(_hintable && _tray))
                          RepaintBoundary(
                            child: ListenableBuilder(
                              listenable: _flip,
                              builder: (_, _) => _keyboard(c),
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

  /// [child] shaken while a heart breaks: it jolts from side to side and
  /// settles, with the strength dying away.
  Widget _shake(Widget child) => AnimatedBuilder(
    animation: _rumble,
    child: child,
    builder: (context, child) {
      final t = _rumble.value;
      final k = t == 0 || t == 1 ? 0.0 : (1 - t);
      return Transform.translate(
        offset: Offset(sin(t * 38) * 4 * k, cos(t * 31) * 2 * k),
        child: child,
      );
    },
  );

  Widget _grid() {
    final c = Theme.of(context).colorScheme;
    final facts = _facts;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 6.0;
        // the counts of a blind game are two more tiles, to the right of the
        // row, 8 and 6 from it and from each other
        // the info dot of a themed row, with as much room on the left so the
        // tiles stay in the middle
        const dotSlot = placeSlot;
        // the senders' marks beside the rows: a themed row has room for them
        // left of its tiles, any other may need smaller tiles
        final beside = !themed && !_marks.isEmpty;
        final side = themed ? 16.0 : _marks.side(overlap: !blind);
        final tile = blind
            ? min(
                56.0,
                (box.maxWidth - 2 * side - gap * (length - 1) - 14) /
                    (length + 2),
              )
            : min(
                56.0,
                (box.maxWidth -
                        2 * side -
                        (themed ? 2 * dotSlot : 0) -
                        gap * (length - 1)) /
                    length,
              );
        // the colour a tile shows: the counts' or the player's own in blind
        Mark? markAt(int r, int i) => r < marks.length
            ? (blind
                  ? (over && won && r == guesses.length - 1
                        // the winning guess is all green
                        ? _real(r)[i]
                        : _assist
                        ? pencil.shown(facts, guesses[r], r, i)
                        : notes[r][i])
                  : marks[r][i])
            : null;
        // a finished game won: the bulbs of the hints bought on its last row
        final bulbs = over && won && guesses.isNotEmpty
            ? hintBulbs(guesses.last, _picks)
            : const <int, HintKind>{};
        // a themed row puts its gap under the tiles itself, so its info dot
        // can be touched over the whole pitch of the row
        Widget marked(int r, Widget row) => beside
            ? MarkedRow(
                marks: _sideMarks(
                  r,
                  tile,
                  SenderMarkGroup(
                    _marksAt(r),
                    tries: tries,
                    chipFrom: blind ? 2 : 3,
                    height: _rowHeight(r, tile),
                  ),
                ),
                child: row,
              )
            : row;
        Widget rowAt(int r) => Padding(
          key: _rowKeys.putIfAbsent(r, GlobalKey.new),
          padding: EdgeInsets.only(bottom: themed ? 0 : gap),
          child: marked(
            r,
            _withTrailing(
              r,
              tile,
              SpokenRow(
                label: _rowLabel(r, markAt),
                child: _swipeClear(
                  r,
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < length; i++) ...[
                        if (i > 0) const SizedBox(width: gap),
                        HopTile(
                          hop: over && won && r == guesses.length - 1
                              ? _end.hop
                              : null,
                          index: i,
                          count: length,
                          child: _tile(
                            c,
                            tile,
                            r < guesses.length
                                ? guesses[r][i]
                                : (r == guesses.length ? input.slot(i) : ''),
                            markAt(r, i),
                            active: r == guesses.length && !over,
                            cursor:
                                r == guesses.length &&
                                !over &&
                                i == input.cursor,
                            key: ValueKey('tile-$r-$i'),
                            seed: tileSeed(_tilesId, r, i),
                            flip: (markAt(r, i), r < guesses.length),
                            // a blind row being revealed has no colours to
                            // sound: it keeps the plain flips (see _startFlip)
                            sounding: r == _flip.row
                                ? !blind || won
                                : blind && r < guesses.length && !over,
                            flipDelay: r == _flip.row
                                ? Flips.delayOf(i, length)
                                : Duration.zero,
                            flipDuration: r == _flip.row
                                ? Flips.tile
                                : Flips.quick,
                            bad: r == guesses.length && !over && _typedUnknown,
                            helper:
                                r < marks.length &&
                                blind &&
                                facts.tile(r, i) != null &&
                                !(won && over && r == guesses.length - 1),
                            wrong:
                                blind &&
                                _assist &&
                                !over &&
                                r < marks.length &&
                                pencil.wrong(facts, r, i),
                            seen: blind && _assist && !over && r < marks.length
                                ? pencil.seen(facts, guesses[r], r, i)
                                : null,
                            missed: blind && over && _missed(r, i),
                            hint: r == guesses.length - 1 ? bulbs[i] : null,
                            locked: r == guesses.length && input.isLocked(i),
                            fixed: r == guesses.length && input.isFixed(i),
                            squished: _squished(r),
                            onTap: r == guesses.length && !over
                                ? () => _select(i)
                                : blind && r < guesses.length && !over
                                ? () => _pencil(r, i)
                                : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        );

        // a row a rescue opens with: the board's own tiles, on a panel
        Widget givenAt(int r) => Padding(
          padding: const EdgeInsets.only(bottom: gap),
          child: SpokenRow(
            label: givenRowLabel(r + 1, _given[r], _givenMarks[r]),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) const SizedBox(width: gap),
                  MarkTile(
                    _given[r][i],
                    key: ValueKey('given-$r-$i'),
                    seed: tileSeed(_tilesId, 'given', r, i),
                    mark: _givenMarks[r][i],
                    size: tile,
                    squished: appState.squishIn(mode),
                  ),
                ],
              ],
            ),
          ),
        );
        final given = [
          if (_given.isNotEmpty)
            GivenRows(
              key: _givenKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [for (var r = 0; r < _given.length; r++) givenAt(r)],
              ),
            ),
        ];
        final locks = !blind && !over && _known.isNotEmpty;

        // the row being typed stays above the tries left and the pills
        _follower.follow(
          (
            guesses.length,
            input.slots.join(','),
            _floatH,
            box.maxHeight,
            over,
            appState.squishIn(mode),
          ),
          rows: () => [if (!over) _rowKeys[guesses.length]],
          cover: _hintable && _tray ? 0 : _floatH,
          animate: !Motion.off(context),
        );

        return SingleChildScrollView(
          key: const ValueKey('boards-scroll'),
          controller: _scroll,
          // when the game is over the end panel covers the lower half: room
          // under the last row so it can be scrolled above it, while the boards
          // run on beneath for when the panel is lowered
          // a themed board runs to the screen's edges: its rows keep the
          // 16 dp page edge as part of the info dot's touch area
          padding: EdgeInsets.fromLTRB(
            themed ? 0 : (beside ? SenderMarks.markEdge : 11),
            8,
            themed ? 0 : (beside ? SenderMarks.markEdge : 11),
            8 +
                (over
                    ? ResizablePanel.restHeight(context)
                    : (_hintable && _tray ? 0 : _floatH)),
          ),
          child: PinchWheel(
            mode: mode,
            child: StillBoards(
              child: Center(
                child: Column(
                  children: [
                    // the submitted guesses, gaps between the rows included, are
                    // one place to double tap for the greens
                    if (!locks)
                      ...given
                    else
                      GestureDetector(
                        key: const ValueKey('greens-area'),
                        behavior: HitTestBehavior.opaque,
                        onDoubleTap: _lockGreens,
                        child: Column(
                          children: [
                            ...given,
                            for (var r = 0; r < guesses.length; r++) rowAt(r),
                          ],
                        ),
                      ),
                    for (
                      var r = locks ? guesses.length : 0;
                      r < _boardRows;
                      r++
                    )
                      rowAt(r),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Whether row [r] is a thin strip: with the mode's squish on, every row but
  /// the one being typed. A blind game still on keeps its guessed rows full:
  /// their tiles are tapped to pencil them.
  bool _squished(int r) =>
      appState.squishIn(mode) &&
      (over || (blind ? r > guesses.length : r != guesses.length));

  double _rowHeight(int r, double tile) =>
      _squished(r) ? MarkTile.squishedHeight : tile;

  /// The senders' [marks] beside row [r]: never making a strip higher.
  Widget _sideMarks(int r, double tile, Widget marks) => !_squished(r)
      ? marks
      : SizedBox(
          height: MarkTile.squishedHeight,
          child: OverflowBox(
            minHeight: 0,
            maxHeight: markSize,
            alignment: Alignment.centerLeft,
            child: marks,
          ),
        );

  /// What a screen reader says of row [r] (#343): the guess with the colours
  /// it shows ([markAt]), or the row being typed; null for one still to come.
  String? _rowLabel(int r, Mark? Function(int r, int i) markAt) {
    if (r < guesses.length) {
      return guessRowLabel(
        r + 1,
        guesses[r],
        [for (var i = 0; i < length; i++) markAt(r, i)],
        counts: blind && r < marks.length
            ? (
                marks[r].where((m) => m == Mark.correct).length,
                marks[r].where((m) => m == Mark.present).length,
              )
            : null,
      );
    }
    return r == guesses.length && !over ? typedRowLabel(input) : null;
  }

  /// A swipe from right to left over [row], when it is the one being typed
  /// ([typing]), erases it.
  /// A swipe along a row clears it: the row being typed, or (blind) the
  /// colours pencilled on a submitted row, except those the counts settled.
  ///
  /// Every row is built the same way, whatever it is (typed, submitted, still
  /// to come): a row that changed its place in the tree when its guess was
  /// made would lose its tiles, and with them the flip that had just begun.
  Widget _swipeClear(int r, Widget row) {
    final typing = !over && r == guesses.length;
    return SwipeClear(
      onClear: over
          ? null
          : typing
          ? () {
              _clearRow();
              appState.gestureUsed(Gesture.swipeClear);
            }
          : blind && r < guesses.length
          ? () {
              _clearColours(r);
              appState.gestureUsed(Gesture.swipeClear);
            }
          : null,
      // a refused enter shakes the row being typed a little, to the side
      child: AnimatedBuilder(
        animation: _nudge,
        child: row,
        builder: (context, child) {
          final t = typing ? _nudge.value : 0.0;
          return Transform.translate(
            offset: Offset(sin(t * pi * 4) * 5 * (1 - t), 0),
            child: child,
          );
        },
      ),
    );
  }

  void _clearColours(int r) {
    try {
      setState(() {
        pencil.clearRow(guesses[r], r);
        for (var i = 0; i < length; i++) {
          notes[r][i] = null;
        }
      });
      _save();
    } catch (e) {
      appLog.w('blind', 'could not clear a row ${e.runtimeType}');
    }
  }

  /// A tap on tile [i] of submitted guess [r] in a blind game. With the colour
  /// logic off the tile takes the next colour of none, grey, yellow, green;
  /// on, the next one that keeps the rules, and a toast says why one was
  /// passed over.
  /// The real colours of guess [r] of a blind game, tile by tile (what
  /// [marks] keeps are the counts only).
  List<Mark> _real(int r) =>
      evaluate(answer, guesses[r], plain: widget.bank.language.code == 'en');

  /// At the end of a blind game: whether the colour pencilled on tile [i] of
  /// guess [r] was not the real one (a tile left plain, or one the counts
  /// coloured, is never missed).
  bool _missed(int r, int i) {
    if (r >= marks.length || r >= guesses.length) return false;
    if (_assist && _facts.tile(r, i) != null) return false;
    final own = _assist ? pencil.own(guesses[r], r, i) : notes[r][i];
    return own != null && own != _real(r)[i];
  }

  void _pencil(int r, int i) {
    if (!_assist) {
      setState(() => notes[r][i] = _nextNote(notes[r][i]));
      _save();
      return;
    }
    late final String? why;
    setState(() => why = pencil.tap(_facts, guesses[r], r, i));
    _save();
    if (why == null) return;
    showToast(context, why!);
  }

  /// The guesses with their counts, for the pencil's rules.
  List<BlindRow> get _rows => [
    for (var r = 0; r < marks.length; r++)
      BlindRow(
        guesses[r],
        marks[r].where((m) => m == Mark.correct).length,
        marks[r].where((m) => m == Mark.present).length,
      ),
  ];

  /// What a blind game's counts settle at a glance, marked for the player
  /// (with the colour logic on): the tiles the obvious rules fix (one guess's
  /// counts, given the tiles already fixed: `blind_obvious.dart`), which the
  /// player cannot change and which carry a small dot, and the letters those
  /// rules put in the word or out of it. What only follows from several
  /// guesses weighed together is left to the player; the red dots on what
  /// they pencil are the plain ones (what the counts and the coloured tiles
  /// show at once, the laws of one letter included). Worked out from the guesses and
  /// their counts alone (never from the words that fit, which would give the
  /// answer away), once for each guess made.
  BlindFacts get _facts {
    if (!_assist) return BlindFacts.none;
    // a won game adds nothing to the colours: its last row is all green on
    // its own, and the other rows stay as they were before it
    final rows = _rows;
    return BlindLogic.settle(
      won && over && rows.isNotEmpty ? rows.sublist(0, rows.length - 1) : rows,
      alphabet: _letters,
      level: BlindLevel.obvious,
    );
  }

  /// The colour after [m] in the cycle a tap goes through: none, grey (the
  /// commonest), yellow, green, and round to none.
  static Mark? _nextNote(Mark? m) => switch (m) {
    null => Mark.absent,
    Mark.absent => Mark.present,
    Mark.present => Mark.correct,
    Mark.correct => null,
  };

  Widget _withTrailing(int r, double tile, Widget row) {
    if (blind) {
      final done = r < marks.length;
      var green = 0, yellow = 0;
      if (done) {
        green = marks[r].where((m) => m == Mark.correct).length;
        yellow = marks[r].where((m) => m == Mark.present).length;
      }
      // every row has its two boxes, greyed and with no number until its
      // guess is made; then both flip to their counts at once, with the first
      // letter tile, as a tile does
      final strip = _squished(r);
      Widget count(int n, Mark mark, String kind) => FlipReveal(
        value: done,
        epoch: _flip.epoch,
        builder: (context, shown) => shown == true
            ? (strip
                  ? MarkTile(
                      '$n',
                      key: ValueKey('count-$r-$kind'),
                      seed: tileSeed(_tilesId, r, kind),
                      mark: mark,
                      size: tile,
                      squished: true,
                    )
                  : CountSquare(
                      n,
                      mark,
                      key: ValueKey('count-$r-$kind'),
                      size: tile,
                    ))
            : Container(
                key: ValueKey('count-$r-$kind'),
                width: tile,
                height: _rowHeight(r, tile),
                decoration: BoxDecoration(
                  color: tonesOf(context).s2,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
      );
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          row,
          const SizedBox(width: 8),
          GestureDetector(
            key: ValueKey('counts-$r'),
            behavior: HitTestBehavior.opaque,
            onDoubleTap: done ? _lockGreens : null,
            // (the row says its counts)
            excludeFromSemantics: true,
            child: ExcludeSemantics(
              child: Row(
                children: [
                  count(green, Mark.correct, 'g'),
                  const SizedBox(width: 6),
                  count(yellow, Mark.present, 'y'),
                ],
              ),
            ),
          ),
        ],
      );
    }
    if (themed) {
      final place = r < guesses.length ? Geography.placeOf(guesses[r]) : null;
      // a slot each side and the page edge beyond it: the right one is the
      // info dot's touch area, 48 wide and the row's pitch high
      const gap = 6.0;
      return Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: placeArea,
            height: _rowHeight(r, tile),
            child: _marks.isEmpty
                ? null
                : Padding(
                    padding: const EdgeInsets.only(right: 3),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _sideMarks(
                        r,
                        tile,
                        SenderMarkGroup(
                          _marksAt(r),
                          tries: tries,
                          leftward: true,
                          height: _rowHeight(r, tile),
                        ),
                      ),
                    ),
                  ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: gap),
            child: row,
          ),
          SizedBox(
            width: placeArea,
            height: _rowHeight(r, tile) + gap,
            child: place == null
                ? null
                : PlaceDot(
                    place,
                    key: ValueKey('place-dot-$r'),
                    slot: placeSlot,
                    below: gap,
                    small: _squished(r),
                  ),
          ),
        ],
      );
    }
    return row;
  }

  /// One tile. With [flip] (what it shows: its mark and whether it is
  /// submitted) it turns over when that changes, after [flipDelay].
  Widget _tile(
    ColorScheme c,
    double size,
    String ch,
    Mark? m, {
    required bool active,
    bool cursor = false,
    bool locked = false,
    bool fixed = false,
    bool helper = false,
    bool wrong = false,
    Mark? seen,
    bool missed = false,
    HintKind? hint,
    bool bad = false,
    Key? key,
    int? seed,
    VoidCallback? onTap,
    (Mark?, bool)? flip,
    bool squished = false,
    bool sounding = false,
    Duration flipDelay = Duration.zero,
    Duration flipDuration = Flips.tile,
  }) {
    Widget face(Mark? mark) => MarkTile(
      ch,
      key: key,
      seed: seed,
      mark: mark,
      size: size,
      onTap: onTap,
      cursor: cursor,
      locked: locked,
      fixed: fixed,
      helper: helper,
      wrong: wrong,
      seen: seen,
      missed: missed,
      hint: hint,
      bad: bad,
      squished: squished,
    );
    if (flip == null) return face(m);
    // a letter typed pops its tile; a guess made turns it over
    return LetterPop(
      letter: active ? ch : '',
      child: FlipReveal(
        value: flip,
        delay: flipDelay,
        duration: flipDuration,
        epoch: _flip.epoch,
        markOf: (v) => (v as (Mark?, bool)).$1,
        sounding: sounding,
        builder: (context, v) => face((v as (Mark?, bool)).$1),
      ),
    );
  }

  /// The status line under the boards: 14, dim, centred.
  TextStyle _lineStyle() => TextStyle(
    fontSize: 14,
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: dimAlpha),
  );

  Widget _line(String text) =>
      Text(text, textAlign: TextAlign.center, style: _lineStyle());

  /// [_line], said again by a screen reader when it changes.
  Widget _spokenLine(String text) =>
      Semantics(container: true, liveRegion: true, child: _line(text));

  Widget _status(ColorScheme c) {
    if (message case final said?) {
      return Text(said(), style: TextStyle(color: c.error));
    }
    if (over) return const SizedBox();
    // the daily never shows the helper: only the tries left
    final h = _daily != null || blind || themed || equations
        ? Helper.off
        : appState.helper;
    if (_endless) {
      return _line(
        guesses.isEmpty
            ? (rescue
                  ? tr.rescueSub
                  : largest
                  ? tr.gameNoLimitLargest
                  : tr.gameNoLimitDodge)
            : tr.gameGuessCount(guesses.length),
      );
    }
    final n = tries - guesses.length;
    final triesLeft = tr.gameTriesLeft(n);
    final left = lockdown
        ? '${tr.gameHeartCount(hearts)} · $triesLeft'
        : triesLeft;
    if (guesses.isEmpty) return _spokenLine(left);
    final m = metrics.last;
    final parts = <(String, String?)>[
      if (h.showSkill)
        (
          tr.gameSkillValue(m.ready ? m.skill.toStringAsFixed(1) : '…'),
          'skill',
        ),
      if (h.showLuck) (tr.gameLuckValue(luckText(m.luck)), 'luck'),
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (parts.isNotEmpty)
          Text.rich(
            metricParts(c, [
              ('${tr.gameLastGuess} · ', null),
              for (final (i, p) in parts.indexed) ...[
                if (i > 0) (' · ', null),
                p,
              ],
            ]),
            textAlign: TextAlign.center,
            style: _lineStyle(),
          ),
        _spokenLine(
          h.showWordsLeft
              ? '${tr.gamePossibleWords(eligible.length)} · $left'
              : left,
        ),
      ],
    );
  }

  /// The law the answer was drawn by, as weights; null when every possible
  /// word was as likely as the next (frequency off, and every daily).
  Map<String, int>? get _law =>
      dailyBankOf(widget.bank, mode, _daily?.date ?? '').law(length, draw);

  GameRecord _record() => GameRecord(
    bank: widget.bank,
    kind: drawKindOf(
      draw,
      daily: _daily?.date ?? '',
      mode: mode,
      chosen: widget.chosen,
    ),
    daily: _daily != null && _daily.date.isNotEmpty,
    blind: blind,
    lockdown: lockdown,
    length: length,
    poolSize: pool,
    answer: answer,
    guesses: List.of(guesses),
    marks: List.of(marks),
    metrics: List.of(metrics),
    befores: List.of(befores),
    finalEligible: eligible,
    won: won,
    tries: tries,
    given: List.of(_given),
    weights: _law,
    analysis: List.of(_analysis),
    luckless: largest,
    ms: over && _timed ? _ms : null,
    // (a friend's guesses were replayed, not played: no step has a time)
    stepMs: widget.theirs != null
        ? const []
        : [for (var i = 0; i < guesses.length; i++) _stepMs(i)],
    unscored:
        widget.played?.unscored ??
        (widget.theirs == null && widget.practice && !widget.past),
    theirName: widget.theirs == null ? null : widget.theirName,
  );

  /// Whether the game over panel says how the game was played: from the step
  /// of skill, luck and risk.
  bool get _showSummary =>
      metrics.isNotEmpty && appState.stepOpen('skill, luck and risk');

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
                        tries: rescue ? _triesKept : tries,
                        answers: [answer],
                      ),
                ),
              ))
        ..addListener(() {
          if (mounted) setState(() {});
        });

  bool _sendersGone = false;

  /// Whether the end sheet is up: the last guess has turned over, and what
  /// follows it is done.
  bool get _panelUp => over && !_flip.running && !_end.holding;

  /// Who plays this versus, and whose boards are on show once it is over here.
  late final VersusTable? _table = switch (widget.versus) {
    final v? => VersusTable(
      v,
      bank: widget.bank,
      answers: [_daily?.answer ?? answer],
      length: length,
      tries: tries,
      draw: draw,
      given: _given,
      mine: () => (
        boards: [
          [for (var r = 0; r < marks.length; r++) _real(r)],
        ],
        score: won ? guesses.length : null,
      ),
    ),
    _ => null,
  };

  /// The boards of another player of this versus, as their game ended.
  Widget _boardsOf(VersusSeat seat) => GamePage(
    bank: widget.bank,
    mode: mode,
    daily: _daily,
    practice: true,
    linkKey: widget.linkKey,
    draw: draw,
    replay: seat.guesses,
    replayColours: seat.colours,
    theirs: const PreferredSize(
      preferredSize: Size.zero,
      child: SizedBox.shrink(),
    ),
    theirName: faceName(seat.face),
    bare: true,
  );

  /// Whether the time of this game is known: not a sender's, nor a game of the
  /// history that kept none.
  bool get _timed =>
      widget.theirs == null &&
      (widget.played == null || widget.played!.ms != null);

  /// The strip of senders, and once the game is over the switch to their
  /// boards.
  PreferredSizeWidget? _strip() {
    if (_table case final t? when _panelUp && !t.alone) return VersusWheel(t);
    if (widget.versus case final v? when v.live) return LiveStrip(v);
    if (_others.senders.isEmpty || _sendersGone) return null;
    final word = _daily?.answer ?? answer;
    return sendersStrip(
      bank: widget.bank,
      senders: _others.senders,
      label: _others.label,
      states: _others.states,
      answers: mastermind ? const [] : [answer],
      you: over && !_flip.running ? (won ? '${guesses.length}' : '✕') : null,
      game: GameRow(
        id: 0,
        at: 0,
        lang: widget.bank.language.code,
        mode: mode,
        length: length,
        tries: tries,
        pool: pool,
        answers: [word],
        won: won,
        daily: _daily?.date ?? '',
        draw: draw,
        given: _given,
      ),
      page: (sender, strip) => GamePage(
        bank: widget.bank,
        mode: mode,
        daily:
            _daily ??
            Daily('', word, length: length, tries: tries, given: _given),
        practice: true,
        past: widget.past,
        linkKey: widget.linkKey,
        chosen: widget.chosen,
        draw: draw,
        replay: sender.guesses,
        replayColours: sender.colours,
        theirs: strip,
        theirName: sender.shown,
      ),
    );
  }

  /// On which try each sender finished, marked on the board.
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
      answers: [answer],
      won: won,
      daily: _daily?.date ?? '',
      draw: draw,
      given: _given,
    ),
  );

  SenderMarks get _marks =>
      _sendersGone ? SenderMarks.none : _others.marks(_marksOf);

  /// The marks of row [r]; in an endless game they show as the try is reached.
  List<SenderMark> _marksAt(int r) =>
      _endless && !over && r > guesses.length ? const [] : _marks.at(r);

  /// How you compare with the senders of this game.
  Widget _compare() {
    double avg(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
    final ready = metrics.every((m) => m.ready);
    final scored = metrics.isNotEmpty;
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
        // (the daily's own answer: an equation may have settled on another)
        answers: [mastermind ? answer : _daily?.answer ?? answer],
        won: won,
        daily: _daily?.date ?? '',
        draw: draw,
        largest: largest,
        given: _given,
      ),
      mine: CompareNumbers(
        guesses: guesses.length,
        solved: won,
        skill: scored && ready ? avg(metrics.map((m) => m.skill)) : null,
        luck: scored && !largest ? avg(metrics.map((m) => m.luck)) : null,
        risk: gameTraits(metrics).risk,
        pending: !ready,
      ),
    );
  }

  /// The link a share of this game sends (#284): a daily by its date, a made
  /// puzzle by its own link, any other game by its word, hashed; null when
  /// there is none (a game in play, someone else's game a link played back,
  /// or a game with no word to hash: an equation or a mastermind of free play).
  String? get _shareLink {
    if (!over || metrics.isEmpty || widget.theirs != null) return null;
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
    if (_noDictionary) return null;
    return Puzzle.hashed(
      lang,
      mode,
      length: length,
      tries: rescue ? _triesKept : tries,
      answers: [answer],
      draw: draw,
      given: _given,
    ).link;
  }

  /// What the text of a share says of this game: no squares (#284).
  ShareResult _shareResult() {
    final traits = gameTraits(metrics);
    double avg(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
    final hintAt = {for (final h in _hints.bought) h.guesses};
    return ShareResult(
      mode: mode,
      date: _daily?.date ?? '',
      result: [
        won
            ? (_endless
                  ? tr.gameSolvedIn(guesses.length)
                  : tr.gameSolvedInOf(guesses.length, tries))
            : (_endless ? tr.gameNotSolved : tr.gameNotSolvedIn(tries)),
        if (lockdown) tr.gameHeartsLeftOf(hearts, heartsTotal),
      ].join(' · '),
      skill: avg(metrics.map((m) => m.skill)),
      luck: largest ? null : traits.luck,
      risk: traits.risk,
      hasLuck: !largest,
      hints: _hints.bought.length,
      tries: [
        for (final (i, m) in metrics.indexed)
          ShareTry(
            m.skill,
            luck: m.luck,
            risk: m.risk,
            hinted: hintAt.contains(i),
          ),
      ],
    );
  }

  /// What the server is told of this game beside its guesses: the tries made
  /// after a hint, and the colours of a blind one.
  Map<String, Object?> _playedExtra() {
    final hinted = {
      for (final h in _hints.bought)
        if (h.guesses < guesses.length) h.guesses,
    };
    final colours = _sharedColours();
    return {
      if (hinted.isNotEmpty) 'x': hinted.toList(),
      if (colours.isNotEmpty) 'm': colours,
    };
  }

  /// Opens the share sheet of the finished game.
  void _share() {
    final link = _shareLink;
    if (link == null) return;
    try {
      // the text must not carry half-worked-out scores (unless the analysis
      // failed for good)
      if (!_analysisFailed && metrics.any((m) => !m.ready)) {
        showToast(context, tr.gameStillWorkingSkill);
        return;
      }
      showShareSheet(
        context,
        result: _shareResult(),
        link: link,
        guesses: List.of(guesses),
        colours: _sharedColours(),
      );
    } catch (e) {
      appLog.w('share', 'could not open the share sheet: ${e.runtimeType}');
    }
  }

  void _review() =>
      Navigator.pushNamed(context, Routes.review, arguments: _record());

  /// The share button of the end sheet, when the game can be shared.
  Widget? _shareButton() => _shareLink == null
      ? null
      : KeyedSubtree(
          key: const ValueKey('share-result'),
          child: _smallButton(tr.gameShare, _share),
        );

  /// The three numbers, each with a line on what it is; once every mode is
  /// open, they open their maths and the review button comes with them.
  Widget _summary(ColorScheme c) {
    if (!_showSummary) return const SizedBox();
    double avg(Iterable<double> v) => v.reduce((a, b) => a + b) / v.length;
    // a friend's game has its review too, named for them (see _record)
    final name = widget.theirs == null ? null : widget.theirName;
    final full =
        appState.allModesOpen && (widget.theirs == null || name != null);
    final risk = gameTraits(metrics).risk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EndNumbers(
          line: metrics.isNotEmpty && metrics.every((m) => m.ready)
              ? plainLine(
                  skill: avg(metrics.map((m) => m.skill)),
                  luck: largest ? null : avg(metrics.map((m) => m.luck)),
                  risk: risk,
                )
              : null,
          numbers: MeasureBasics(
            skill: metrics.every((m) => m.ready)
                ? avg(metrics.map((m) => m.skill)).round().toString()
                : '…',
            // (a reply with no chance in it has no luck)
            luck: largest ? null : luckText(avg(metrics.map((m) => m.luck))),
            risk: risk == null ? '–' : risk.round().toString(),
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

  /// [oneLine]: a long label (a friend's name) is cut short, not wrapped.
  Widget _smallButton(
    String label,
    VoidCallback onPressed, {
    bool oneLine = false,
  }) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      minimumSize: const Size(0, 36),
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    onPressed: onPressed,
    child: oneLine
        ? Text(label, maxLines: 1, overflow: TextOverflow.ellipsis)
        : Text(label),
  );

  Widget _overPanel(ColorScheme c) {
    return ResizablePanel(
      header: Row(
        children: [
          Expanded(
            child: Text(
              won
                  ? (_endless
                        ? tr.gameSolvedIn(guesses.length)
                        : tr.gameSolvedInOf(guesses.length, tries))
                  : equations
                  ? tr.gameTheEquationWas(answer.split('').map(faceOf).join())
                  : tr.gameTheWordWas(answer),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          // a daily is played once: the next word comes tomorrow, so its
          // place holds the way on to the next daily not done today
          if (_daily == null)
            _smallButton(tr.gameReplay, _replayFree)
          else if (_nextDaily() case final next?)
            KeyedSubtree(
              key: const ValueKey('next-daily'),
              child: _smallButton(
                tr.gameNextDaily,
                () => openNextDaily(context, next),
              ),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          // (not for a game of a friend's, played back)
          if (widget.theirs == null)
            PraiseLine(
              praiseLine(
                won: won,
                used: guesses.length,
                tries: _endless ? null : tries,
                // only today's daily word has a next one tomorrow
                promise:
                    _daily != null &&
                    !_asFree &&
                    !widget.practice &&
                    !equations,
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
                  : tr.gameDailyNextWord(
                      dailyDateLabel(_daily.date),
                      appState.dailyStreakAt(
                        widget.bank.language.code,
                        mode,
                        _daily.date,
                      ),
                      dailyChangeTime(),
                    ),
            ),
          // the answer, said as such; a word is named in the row of its
          // pronunciation below, with the bookmark at the right of it
          if (equations && won)
            Caption(tr.gameTheEquationWas(answer.split('').map(faceOf).join()))
          else if (themed && won)
            Caption(tr.gameTheWordWas(answer)),
          if (_table case final t? when !t.alone) ...[
            const SizedBox(height: 10),
            VersusList(t, onReview: _review),
          ],
          const SizedBox(height: 10),
          // the hints bought, each with what it gave
          for (final g in hintLines(_picks)) HintEndLine(g),
          if (widget.theirs == null && appState.stepOpen('achievements'))
            EarnedFold(
              unlocked,
              carried: _earnedPaid == null ? _carried : const [],
              paid: _earnedPaid,
              hinted: _earnedPaid == null ? null : _earnedHinted,
              full: _earnedPaid == null ? null : _earnedFull,
            ),
          // the word, then how it was played: each section under a rule
          for (final section in [
            if (themed && Geography.placeOf(answer) != null)
              PlaceInfoView(place: Geography.placeOf(answer)!)
            else if (!equations)
              WordInfoView(
                word: answer,
                language: widget.bank.language,
                showWord: true,
                collapsible: true,
                // green when found, red when missed, as every end word row
                wordColor: won ? c.secondary : c.error,
                trailing: appState.stepOpen('my words')
                    ? SaveWordButton(
                        word: answer,
                        language: widget.bank.language,
                      )
                    : null,
              ),
            if (widget.theirs == null && appState.stepOpen('achievements'))
              ?tileUnlockSection(unlocked),
            if (_showSummary)
              _summary(c)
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

  /// The status (a lockdown's hearts above it).
  Widget _statusBlock(ColorScheme c) => lockdown
      ? Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HeartsRow(total: heartsTotal, left: hearts),
            const SizedBox(height: 6),
            _status(c),
          ],
        )
      : _status(c);

  /// What floats over the foot of the boards, above the keyboard: the hints
  /// bought, the status (the tries left, in plain flat text), and
  /// under it the timer and the hint pill, each with its own float shadow.
  Widget _floating(ColorScheme c) {
    final hintable = _hintable;
    return BoardFloat(
      onHeight: (h) {
        if (mounted && (h - _floatH).abs() > .5) setState(() => _floatH = h);
      },
      picks: _picks.isEmpty
          ? null
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    for (final g in groupHints(_picks))
                      HintMiniRow.group(
                        kind: g.kind,
                        picks: g.picks,
                        length: length,
                        // like a double tap on the greens, with these added
                        onDoubleTap: g.kind == HintKind.green && !over
                            ? () => _lockGreens(hints: true)
                            : null,
                      ),
                  ],
                ),
              ),
            ),
      status: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _shake(_statusBlock(c)),
          GestureTipLine(available: _gesturesHere, blind: blind),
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

  /// The gestures this game offers now, for the tip under the tries left: the
  /// greens lock once there is one (blind: once the counts are there), the
  /// hints once they can be bought.
  Set<Gesture> get _gesturesHere => {
    Gesture.lockTile,
    if (blind
        ? guesses.isNotEmpty
        : _knownMarks.any((row) => row.contains(Mark.correct)))
      Gesture.lockGreens,
    Gesture.swipeClear,
    Gesture.spaceDrag,
    if (_hintable) Gesture.holdHint,
    if (_keyColours.isNotEmpty) Gesture.longPressKey,
  };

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

  Widget _trayView(ColorScheme c) => Flexible(
    child: Listener(
      onPointerDown: (_) => _fingers++,
      onPointerUp: (_) => _trayFingerUp(),
      onPointerCancel: (_) => _trayFingerUp(),
      child: HintTray(
        onBack: () => setState(() => _tray = false),
        children: [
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
              equations: equations,
            ),
        ],
      ),
    ),
  );

  /// Buys a hint of [kind] (a free one first) and shows it above the keyboard.
  /// There is no undo: a hint is spent.
  void _buyHint(HintKind kind) {
    try {
      if (over) return;
      final pick = pickHint(kind, answer, _known, _letters, taken: _picks);
      if (pick == null) {
        showToast(context, noHintText(kind));
        return;
      }
      final bought = appState.buyHint(
        _hints,
        kind,
        guesses: guesses.length,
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

  Map<String, Mark> _keys() => pencil.keyboard(_facts);

  /// The colours of the keys.
  Map<String, Mark> get _keyColours => blind
      ? (_assist ? _blindKeys() : const {})
      // a yellow or green hint colours its key as a guess would have
      : withHintedKeys({
          // once every letter of the word is found the others are grey
          // (once the row that found them has turned); in a mastermind too:
          // every word that fits what it said has just those letters
          if (_keysBefore == null)
            for (final l in ruledOut(
              _known,
              _knownMarks,
              length,
              _letters,
              known: knownFrom(
                _picks,
                plain: widget.bank.language.code == 'en',
              ),
            ))
              l: Mark.absent,
          // a grey hint rules its letter out on the keys too
          for (final h in _picks)
            if (h.kind == HintKind.grey) h.letter: Mark.absent,
          ..._keysSoFar,
        }, _picks);

  /// The keys of a blind game: the pencil's and the counts', and what the
  /// hints bought say on top. A hint may be the last letter of the word to be
  /// found: the others are then out.
  Map<String, Mark> _blindKeys() {
    final keys = _keys();
    if (_picks.isEmpty) return keys;
    return withHintedKeys({
      ...keys,
      for (final l in _blindRuled(_facts)) l: Mark.absent,
    }, _picks);
  }

  /// The letters out by the hints: a grey one's, and all the others once the
  /// hints and the counts between them have found every letter.
  Set<String> _blindRuled(BlindFacts facts) => {
    ...ruledOut(
      guesses,
      [
        for (var r = 0; r < marks.length; r++)
          [for (var i = 0; i < length; i++) facts.tile(r, i) ?? Mark.absent],
      ],
      length,
      _letters,
      known: [
        ...knownFrom(_picks, plain: widget.bank.language.code == 'en'),
        // (a letter the counts put in the word, its tile not settled)
        for (final e in facts.letters.entries)
          if (e.value == Mark.present) (e.key, null),
      ],
    ),
    for (final h in _picks)
      if (h.kind == HintKind.grey) h.letter,
  };

  /// What the hints add to the reason [text] for a blind game's key [ch].
  String _withHintWhy(String ch, String text) {
    if (!_assist || _picks.isEmpty) return text;
    final facts = _facts;
    if (facts.letters[ch] == Mark.absent) return text;
    final extra = keyLines(
      ch,
      const [],
      const [],
      hints: _picks,
      ruled: _blindRuled(facts).contains(ch),
      equation: equations,
    );
    if (extra.isEmpty) return text;
    return text == notGuessed
        ? extra.join('\n')
        : '$text\n\n${extra.join('\n')}';
  }

  /// A long press on key [ch]: what the board says of it (see key_why.dart).
  void _keyWhy(String ch) {
    if (!mounted) return;
    appState.gestureUsed(Gesture.longPressKey);
    // a row still turning is shown at once: the reason tells its colours
    setState(() {
      _flip.stop();
      _keysBefore = null;
      _end.play();
    });
    explainKey(context, ch, () {
      if (blind) {
        return _withHintWhy(
          ch,
          blindKeyWhy(
            ch,
            guesses,
            _facts,
            (r, i) => _assist
                ? pencil.own(guesses[r], r, i)
                : r < notes.length
                ? notes[r][i]
                : null,
          ),
        );
      }
      final lines = keyLines(
        ch,
        _known,
        _knownMarks,
        given: _given.length,
        hints: _picks,
        ruled: _keyColours[ch] == Mark.absent,
        equation: equations,
      );
      return lines.isEmpty ? notGuessed : lines.join('\n');
    });
  }

  /// The keyboard of the build before, kept while its keys are the same.
  final _keyboardReuse = KeyboardReuse();

  Widget _keyboard(ColorScheme c) => _keyboardReuse(
    LetterKeyboard(
      letters: _letters,
      // no popup once the game is over: nothing is left to take the letter
      popups: !over,
      numberPad: equations,
      // a drag along the space key: the cursor moves, and the gesture is used
      onCursor: (by) {
        _move(by);
        appState.gestureUsed(Gesture.spaceDrag);
      },
      marks: _keyColours,
      onInfo: _keyWhy,
      onLetter: _type,
      onBlank: () => _type(GuessInput.blank),
      onEnter: _submit,
      onBack: _back,
    ),
  );
}
