import 'dart:math';

import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';

import 'app_log.dart';
import 'compare_section.dart' show SenderAvatar, mastermindAnswer;
import 'equations.dart';
import 'history.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'modes.dart';
import 'share_link.dart';
import 'tonal.dart';
import 'ui.dart';
import 'words.dart';

/// The marks on the board of a game that was sent by link: on which try each
/// sender finished.

/// The size of a mark beside a row, and of one between two boards.
const markSize = 20.0;
const gapMarkSize = 17.0;

/// How far out a second mark on a row sits.
const _markStep = 17.0;

/// Between a row and its marks.
const _markGap = 3.0;

/// One sender's mark: the try they ended on (from 0).
class SenderMark {
  const SenderMark(this.sender, this.name, this.row, {required this.solved});
  final LinkSender sender;

  /// The name, told apart from another of the same name.
  final String name;
  final int row;
  final bool solved;
}

/// The marks of a game, by row.
class SenderMarks {
  const SenderMarks._(this._byRow, this.tries);
  static const none = SenderMarks._({}, 0);

  final Map<int, List<SenderMark>> _byRow;

  /// The tries of the game (0: endless).
  final int tries;

  /// The marks of [senders] in [game]. A sender with no guesses, or with
  /// guesses that are not a game of it, has none.
  static SenderMarks of({
    required WordBank bank,
    required GameRow game,
    required List<LinkSender> senders,
  }) {
    if (senders.isEmpty) return none;
    final names = <String, int>{};
    for (final s in senders) {
      names[s.shown] = (names[s.shown] ?? 0) + 1;
    }
    final byRow = <int, List<SenderMark>>{};
    for (final s in senders) {
      try {
        final solved = _solved(bank, game, s.guesses);
        if (solved == null) continue;
        final row = s.guesses.length - 1;
        byRow
            .putIfAbsent(row, () => [])
            .add(
              SenderMark(
                s,
                names[s.shown]! > 1
                    ? '${s.shown} ${s.id.substring(0, 2)}'
                    : s.shown,
                row,
                solved: solved,
              ),
            );
      } catch (e) {
        appLog.w('marks', 'could not mark a sender: ${e.runtimeType}');
      }
    }
    return SenderMarks._(byRow, game.tries);
  }

  /// Whether [words] solve [game]; null when they are not a game of it.
  static bool? _solved(WordBank bank, GameRow game, List<String> words) {
    if (words.isEmpty || (game.tries > 0 && words.length > game.tries)) {
      return null;
    }
    if (words.any((w) => w.length != game.length || !bank.valid.contains(w))) {
      return null;
    }
    var answers = game.answers;
    if (game.mode == GameMode.equations) {
      return _solvedEquation(bank, game.answers.single, words);
    }
    if (game.mode == GameMode.mastermind) {
      // only a daily's replies can be worked out again; any other mastermind
      // is taken as finished
      if (game.daily.isEmpty) return true;
      final a = mastermindAnswer(bank, game, words);
      if (a == null) return null;
      answers = [a];
    }
    final solved = answers.every(words.contains);
    // guesses past the end of the game
    if (solved &&
        answers.every(words.take(words.length - 1).toList().contains)) {
      return null;
    }
    return solved;
  }

  /// The same for an equation, where a commutative variant of the answer also
  /// wins (see [settledEquation]).
  static bool? _solvedEquation(
    WordBank bank,
    String answer,
    List<String> words,
  ) {
    final plain = bank.language.code == 'en';
    final before = <String>[];
    final marks = <List<Mark>>[];
    for (final w in words) {
      // guesses past the end of the game
      if (before.contains(answer)) return null;
      answer = settledEquation(answer, w, before, marks);
      marks.add(evaluate(answer, w, plain: plain));
      before.add(w);
    }
    return before.last == answer;
  }

  bool get isEmpty => _byRow.isEmpty;

  /// The marks of row [row].
  List<SenderMark> at(int row) => _byRow[row] ?? const [];

  /// The room needed from the edge of a row to the edge of the board's box,
  /// beside which the marks sit; [overlap] when two marks overlap rather than
  /// becoming a chip. 16, the page's own edge, with no marks.
  double side({required bool overlap}) {
    if (isEmpty) return 16;
    final two = overlap && _byRow.values.any((m) => m.length == 2);
    final need = markEdge + _markGap + markSize + (two ? _markStep : 0);
    return need > 16 ? need : 16;
  }

  /// The page edge of a board with marks beside its rows.
  static const markEdge = 2.0;
}

/// What a tap on [marks] says, and a screen reader reads.
String markText(List<SenderMark> marks, int tries) {
  String names(List<SenderMark> m) => m.length == 1
      ? m.first.name
      : tr.gameNamesAnd(
          m.take(m.length - 1).map((e) => e.name).join(', '),
          m.last.name,
        );
  final solved = [
    for (final m in marks)
      if (m.solved) m,
  ];
  final not = [
    for (final m in marks)
      if (!m.solved) m,
  ];
  final n = tries > 0 ? tries : marks.first.row + 1;
  return [
    if (solved.isNotEmpty)
      tr.gameFinishedOnTry(solved.length, names(solved), solved.first.row + 1),
    // (stopped early: a lockdown out of hearts)
    if (not.isNotEmpty && marks.first.row + 1 < n)
      tr.gameStoppedAfterTry(not.length, names(not), marks.first.row + 1)
    else if (not.isNotEmpty)
      tr.gameDidNotSolveIn(not.length, names(not), n),
  ].join(', ');
}

/// The marks of one row: each sender's circle, the second [_markStep] further
/// out ([leftward]: to the left), or a count chip from [chipFrom] of them.
class SenderMarkGroup extends StatelessWidget {
  const SenderMarkGroup(
    this.marks, {
    super.key,
    required this.tries,
    this.size = markSize,
    this.chipFrom = 3,
    this.leftward = false,
    this.height,
    this.width,
  });
  final List<SenderMark> marks;
  final int tries, chipFrom;
  final double size;
  final bool leftward;

  /// The area that answers a tap, when bigger than the circle: the row's
  /// height, and for a single mark in a gap the gap's width.
  final double? height, width;

  @override
  Widget build(BuildContext context) {
    if (marks.isEmpty) return const SizedBox.shrink();
    final high = max(size, height ?? size);
    final wide = max(size, width ?? size);
    Widget area(double w, Widget child) => SizedBox(
      width: w,
      height: high,
      child: Center(child: child),
    );
    final c = Theme.of(context).colorScheme;
    if (marks.length >= chipFrom) {
      return _Tap(
        key: ValueKey('mark-chip-${marks.first.row}'),
        text: markText(marks, tries),
        child: area(
          wide,
          Container(
            width: size,
            height: size,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: tonesOf(context).s2,
              border: Border.all(color: c.outlineVariant),
            ),
            child: Text(
              '${marks.length}',
              textScaler: TextScaler.noScaling,
              style: TextStyle(
                fontSize: captionSize,
                height: 1,
                fontWeight: FontWeight.bold,
                color: c.onSurface,
              ),
            ),
          ),
        ),
      );
    }
    Widget one(SenderMark m) => _Tap(
      key: ValueKey('mark-${m.sender.id}'),
      text: markText([m], tries),
      child: area(
        marks.length > 1 ? size : wide,
        SenderAvatar(
          m.sender,
          size: size,
          edge: m.solved
              ? Border.all(color: c.outlineVariant)
              : Border.all(color: c.error, width: 1.5),
          halo: c.surface,
          // an unsolved game: hollow, the initial in red
          fill: m.solved ? null : c.surface,
          ink: m.solved ? null : c.error,
        ),
      ),
    );
    return SizedBox(
      width: marks.length > 1 ? size + _markStep * (marks.length - 1) : wide,
      height: high,
      child: Stack(
        children: [
          // the first is painted on top
          for (var i = marks.length - 1; i >= 0; i--)
            Positioned(
              left: leftward ? null : _markStep * i,
              right: leftward ? _markStep * i : null,
              child: one(marks[i]),
            ),
        ],
      ),
    );
  }
}

/// A mark's tap: a toast. A Listener, not a tap recognizer: a mark can sit
/// inside the area where a double tap locks the greens (see PlaceDot).
class _Tap extends StatefulWidget {
  const _Tap({super.key, required this.text, required this.child});
  final String text;
  final Widget child;

  @override
  State<_Tap> createState() => _TapState();
}

class _TapState extends State<_Tap> {
  Offset? _down;

  void _say() {
    try {
      showToast(context, widget.text);
    } catch (e) {
      appLog.w('marks', 'could not show a toast: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    button: true,
    label: widget.text,
    onTap: _say,
    excludeSemantics: true,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (e) => _down = e.position,
      onPointerUp: (e) {
        final d = _down;
        _down = null;
        if (d != null && (e.position - d).distance <= kTouchSlop) _say();
      },
      onPointerCancel: (_) => _down = null,
      child: widget.child,
    ),
  );
}

/// A row kept in the middle, with [marks] to its right.
class MarkedRow extends StatelessWidget {
  const MarkedRow({super.key, required this.marks, required this.child});
  final Widget marks;
  final Widget child;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      const Expanded(child: SizedBox()),
      child,
      Expanded(
        child: Padding(
          padding: const EdgeInsets.only(left: _markGap),
          child: Align(alignment: Alignment.centerLeft, child: marks),
        ),
      ),
    ],
  );
}

/// The gap [width] wide between two boards, on one row, with its mark. It is
/// as low as a squished row, so it never makes a row higher.
class GapMarks extends StatelessWidget {
  const GapMarks({
    super.key,
    required this.width,
    required this.marks,
    required this.tries,
    this.height = MarkTile.squishedHeight,
  });
  final double width, height;
  final List<SenderMark> marks;
  final int tries;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    height: height,
    child: OverflowBox(
      minHeight: 0,
      maxHeight: max(height, gapMarkSize),
      child: Center(
        child: SenderMarkGroup(
          marks,
          tries: tries,
          size: gapMarkSize,
          chipFrom: 2,
          width: width,
          height: height,
        ),
      ),
    ),
  );
}
