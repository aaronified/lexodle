part of 'game.dart';

/// The end of a game - its record, the share, the comparison and the end panel.
extension _GameEnd on _GamePageState {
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
    metrics: List.of(this.metrics),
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
      this.metrics.isNotEmpty && appState.stepOpen('skill, luck and risk');

  /// Whether the end sheet is up: the last guess has turned over, and what
  /// follows it is done.
  bool get _panelUp => over && !_flip.running && !_end.holding;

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
    final ready = this.metrics.every((m) => m.ready);
    final scored = this.metrics.isNotEmpty;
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
        skill: scored && ready ? avg(this.metrics.map((m) => m.skill)) : null,
        luck: scored && !largest ? avg(this.metrics.map((m) => m.luck)) : null,
        risk: gameTraits(this.metrics).risk,
        pending: !ready,
      ),
    );
  }

  /// The link a share of this game sends (#284): a daily by its date, a made
  /// puzzle by its own link, any other game by its word, hashed; null when
  /// there is none (a game in play, someone else's game a link played back,
  /// or a game with no word to hash: an equation or a mastermind of free play).
  String? get _shareLink {
    if (!over || this.metrics.isEmpty || widget.theirs != null) return null;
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
    final traits = gameTraits(this.metrics);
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
      skill: avg(this.metrics.map((m) => m.skill)),
      luck: largest ? null : traits.luck,
      risk: traits.risk,
      hasLuck: !largest,
      hints: _hints.bought.length,
      tries: [
        for (final (i, m) in this.metrics.indexed)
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
      if (!_analysisFailed && this.metrics.any((m) => !m.ready)) {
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
    final risk = gameTraits(this.metrics).risk;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EndNumbers(
          line: this.metrics.isNotEmpty && this.metrics.every((m) => m.ready)
              ? plainLine(
                  skill: avg(this.metrics.map((m) => m.skill)),
                  luck: largest ? null : avg(this.metrics.map((m) => m.luck)),
                  risk: risk,
                )
              : null,
          numbers: MeasureBasics(
            skill: this.metrics.every((m) => m.ready)
                ? avg(this.metrics.map((m) => m.skill)).round().toString()
                : '…',
            // (a reply with no chance in it has no luck)
            luck: largest
                ? null
                : luckText(avg(this.metrics.map((m) => m.luck))),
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
}
