part of 'multi_game.dart';

/// The boards - their rows of tiles and what is beside them.
extension _MultiGameBoards on _MultiGamePageState {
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
      if (typing && appState.squishIn(mode)) {
        for (var k = 0; k < length; k++) {
          if (input.slot(k).isEmpty) continue;
          readyToSquish(
            context,
            look: look,
            size: tile,
            seed: tileSeed(b.answer, r, k),
            next: tileSeed(b.answer, r + 1, k),
          );
        }
      }
      Widget row = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var k = 0; k < length; k++) ...[
            if (k > 0) SizedBox(width: gap),
            _tileReuse(
              (i, r, k),
              (
                hop: hops ? _end.hop : null,
                index: k,
                count: length,
                key: null,
                size: tile,
                ch: r < b.marks.length
                    ? game.guesses[r][k]
                    : (typing ? input.slot(k) : ''),
                flip: r < b.marks.length ? b.marks[r][k] : null,
                active: typing,
                cursor: typing && k == input.cursor,
                locked: typing && input.isLocked(k),
                fixed: false,
                helper: false,
                wrong: false,
                seen: null,
                missed: false,
                seed: tileSeed(b.answer, r, k),
                squished: squished,
                hint: r == b.solvedAt ? bulbs[k] : null,
                bad: typing && _typedUnknown,
                flipDelay: mine ? Flips.delayOf(k, length) : Duration.zero,
                flipDuration: mine ? Flips.tile : Flips.quick,
                epoch: _flip.epoch,
                sounding: mine,
                tap: typing ? #select : null,
              ),
              typing ? () => _select(k) : null,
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
                    ? () => _set(() => _picked = i)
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

  /// Whether the player can buy hints here: the game is on and lex is shown.
  bool get _hintable => !_over && widget.versus == null && appState.lexUnlocked;
}
