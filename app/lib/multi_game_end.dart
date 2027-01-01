part of 'multi_game.dart';

/// The end of a game of several boards - its record, the share, the comparison and the end panel.
extension _MultiGameEnd on _MultiGamePageState {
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

  /// Whether the end sheet is up (see GamePage's).
  bool get _panelUp => _over && !_flip.running && !_end.holding;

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
          if (widget.theirs == null && appState.stepOpen('achievements'))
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
