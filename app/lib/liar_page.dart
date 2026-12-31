import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'app_log.dart';
import 'celebration.dart';
import 'daily.dart';
import 'end_summary.dart';
import 'equations.dart' show faceOf;
import 'game_header.dart';
import 'game_timer.dart';
import 'gesture_tip_line.dart';
import 'gesture_tips.dart';
import 'haptics.dart';
import 'help.dart';
import 'history.dart';
import 'key_why.dart';
import 'l10n/tr.dart';
import 'lex.dart' show LexCarry;
import 'lex_widgets.dart';
import 'liar.dart';
import 'liar_mark.dart';
import 'link_gate.dart' show gameKeyOf, sendersOf;
import 'logic.dart';
import 'main.dart';
import 'modes.dart';
import 'compare_section.dart';
import 'other_players.dart';
import 'players.dart' show resultOf;
import 'players_ui.dart' show SignInToCompare, VersusLine, faceName;
import 'versus_game.dart';
import 'versus_table.dart';
import 'puzzle.dart';
import 'resizable_panel.dart';
import 'row_game.dart';
import 'save_word_button.dart';
import 'screen_awake.dart';
import 'sender_boards.dart';
import 'share_link.dart';
import 'share_sheet.dart';
import 'spoken.dart';
import 'store.dart';
import 'tiles/reveal.dart';
import 'ui.dart';
import 'ui_kit.dart' show BoardFloat;
import 'wiktionary.dart';
import 'word_info.dart';
import 'words.dart';

/// The page of a daily of liar: today's, one of an earlier day, or a day
/// played back from the history ([day].replay).
Widget? liarDailyPage(WordBank bank, DailyDay? day) {
  final back = day != null && day.replay.isNotEmpty && day.answers.isNotEmpty;
  final d = back
      ? Daily(day.date, day.answers.first, length: day.length)
      : Daily.of(bank, day?.date, GameMode.liar);
  if (d == null) return null;
  return LiarPage(
    bank: bank.withWord(d.answer),
    date: d.date,
    answer: d.answer,
    practice: back || (day?.practice ?? false),
    past: day?.past ?? false,
    replay: back ? day.replay : const [],
  );
}

/// A game of liar: one word, no limit, one false colour in every row but the
/// winning one (see liar.dart). A tap on a tile marks it as the lie.
class LiarPage extends StatefulWidget {
  const LiarPage({
    super.key,
    required this.bank,
    this.date = '',
    this.answer,
    this.practice = false,
    this.past = false,
    this.linkKey,
    this.replay = const [],
    this.theirs,
    this.theirName,
    this.played,
    this.draw,
    this.versus,
    this.bare = false,
    this.random,
    this.clock,
  });

  final WordBank bank;

  /// The day of a daily, '' for any other game.
  final String date;

  /// The word to find, when it was given (a daily, a link, a game played
  /// back); null to draw one.
  final String? answer;

  /// Listed in the history as not scored; nothing else is saved or counted.
  final bool practice;

  /// The daily of an earlier day, opened from a shared link: an ordinary scored
  /// game, which leaves that day's record and streak alone.
  final bool past;

  /// The identity of the shared game this is (see wordsGameKey), or null.
  final String? linkKey;

  /// Guesses played at once when the page opens: a link's, or a game kept.
  final List<String> replay;

  /// The strip over a friend's game played back, and their name.
  final PreferredSizeWidget? theirs;
  final String? theirName;

  /// The history row of a game being played back.
  final GameRow? played;

  /// How the word of a link was drawn; null for the usual rule.
  final Draw? draw;

  /// The versus this game is, which is told how it went.
  final VersusGame? versus;

  /// Only the boards of the game: no bar, no panel (another player's, in the
  /// place of yours on the page of a versus).
  final bool bare;
  final Random? random;
  final Duration Function()? clock;

  @override
  State<LiarPage> createState() => _LiarPageState();
}

class _LiarPageState extends State<LiarPage>
    with TickerProviderStateMixin, RowGame {
  static const mode = GameMode.liar;

  @override
  WordBank get bank => widget.bank;
  @override
  late final int length = widget.answer?.length ?? appState.length;
  @override
  String get hiddenWord => _answer;
  @override
  bool get canType => !_over;

  @override
  Iterable<String> get spentWords => [for (final r in _rows) r.guess];

  late String _answer;
  final _rows = <LiarRow>[];

  /// The tile the player marked in each row, in the colour they think is true.
  final _marks = <LiarTile?>[];

  /// The time the game had counted when each guess was made.
  final _stepEnds = <int?>[];

  bool get _over => _rows.isNotEmpty && _rows.last.won || _ended;

  /// A game played back that was never won (a link's guesses) is over too.
  bool _ended = false;

  /// Whether the lies are told: the game is over and its last row has turned.
  bool get _told => _over && !flip.running;

  bool get _daily => widget.date.isNotEmpty;
  bool get _asFree => widget.past || widget.linkKey != null;
  String get _lang => bank.language.code;

  late final String? _linkKey = widget.practice || widget.replay.isNotEmpty
      ? null
      : widget.linkKey ??
            (widget.past ? dailyGameKey(_lang, mode, widget.date) : null);
  bool get _counted =>
      _linkKey != null && appState.linkGames.counted.containsKey(_linkKey);

  late final Draw _draw =
      widget.draw ??
      (!_daily
          ? appState.draw
          : dailyUsesCurve(widget.date)
          ? Draw.sigmoid
          : Draw.equal);

  late final GameTimer _timer = GameTimer(
    elapsedMs: _saveKey == null ? 0 : appState.savedElapsedMs(_saveKey!),
    now: widget.clock,
  );

  late final _end = GameEnd(
    vsync: this,
    context: () => context,
    onChange: () {
      if (mounted) setState(() {});
    },
  );

  List<Achievement> _earned = const [];
  List<LexCarry> _carried = const [];

  /// What a game opened again earned, from its history row.
  GameRow? _kept;

  @override
  void initState() {
    super.initState();
    _start(widget.answer);
    _resume();
    for (final g in widget.replay) {
      if (_over || g.length != length || !bank.had(g)) break;
      _add(g);
    }
    if ((widget.theirs != null || widget.played != null) && !_over) {
      _ended = true;
    }
    if (_over && widget.theirs == null) _loadRow();
    if (_over) {
      _timer.stop();
      _lookUp();
      _others.finished();
    } else {
      ScreenAwake.poke();
    }
    if (_daily && !widget.practice && !widget.past && !_over) {
      introduceDaily(mode, widget.date);
    }
  }

  @override
  void dispose() {
    _timer.dispose();
    ScreenAwake.release();
    _end.dispose();
    _others.dispose();
    _table?.dispose();
    super.dispose();
  }

  void _start(String? answer) {
    _end.reset();
    _rows.clear();
    _marks.clear();
    _stepEnds.clear();
    _earned = const [];
    _carried = const [];
    _kept = null;
    _ended = false;
    message = null;
    _answer =
        answer ??
        chooseWord(
          bank.answers(length),
          bank.drawWeights(length, _draw),
          widget.random ?? Random(),
        );
    input.clear();
  }

  void _again() {
    _timer.reset();
    setState(() => _start(null));
  }

  LiarRow _add(String word) {
    final row = LiarRow.of(_answer, word, plain: _lang == 'en');
    _rows.add(row);
    _marks.add(null);
    _stepEnds.add(null);
    return row;
  }

  // --- kept while it is played ---

  /// Where this game is kept, or null when it is not (practice, a replay).
  String? get _saveKey {
    if (widget.practice || widget.replay.isNotEmpty) return null;
    if (_linkKey != null) {
      return widget.past
          ? 'f|$_lang|${widget.date}|${mode.name}'
          : 'f|$_linkKey';
    }
    return _daily
        ? 'd|$_lang|${widget.date}|${mode.name}'
        : 'p|$_lang|${mode.name}|$length|$liarTries';
  }

  @override
  void saveGame() {
    final key = _saveKey;
    if (key == null) return;
    final marks = [
      for (final m in _marks) m == null ? null : [m.at, m.mark.index],
    ];
    if (_over) {
      // a daily keeps the tiles marked, to show them on its board again
      _daily && _linkKey == null
          ? appState.saveProgress(key, {'k': marks})
          : appState.clearProgress(key);
      return;
    }
    appState.saveProgress(key, {
      if (!_daily) 'ah': savedAnswerHash(_answer),
      'g': [for (final r in _rows) r.guess],
      'k': marks,
      'in': input.toJson(),
      'sm': _stepEnds,
    }, ms: _timer.elapsedMs);
  }

  void _resume() {
    final key = _saveKey;
    if (key == null) return;
    try {
      final kept = appState.progressFor(key);
      final day = _daily && _linkKey == null
          ? appState.dailyFor(_lang, widget.date, mode)
          : null;
      if (!_daily && widget.answer == null) {
        final hash = kept?['ah'];
        if (hash is! String) return;
        final word = savedAnswersIn(bank.answers(length), [hash]);
        if (word == null) {
          appLog.w('liar', 'saved answer not in the list');
          return;
        }
        _start(word.single);
      }
      final guesses =
          day?.guesses ?? [for (final g in kept?['g'] ?? []) g as String];
      for (final g in guesses) {
        if (_over || g.length != length || !bank.had(g)) break;
        _add(g);
      }
      if (kept == null) return;
      _restoreMarks(kept['k']);
      final sm = kept['sm'];
      if (sm is List && sm.length == _stepEnds.length) {
        for (var i = 0; i < sm.length; i++) {
          _stepEnds[i] = sm[i] is int ? sm[i] as int : null;
        }
      }
      final typed = kept['in'];
      if (!_over && typed is Map) input.restore(typed.cast<String, dynamic>());
    } catch (e) {
      appLog.w('liar', 'could not resume: ${e.runtimeType}');
    }
  }

  void _restoreMarks(Object? saved) {
    if (saved is! List) return;
    for (var r = 0; r < saved.length && r < _marks.length; r++) {
      final m = saved[r];
      if (m is! List || m.length != 2 || _rows[r].won) continue;
      final at = m[0], colour = m[1];
      if (at is int &&
          colour is int &&
          at >= 0 &&
          at < length &&
          colour >= 0 &&
          colour < Mark.values.length) {
        _marks[r] = (at: at, mark: Mark.values[colour]);
      }
    }
  }

  /// What the history keeps of a game opened again: its time, its medals, and
  /// the lies that were caught.
  void _loadRow() {
    try {
      final row =
          widget.played ??
          (_daily
              ? appState.history.dailyRow(
                  widget.date,
                  _lang,
                  mode,
                  past: widget.past,
                )
              : null);
      if (row == null) return;
      _kept = row;
      _earned = earnedFrom(row.earned);
      if (row.ms case final ms?) _timer.restore(ms);
      for (final g in appState.history.guessesOf(row.id)) {
        if (!g.fits || g.n >= _rows.length) continue;
        final r = _rows[g.n];
        final lie = r.lie;
        if (lie != null) _marks[g.n] = (at: lie.at, mark: r.real[lie.at]);
      }
    } catch (e) {
      appLog.w('liar', 'could not read what it earned: ${e.runtimeType}');
    }
  }

  // --- playing ---

  @override
  void onTyped() => _timer.start();

  @override
  void playWord(String word) {
    setState(() {
      startFlip(_rows.length, done: _end.play);
      final row = _add(word);
      _stepEnds.last = _timer.elapsedMs;
      if (row.won) {
        input.clear();
        _end.begin(won: true);
      } else {
        input.next();
      }
    });
    if (_daily && !widget.practice && !_asFree) {
      appState.saveDaily(
        _lang,
        widget.date,
        [for (final r in _rows) r.guess],
        won: _over ? true : null,
        mode: mode,
      );
    }
    if (_over) {
      Haptics.fire(Haptic.win);
      _finish();
    }
    saveGame();
    // with nothing turning the end follows at once
    if (!flip.running) _end.play();
  }

  /// A tap on tile [i] of row [r]: marks it, changes its colour, or takes the
  /// mark off.
  void _tapTile(int r, int i) {
    if (_over || r >= _rows.length) return;
    Haptics.fire(Haptic.key);
    setState(() => _marks[r] = tapLie(_marks[r], i, _rows[r].shown[i]));
    saveGame();
  }

  int? _stepMs(int i) {
    final end = _stepEnds[i], start = i == 0 ? 0 : _stepEnds[i - 1];
    return end == null || start == null || end < start ? null : end - start;
  }

  void _lookUp() {
    if (!prefetchDefinitions) return;
    Wiktionary.shared.prefetch(_answer, _lang, bank.language.wikt);
  }

  void _finish() {
    _timer.stop();
    ScreenAwake.release();
    _lookUp();
    // (guesses a link carried are not the player's)
    if (_counted || widget.replay.isNotEmpty) return;
    widget.versus?.ended([for (final r in _rows) r.guess], won: true);
    try {
      final (:caught, :told) = liesCaught(_rows, _marks);
      final id = appState.recordHistory(
        lang: _lang,
        mode: mode,
        length: length,
        tries: liarTries,
        pool: bank.answers(length).length,
        draw: _draw,
        answers: [_answer],
        won: true,
        guesses: [
          for (final (i, r) in _rows.indexed)
            GuessRow(
              game: 0,
              n: i,
              word: r.guess,
              // (what the row has no other number for: its lie was caught)
              fits: r.caught(_marks[i]),
              ms: _stepMs(i),
            ),
        ],
        daily: widget.date,
        ms: _timer.elapsedMs,
        unscored: widget.practice,
        past: widget.past,
      );
      if (widget.practice) return;
      GameResult result({int streak = 0}) => GameResult(
        lang: _lang,
        length: length,
        tries: liarTries,
        used: _rows.length,
        won: true,
        pool: bank.answers(length).length,
        mode: mode,
        ms: _timer.elapsedMs,
        liesCaught: told > 0 && caught == told,
        daily: _daily && !_asFree,
        date: _asFree ? '' : widget.date,
        dailyStreak: streak,
      );
      final streak = !_daily || _asFree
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
      appState.markEarned(id, _earned);
      if (appState.history.byId(id) case final row?) {
        widget.versus?.recorded(
          resultOf(row, appState.history.guessesOf(row.id)),
        );
      }
      if (_linkKey case final link?) appState.countLinkGame(link, id);
      if (_earned.isNotEmpty) {
        Haptics.fireLater(Haptic.reward, const Duration(milliseconds: 600));
      }
    } catch (e) {
      appLog.w('liar', 'could not record the game: ${e.runtimeType}');
    }
  }

  // --- the people who sent it, and sharing it ---

  late final OtherPlayers _others =
      (widget.theirs != null
            ? OtherPlayers.none()
            : OtherPlayers(
                lang: _lang,
                mode: mode,
                date: _asFree ? '' : widget.date,
                versus: widget.versus,
                linked: () => sendersOf(
                  widget.linkKey ??
                      gameKeyOf(
                        lang: _lang,
                        mode: mode,
                        date: widget.date,
                        length: length,
                        tries: liarTries,
                        answers: [_answer],
                      ),
                ),
              ))
        ..addListener(() {
          if (mounted) setState(() {});
        });
  late final String _firstAnswer = _answer;

  bool get _panelUp => _told && !_end.holding;

  /// Who plays this versus, and whose board is on show once it is over here.
  late final VersusTable? _table = switch (widget.versus) {
    final v? => VersusTable(
      v,
      bank: bank,
      answers: [_answer],
      length: length,
      tries: 0,
      draw: _draw,
      mine: () => (
        boards: [
          [for (final r in _rows) r.real],
        ],
        score: _rows.isNotEmpty && _rows.last.won ? _rows.length : null,
      ),
    ),
    _ => null,
  };

  /// The board of another player of this versus, as their game ended.
  Widget _boardOf(VersusSeat seat) => LiarPage(
    bank: bank,
    date: widget.date,
    answer: _answer,
    practice: true,
    linkKey: widget.linkKey,
    replay: seat.guesses,
    theirs: const PreferredSize(
      preferredSize: Size.zero,
      child: SizedBox.shrink(),
    ),
    theirName: faceName(seat.face),
    bare: true,
  );

  PreferredSizeWidget? _strip() {
    if (_table case final t? when _panelUp && !t.alone) return VersusWheel(t);
    // (a new game on the same page has nothing to do with them)
    if (_others.senders.isEmpty || _answer != _firstAnswer) return null;
    return sendersStrip(
      bank: bank,
      senders: _others.senders,
      label: _others.label,
      states: _others.states,
      answers: [_answer],
      you: _told ? '${_rows.length}' : null,
      game: GameRow(
        id: 0,
        at: 0,
        lang: _lang,
        mode: mode,
        length: length,
        tries: 0,
        pool: 0,
        answers: [_answer],
        won: _over,
        daily: widget.date,
      ),
      page: (sender, strip) => LiarPage(
        bank: bank,
        date: widget.date,
        answer: _answer,
        practice: true,
        past: widget.past,
        linkKey: widget.linkKey,
        replay: sender.guesses,
        theirs: strip,
        theirName: sender.shown,
      ),
    );
  }

  /// How the others did, for the tries alone: no guess of a liar is scored.
  Widget _compare() => CompareSection(
    key: const ValueKey('compare'),
    bank: bank,
    senders: [
      // (a link's guesses are not replayed here)
      for (final s in _others.senders)
        if (_others.known.containsKey(s)) s,
    ],
    known: _others.known,
    everyone: _others.everyone,
    stats: _others.stats,
    measures: false,
    game: GameRow(
      id: 0,
      at: 0,
      lang: _lang,
      mode: mode,
      length: length,
      tries: 0,
      pool: 0,
      answers: [_answer],
      won: true,
      daily: widget.date,
    ),
    mine: CompareNumbers(
      guesses: _rows.length,
      solved: _rows.isNotEmpty && _rows.last.won,
    ),
  );

  String? get _shareLink {
    if (!_over || widget.theirs != null) return null;
    if (_daily) return dailyLink(_lang, mode, widget.date);
    // (a link's guesses are someone else's game)
    if (widget.replay.isNotEmpty && widget.played == null) return null;
    return Puzzle.hashed(
      _lang,
      mode,
      length: length,
      tries: liarTries,
      answers: [_answer],
      draw: _draw,
    ).link;
  }

  void _share() {
    final link = _shareLink;
    if (link == null) return;
    final (:caught, :told) = liesCaught(_rows, _marks);
    showShareSheet(
      context,
      result: ShareResult(
        mode: mode,
        date: widget.date,
        result: tr.gameSolvedIn(_rows.length),
        extra: [if (told > 0) tr.liarCaught(caught, told)],
        tries: const [],
      ),
      link: link,
      // (a link carries forty at most)
      guesses: _rows.length > 40 ? const [] : [for (final r in _rows) r.guess],
    );
  }

  // --- view ---

  @override
  Widget build(BuildContext context) {
    final panel = _panelUp;
    final board = LiarBoard(
      game: this,
      rows: _rows,
      marks: _marks,
      told: _told,
      hint: _over ? null : tr.liarHint,
      hop: _over ? _end.hop : null,
      seedOf: _answer,
      onTap: _over ? null : _tapTile,
      foot: _over ? ResizablePanel.restHeight(context) : floatHeight,
    );
    if (widget.bare) return board;
    return rowPage(
      onTouch: _end.release,
      bar: AppBar(
        actions: [
          if (panel && _shareLink != null)
            HeaderShareButton(onTap: _share)
          else
            ModeHelpButton(mode: mode, daily: _daily),
        ],
        bottom: widget.theirs ?? _strip(),
        centerTitle: true,
        title: gameTitle(
          context,
          language: bank.language,
          mode: mode,
          daily: _daily,
          text: gameTitleText(
            date: widget.date,
            length: length,
            tries: 0,
            endless: true,
          ),
        ),
      ),
      board: VersusBoards(
        table: _table,
        up: panel,
        page: _boardOf,
        child: board,
      ),
      floating: _over ? null : _floating(),
      keyboard: _over ? null : _keyboard(),
      panel: panel ? _panel() : null,
    );
  }

  /// The rows the keys speak of: a row still turning has not been seen yet.
  List<LiarRow> get _seen =>
      flip.running ? _rows.sublist(0, _rows.length - 1) : _rows;

  Widget _keyboard() {
    final keys = liarKeys(_seen, _marks);
    return rowKeyboard(marks: keys.marks, splits: keys.split, onInfo: _keyWhy);
  }

  void _keyWhy(String ch) {
    if (!mounted) return;
    appState.gestureUsed(Gesture.longPressKey);
    explainKey(context, ch, () {
      final lines = keyLines(
        ch,
        [for (final r in _seen) r.guess],
        [for (final (r, row) in _seen.indexed) readRow(row, _marks[r])],
      );
      return lines.isEmpty ? notGuessed : lines.join('\n');
    });
  }

  Widget _floating() {
    return BoardFloat(
      onHeight: setFloatHeight,
      status: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (message case final said?)
            Text(
              said(),
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            )
          else
            Semantics(
              container: true,
              liveRegion: true,
              child: Caption(tr.liarStatus(tr.gameGuessCount(_rows.length))),
            ),
          const GestureTipLine(
            available: {
              Gesture.lockTile,
              Gesture.swipeClear,
              Gesture.spaceDrag,
              Gesture.longPressKey,
            },
          ),
        ],
      ),
      pills: Row(children: [TimerPill(_timer), const Spacer()]),
    );
  }

  bool get _timed =>
      widget.theirs == null && (widget.played == null || _kept?.ms != null);

  Widget _panel() {
    final c = Theme.of(context).colorScheme;
    final kept = _kept;
    final (:caught, :told) = liesCaught(_rows, _marks);
    final won = _rows.isNotEmpty && _rows.last.won;
    final medals = widget.theirs == null && appState.stepOpen('achievements');
    return ResizablePanel(
      header: Row(
        children: [
          Expanded(
            child: Text(
              won ? tr.gameSolvedIn(_rows.length) : tr.gameTheWordWas(_answer),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
          if (!_daily && widget.answer == null)
            smallButton(tr.gameReplay, _again)
          else if (_daily && !widget.practice && !_asFree)
            ?nextDailyButton(mode),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 6),
          if (widget.theirs == null)
            PraiseLine(praiseLine(won: won, used: _rows.length, tries: null)),
          if (widget.versus case final v?) VersusLine(v),
          // (a friend's marks do not come with their guesses)
          if (told > 0 && widget.theirs == null) ...[
            Caption(tr.liarCaught(caught, told)),
            Caption(tr.liarEndCaught),
          ],
          if (_timed) Caption(tr.gameTime(formatElapsed(_timer.elapsedMs))),
          if (_daily && widget.linkKey == null && widget.theirs == null)
            Caption(
              widget.past
                  ? tr.gameDailyOf(dailyDateLabel(widget.date))
                  : widget.practice
                  ? tr.gameNotScored
                  : tr.gameDailyNextWord(
                      dailyDateLabel(widget.date),
                      appState.dailyStreakAt(_lang, mode, widget.date),
                      dailyChangeTime(),
                    ),
            ),
          if (_table case final t? when !t.alone) ...[
            const SizedBox(height: 10),
            VersusList(t),
          ],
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
            WordInfoView(
              word: _answer,
              language: bank.language,
              showWord: true,
              collapsible: true,
              wordColor: won ? c.secondary : c.error,
              trailing: appState.stepOpen('my words')
                  ? SaveWordButton(word: _answer, language: bank.language)
                  : null,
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
            if (_answer == _firstAnswer)
              if (_others.known.isNotEmpty || _others.everyone != null)
                _compare()
              else if (_others.offersSignIn && !widget.practice)
                const SignInToCompare(),
          ]),
        ],
      ),
    );
  }
}

/// The board of a liar game: the rows made, with the tile marked in each, the
/// row being typed and the empty ones. [told]: the game is over, and each lie
/// shows its true colour with what it said in the corner.
class LiarBoard extends StatelessWidget {
  const LiarBoard({
    super.key,
    required this.game,
    required this.rows,
    required this.marks,
    required this.seedOf,
    required this.foot,
    this.told = false,
    this.hint,
    this.hop,
    this.onTap,
  });
  final RowGame game;
  final List<LiarRow> rows;
  final List<LiarTile?> marks;
  final bool told;

  /// The line over the board.
  final String? hint;
  final Animation<double>? hop;

  /// What tells this game's tiles from another's (see [tileSeed]).
  final Object seedOf;
  final void Function(int r, int i)? onTap;

  /// The room left under the last row.
  final double foot;

  /// The rows a board has at least.
  static const least = 6;

  @override
  Widget build(BuildContext context) {
    final length = game.length;
    return LayoutBuilder(
      builder: (context, box) {
        // (the page's edge; the marks reach 4 over their tile)
        const gap = 6.0;
        final tile = min(
          56.0,
          (box.maxWidth - 2 * 16 - gap * (length - 1)) / length,
        );
        final typing = game.canType ? rows.length : -1;
        final count = max(least, rows.length + (game.canType ? 1 : 0));
        final red = game.canType ? liarRed(rows, marks) : const <LiarPlace>{};

        Widget row(int r) {
          final made = r < rows.length ? rows[r] : null;
          final mark = made == null || r >= marks.length ? null : marks[r];
          final lie = made?.lie;
          return game.gameRow(
            r,
            tile: tile,
            gap: gap,
            typing: r == typing,
            letter: (i) =>
                made?.guess[i] ?? (r == typing ? game.input.slot(i) : ''),
            mark: (i) => made == null
                ? null
                : told
                ? made.real[i]
                : readRow(made, mark)[i],
            seed: (i) => tileSeed(seedOf, r, i),
            hop: r == rows.length - 1 && (made?.won ?? false) ? hop : null,
            sounding: made != null && !told,
            onTap: made == null || made.won || onTap == null
                ? null
                : (i) => onTap!(r, i),
            said: (i) => made == null
                ? null
                : told
                ? (lie?.at == i ? lie!.mark : null)
                : (mark?.at == i ? made.shown[i] : null),
            wrong: (i) => red.contains((row: r, at: i)),
            over: (i, said, face) => LiarMark(
              said: said,
              caught: told && said != null && (made?.caught(mark) ?? false),
              size: tile,
              child: face,
            ),
            label: made != null
                ? _spoken(r, made, mark, [
                    for (var i = 0; i < length; i++)
                      if (red.contains((row: r, at: i))) faceOf(made.guess[i]),
                  ])
                : r == typing
                ? typedRowLabel(game.input)
                : null,
            actions: made == null || made.won || onTap == null
                ? null
                : {
                    for (var i = 0; i < length; i++)
                      CustomSemanticsAction(
                        label: tr.liarSpokenAction(
                          i + 1,
                          faceOf(made.guess[i]),
                        ),
                      ): () =>
                          onTap!(r, i),
                  },
          );
        }

        return game.rowBoard(
          row: rows.length,
          foot: foot,
          cover: game.canType ? game.floatHeight : 0,
          children: [
            if (hint case final said?)
              Padding(
                padding: const EdgeInsets.fromLTRB(5, 0, 5, 12),
                child: Caption(
                  said,
                  key: const ValueKey('liar-hint'),
                  textAlign: TextAlign.center,
                ),
              ),
            for (var r = 0; r < count; r++) row(r),
          ],
        );
      },
    );
  }

  /// The row as a screen reader says it: what it shows, then the tile marked,
  /// or once the game is over the tile that lied.
  /// [red] are the letters with a red dot.
  String _spoken(int r, LiarRow row, LiarTile? mark, List<String> red) {
    final said = guessRowLabel(r + 1, row.guess, told ? row.real : row.shown);
    final lie = row.lie;
    if (told && lie != null) {
      final caught = row.caught(mark) ? '. ${tr.liarSpokenCaught}' : '';
      return '$said. ${tr.liarSpokenLie(faceOf(row.guess[lie.at]), markWords(row.real[lie.at]))}$caught';
    }
    if (!told && mark != null) {
      final dots = red.isEmpty ? '' : '. ${tr.liarSpokenRed(red.join(', '))}';
      return '$said. ${tr.liarSpokenMark(faceOf(row.guess[mark.at]), markWords(mark.mark))}$dots';
    }
    return said;
  }
}
