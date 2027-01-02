part of 'game.dart';

/// The board - the rows of tiles, what is beside them, and the pencil marks on them.
extension _GameGrid on _GamePageState {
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
        // (a row of a blind game stays full size)
        if (!over && !blind && appState.squishIn(mode)) {
          for (var i = 0; i < length; i++) {
            if (input.slot(i).isEmpty) continue;
            readyToSquish(
              context,
              look: tileLook,
              size: tile,
              seed: tileSeed(_tilesId, guesses.length, i),
              next: tileSeed(_tilesId, guesses.length + 1, i),
            );
          }
        }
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
                        _tileReuse(
                          (r, i),
                          (
                            hop: over && won && r == guesses.length - 1
                                ? _end.hop
                                : null,
                            index: i,
                            count: length,
                            size: tile,
                            ch: r < guesses.length
                                ? guesses[r][i]
                                : (r == guesses.length ? input.slot(i) : ''),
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
                            epoch: _flip.epoch,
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
                            tap: r == guesses.length && !over
                                ? #select
                                : blind && r < guesses.length && !over
                                ? #pencil
                                : null,
                          ),
                          r == guesses.length && !over
                              ? () => _select(i)
                              : blind && r < guesses.length && !over
                              ? () => _pencil(r, i)
                              : null,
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
      _set(() {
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
      _set(() => notes[r][i] = _GamePageState._nextNote(notes[r][i]));
      _save();
      return;
    }
    late final String? why;
    _set(() => why = pencil.tap(_facts, guesses[r], r, i));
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
}
