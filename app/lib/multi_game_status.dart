part of 'multi_game.dart';

/// Under the boards - the status line, the pills, the hints and the keyboard.
extension _MultiGameStatus on _MultiGamePageState {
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
        if (mounted && (h - _floatH).abs() > .5) _set(() => _floatH = h);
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
                    onTap: () => _set(() {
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
      if (mounted) _set(() => _tray = false);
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
          onBack: () => _set(() => _tray = false),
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
      _set(() {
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
    _set(() {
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
  Widget _keys(
    Map<String, Mark> marks,
    Map<String, List<Mark?>> quad,
  ) => _keyboardReuse(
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
    ),
  );

  /// Whether the game over panel says how the game was played: from the step
  /// of skill, luck and risk.
  bool get _showSummary =>
      game.steps.isNotEmpty && appState.stepOpen('skill, luck and risk');
}
