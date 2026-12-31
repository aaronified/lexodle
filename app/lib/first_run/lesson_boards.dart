import 'dart:math';

import 'package:flutter/material.dart';

import '../blind_pencil.dart';
import '../flip_reveal.dart';
import '../geography.dart';
import '../given_rows.dart';
import '../guess_input.dart';
import '../l10n/tr.dart';
import '../logic.dart';
import '../modes.dart';
import '../place_info.dart';
import '../swipe_clear.dart';
import '../ui.dart';
import 'lesson_game.dart';

/// A tile of a lesson, drawn as the real game draws it (game.dart): the
/// feedback colours, the cursor in the ink colour, a lock in the top right
/// corner: the player's own in the accent, the game's own (lockdown) green.
class LessonTile extends StatelessWidget {
  const LessonTile(
    this.ch, {
    super.key,
    this.mark,
    required this.size,
    this.active = false,
    this.cursor = false,
    this.locked = false,
    this.fixed = false,
    this.helper = false,
    this.wrong = false,
    this.seen,
    this.onTap,
    this.seed,
  });

  final String ch;
  final int? seed;
  final Mark? mark;
  final double size;
  final bool active, cursor, locked, fixed;

  /// A blind game: the counts set this colour (a small dot), or the colour
  /// pencilled cannot be true (a red dot).
  final bool helper, wrong;

  /// A blind game, a tile with no colour: the colour its letter has elsewhere.
  final Mark? seen;
  final VoidCallback? onTap;

  @override
  // a colour given or taken off by hand flips as on the game's boards
  Widget build(BuildContext context) => FlipReveal(
    value: mark,
    duration: Flips.quick,
    markOf: (v) => v as Mark?,
    sounding: true,
    builder: (context, v) => MarkTile(
      ch,
      seed: seed,
      mark: v as Mark?,
      size: size,
      onTap: onTap,
      cursor: cursor,
      locked: locked,
      fixed: fixed,
      helper: helper,
      wrong: wrong,
      seen: seen,
    ),
  );
}

/// The board of the one-board lessons: lockdown, blind, equations, mastermind
/// and geography. Submitted rows, then the row being typed (unless the game is
/// done); no empty rows and no tries.
class LessonBoard extends StatelessWidget {
  const LessonBoard({
    super.key,
    required this.game,
    required this.input,
    required this.onSelect,
    required this.onClear,
    this.onLockGreens,
    this.onPencil,
    this.fixAt,
    this.facts,
  });

  final LessonGame game;
  final GuessInput input;
  final void Function(int) onSelect;
  final VoidCallback onClear;
  final VoidCallback? onLockGreens;

  /// A blind game: a tap on tile [i] of submitted row [r].
  final void Function(int r, int i)? onPencil;

  /// The tile that has the one-letter-fix arrow under it.
  final int? fixAt;

  /// What a blind game's counts settle outright.
  final BlindFacts? facts;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final len = game.length;
    final blind = game.mode == GameMode.blind;
    final themed = game.mode == GameMode.themed;
    final lockdown = game.mode == GameMode.lockdown;
    final rows = game.boards[0];
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 6.0;
        final tile = blind
            ? min(56.0, (box.maxWidth - 32 - gap * (len - 1) - 14) / (len + 2))
            : min(
                56.0,
                (box.maxWidth -
                        32 -
                        (themed ? 2 * placeSlot : 0) -
                        gap * (len - 1)) /
                    len,
              );

        Widget submitted(int r) {
          final row = rows[r];
          Widget line = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < len; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                LessonTile(
                  row.word[i],
                  seed: tileSeed(r, i),
                  mark: blind
                      ? game.pencil.shown(
                          facts ?? BlindFacts.none,
                          row.word,
                          r,
                          i,
                        )
                      : row.marks[i],
                  helper: blind && facts?.tile(r, i) != null,
                  wrong:
                      blind && facts != null && game.pencil.wrong(facts!, r, i),
                  seen: blind && facts != null
                      ? game.pencil.seen(facts!, row.word, r, i)
                      : null,
                  size: tile,
                  key: ValueKey('tile-$r-$i'),
                  onTap: blind && onPencil != null
                      ? () => onPencil!(r, i)
                      : null,
                ),
              ],
            ],
          );
          if (blind) {
            Widget count(int n, Mark m, String kind) =>
                CountSquare(n, m, key: ValueKey('count-$r-$kind'), size: tile);
            line = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                line,
                const SizedBox(width: 8),
                count(row.green, Mark.correct, 'g'),
                const SizedBox(width: 6),
                count(row.yellow, Mark.present, 'y'),
              ],
            );
          } else if (themed) {
            // as in the game: a slot each side and the page edge beyond it,
            // the right one the info dot's touch area, the row's pitch high
            final place = Geography.placeOf(row.word);
            return Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: placeArea),
                Padding(
                  padding: const EdgeInsets.only(bottom: gap),
                  child: line,
                ),
                SizedBox(
                  width: placeArea,
                  height: tile + gap,
                  child: place == null
                      ? null
                      : PlaceDot(
                          place,
                          key: ValueKey('place-dot-$r'),
                          slot: placeSlot,
                          below: gap,
                        ),
                ),
              ],
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: gap),
            child: line,
          );
        }

        // a row a rescue opens with
        Widget given(int r, LessonRow row) => Padding(
          padding: const EdgeInsets.only(bottom: gap),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < len; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                LessonTile(
                  row.word[i],
                  seed: tileSeed('given', r, i),
                  mark: row.marks[i],
                  size: tile,
                  key: ValueKey('given-$r-$i'),
                ),
              ],
            ],
          ),
        );

        Widget current() {
          Widget line = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (var i = 0; i < len; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.topCenter,
                  children: [
                    LessonTile(
                      input.slot(i),
                      seed: tileSeed(rows.length, i),
                      size: tile,
                      active: true,
                      key: ValueKey('tile-${rows.length}-$i'),
                      cursor: i == input.cursor,
                      locked: input.isLocked(i),
                      fixed: input.isFixed(i),
                      onTap: () => onSelect(i),
                    ),
                    if (i == fixAt)
                      Positioned(
                        top: tile + 2,
                        child: Text(
                          tr.firstrunFixArrow,
                          key: const ValueKey('fix-arrow'),
                          maxLines: 1,
                          softWrap: false,
                          style: TextStyle(
                            fontSize: captionSize,
                            color: c.primary,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          );
          if (blind) {
            // the room of the two counts, so the row stays where it is
            line = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                line,
                SizedBox(width: 8 + 6 + 2 * tile),
              ],
            );
          } else if (themed) {
            line = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(width: placeArea),
                line,
                const SizedBox(width: placeArea),
              ],
            );
          }
          return Padding(
            padding: const EdgeInsets.only(bottom: gap),
            child: SwipeClear(onClear: onClear, child: line),
          );
        }

        return SingleChildScrollView(
          key: const ValueKey('boards-scroll'),
          // a themed board's rows keep the page edge as part of the info dot's
          // touch area
          padding: EdgeInsets.symmetric(
            horizontal: themed ? 0 : 11,
            vertical: 8,
          ),
          child: Center(
            child: Column(
              children: [
                if (rows.isNotEmpty || game.given.isNotEmpty)
                  GestureDetector(
                    key: const ValueKey('greens-area'),
                    behavior: HitTestBehavior.opaque,
                    onDoubleTap: lockdown || blind ? null : onLockGreens,
                    child: Column(
                      children: [
                        if (game.given.isNotEmpty)
                          GivenRows(
                            child: Column(
                              children: [
                                for (final (r, row) in game.given.indexed)
                                  given(r, row),
                              ],
                            ),
                          ),
                        for (var r = 0; r < rows.length; r++) submitted(r),
                      ],
                    ),
                  ),
                if (!game.done) current(),
                if (fixAt != null) const SizedBox(height: 16),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The boards of a duo, the quartet and the relay: in twos, as the real game
/// draws them, with no empty rows. A relay's later words wait dimmed.
class LessonMultiBoard extends StatelessWidget {
  const LessonMultiBoard({
    super.key,
    required this.game,
    required this.input,
    required this.onSelect,
    required this.onClear,
    required this.onLockGreens,
  });

  final LessonGame game;
  final GuessInput input;
  final void Function(int) onSelect;
  final VoidCallback onClear;
  final void Function(int board) onLockGreens;

  @override
  Widget build(BuildContext context) {
    final len = game.length;
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 3.0;
        final boardWidth = (box.maxWidth - 32 - 14) / 2;
        final tile = min(40.0, (boardWidth - gap * (len - 1)) / len);
        return SingleChildScrollView(
          key: const ValueKey('boards-scroll'),
          padding: const EdgeInsets.fromLTRB(11, 8, 11, 8),
          child: Column(
            children: [
              for (var row = 0; row < game.boards.length; row += 2)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _board(context, row, tile, gap),
                      _board(context, row + 1, tile, gap),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _board(BuildContext context, int i, double tile, double gap) {
    final len = game.length;
    final rows = game.boards[i];
    final live = game.isLive(i);
    final relay = game.mode == GameMode.relay;
    // a relay word that has not come yet waits, dimmed
    final waiting = relay && !game.solved[i] && i != game.active && !game.done;
    Widget tileRow(
      int r,
      String Function(int) ch,
      Mark? Function(int) mark, {
      bool typing = false,
    }) {
      final line = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var k = 0; k < len; k++) ...[
            if (k > 0) SizedBox(width: gap),
            LessonTile(
              ch(k),
              seed: tileSeed(i, r, k),
              mark: mark(k),
              size: tile,
              active: typing,
              key: ValueKey('b$i-tile-$r-$k'),
              cursor: typing && k == input.cursor,
              locked: typing && input.isLocked(k),
              onTap: typing ? () => onSelect(k) : null,
            ),
          ],
        ],
      );
      return Padding(
        padding: EdgeInsets.only(bottom: gap),
        child: typing ? SwipeClear(onClear: onClear, child: line) : line,
      );
    }

    final caption = game.solved[i]
        ? tr.firstrunBoardSolved(i + 1, rows.length)
        : relay && live
        ? tr.firstrunBoardNow(i + 1)
        : '${i + 1}';
    // a waiting word fades its rows; its caption takes a grey that still reads
    Widget dim(Widget w) => Opacity(opacity: waiting ? .35 : 1, child: w);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: tile * len + gap * (len - 1),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Caption(
                caption,
                key: ValueKey('board-caption-$i'),
                color: waiting
                    ? disabledArrowColor(Theme.of(context).colorScheme)
                    : null,
              ),
            ),
          ),
        ),
        if (rows.isNotEmpty)
          GestureDetector(
            key: ValueKey('greens-area-$i'),
            behavior: HitTestBehavior.opaque,
            onDoubleTap: live ? () => onLockGreens(i) : null,
            child: Column(
              children: [
                for (var r = 0; r < rows.length; r++)
                  dim(
                    tileRow(r, (k) => rows[r].word[k], (k) => rows[r].marks[k]),
                  ),
              ],
            ),
          ),
        if (live)
          tileRow(rows.length, input.slot, (_) => null, typing: true)
        else if (waiting && rows.isEmpty)
          dim(tileRow(0, (_) => '', (_) => null)),
      ],
    );
  }
}
