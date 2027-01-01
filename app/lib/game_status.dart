part of 'game.dart';

/// Under the board - the status line, the pills, the hints and the keyboard.
extension _GameStatus on _GamePageState {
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
    final m = this.metrics.last;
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

  /// What floats over the foot of the boards, above the keyboard: the hints
  /// bought, the status (the tries left, in plain flat text), and
  /// under it the timer and the hint pill, each with its own float shadow.
  Widget _floating(ColorScheme c) {
    final hintable = _hintable;
    return BoardFloat(
      onHeight: (h) {
        if (mounted && (h - _floatH).abs() > .5) _set(() => _floatH = h);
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

  Widget _trayView(ColorScheme c) => Flexible(
    child: Listener(
      onPointerDown: (_) => _fingers++,
      onPointerUp: (_) => _trayFingerUp(),
      onPointerCancel: (_) => _trayFingerUp(),
      child: HintTray(
        onBack: () => _set(() => _tray = false),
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
    _set(() {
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
