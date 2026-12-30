import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import 'achievement_detail.dart';
import 'app_log.dart';
import 'game_timer.dart';
import 'equations.dart' show faceOf;
import 'hint_pick.dart' show HintGroup, HintPick;
import 'l10n/tr.dart';
import 'lex.dart';
import 'store.dart' show AchState, Achievement, achievementById;
import 'main.dart';
import 'logic.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show floatShadow;

/// The widgets of lex and hints (issue #93): pure, they take values and
/// callbacks and never touch the app state.

/// What each hint is called in the tray and on the lex page. [equations] says
/// the tiles are digits and signs, not letters (the equations mode).
String hintTitle(HintKind k, {bool equations = false}) => switch (k) {
  HintKind.grey => tr.gameHintGreyTitle,
  HintKind.yellow =>
    equations ? tr.gameHintYellowSign : tr.gameHintYellowLetter,
  HintKind.green => equations ? tr.gameHintGreenSign : tr.gameHintGreenLetter,
};

/// What each hint does, in a few words.
String hintDoes(HintKind k, {bool equations = false}) => switch (k) {
  HintKind.grey =>
    equations ? tr.gameHintGreyDoesSign : tr.gameHintGreyDoesLetter,
  HintKind.yellow =>
    equations ? tr.gameHintYellowDoesSign : tr.gameHintYellowDoesLetter,
  HintKind.green =>
    equations ? tr.gameHintGreenDoesSign : tr.gameHintGreenDoesLetter,
};

Mark _markOf(HintKind k) => switch (k) {
  HintKind.grey => Mark.absent,
  HintKind.yellow => Mark.present,
  HintKind.green => Mark.correct,
};

/// The lex balance as a pill: the scheme's green with the gem and the number in
/// yellow. 28px high, no border. [big] is the page's large balance. [joined]
/// squares its left corners, to sit against the hint part of a [HintBar].
/// [past] is a lex a game opened again paid no more than that: no fill, an
/// outline and the muted colour, so it reads as history, not as lex paid now.
class LexChip extends StatelessWidget {
  const LexChip(
    this.n, {
    super.key,
    this.big = false,
    this.joined = false,
    this.plus = false,
    this.past = false,
  });
  final int n;

  /// Shows the number as a gain: +5.
  final bool plus;
  final bool big;
  final bool joined;

  /// Not paid here: a lex from the history.
  final bool past;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // light: the scheme's green under the yellow. dark and black: a deeper green
    // under a lighter yellow, since the pale dark-mode green drowned the number
    final dark = c.brightness == Brightness.dark;
    // in the pill row (joined) the gems are the selected tone, bold; elsewhere
    // the scheme's green under the yellow
    final fill = joined
        ? c.secondaryContainer
        : dark
        ? HSLColor.fromColor(c.secondary).withLightness(.24).toColor()
        : c.secondary;
    final y = past
        ? c.onSurfaceVariant
        : joined
        ? c.onSecondaryContainer
        : dark
        ? HSLColor.fromColor(yellowOf(c)).withLightness(.72).toColor()
        // lighter than the tiles' amber, which is too dark on the green
        : Tonal.yellow(70);
    final h = big ? 44.0 : (joined ? 40.0 : 28.0);
    final r = Radius.circular(h / 2);
    final chip = Container(
      height: h,
      padding: EdgeInsets.symmetric(horizontal: big ? 18 : 10),
      alignment: Alignment.center,
      decoration: past
          ? BoxDecoration(
              border: Border.all(color: c.onSurfaceVariant),
              borderRadius: BorderRadius.all(r),
            )
          : BoxDecoration(
              color: fill,
              borderRadius: BorderRadius.horizontal(
                left: joined ? Radius.zero : r,
                right: r,
              ),
            ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          TablerIcon('diamond', size: big ? 24 : 16, color: y),
          SizedBox(width: big ? 8 : 5),
          Text(
            plus ? '+$n' : '$n',
            style: TextStyle(
              fontSize: big ? 26 : 14,
              height: 1,
              fontWeight: FontWeight.bold,
              color: y,
            ),
          ),
        ],
      ),
    );
    if (!past) return chip;
    return Semantics(
      label: tr.lexNotPaidHere(n),
      excludeSemantics: true,
      child: chip,
    );
  }
}

/// The one control above the keyboard: a lamp, "hint" and "N free" on a tonal
/// pill, joined with no gap to the lex chip (hidden when [lex] is null). 40px
/// to look at, 44px to tap.
class HintBar extends StatelessWidget {
  const HintBar({
    super.key,
    required this.free,
    required this.lex,
    required this.onTap,
    this.expanded = false,
  });
  final int free;
  final int? lex;
  final VoidCallback onTap;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final n = lex;
    final label = [
      tr.gameHint,
      if (free > 0) tr.gameHintFree(free),
      if (n != null) '$n lex',
    ].join(', ');
    return Semantics(
      button: true,
      expanded: expanded,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: SizedBox(
          height: 44,
          child: Align(
            alignment: Alignment.centerRight,
            // (shrinks where large text leaves too little room, as at 320 dp)
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: floatShadow(context),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      height: 40,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: tonesOf(context).s1,
                        borderRadius: BorderRadius.horizontal(
                          left: const Radius.circular(20),
                          right: n == null
                              ? const Radius.circular(20)
                              : Radius.zero,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TablerIcon(
                            'bulb',
                            size: 16,
                            color: c.onSurfaceVariant,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            tr.gameHint,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1,
                              color: c.onSurfaceVariant,
                            ),
                          ),
                          if (free > 0) ...[
                            const SizedBox(width: 8),
                            Text(
                              tr.gameHintFree(free),
                              style: TextStyle(
                                fontSize: captionSize,
                                letterSpacing: 0,
                                height: 1,
                                color: c.onSurface.withValues(alpha: dimAlpha),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (n != null) LexChip(n, joined: true),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The time of the game as a pill, the hint pill's mirror on the left of the
/// keyboard: a clock and `m:ss`, on the same tonal fill. 40px to look at, 44px
/// high like the [HintBar]. It ticks with the [timer].
class TimerPill extends StatelessWidget {
  const TimerPill(
    this.timer, {
    this.limit,
    this.warn = const Duration(seconds: 10),
    super.key = const ValueKey('timer-pill'),
  });
  final GameTimer timer;

  /// With a limit the pill shows the time left, in red once no more than
  /// [warn] is, instead of the time played.
  final Duration? limit;
  final Duration warn;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: timer,
      builder: (context, _) {
        final left = limit == null
            ? null
            : max(0, limit!.inMilliseconds - timer.elapsedMs);
        // (the seconds left round up: 0:00 is only the moment it is over)
        final text = left == null
            ? formatElapsed(timer.elapsedMs)
            : formatElapsed((left + 999) ~/ 1000 * 1000);
        return Semantics(
          label: left == null ? tr.gameTime(text) : tr.gameTimeLeft(text),
          excludeSemantics: true,
          child: SizedBox(
            height: 44,
            child: Align(
              alignment: Alignment.centerLeft,
              widthFactor: 1,
              child: Container(
                height: 40,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: tonesOf(context).s1,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: floatShadow(context),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TablerIcon('clock', size: 16, color: c.onSurfaceVariant),
                    const SizedBox(width: 6),
                    Text(
                      text,
                      style: TextStyle(
                        fontFamily: steadyFamily(context),
                        fontSize: 13,
                        height: 1,
                        color: left != null && left <= warn.inMilliseconds
                            ? heartColor(c)
                            : c.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// How long a hold takes to buy, how far a finger may drift, and how long a
/// first press stays armed for the keyboard path.
const holdDuration = Duration(milliseconds: 700);
const holdSlop = 24.0;
const armDuration = Duration(seconds: 4);

/// The tray of hints in place of the keyboard: [children] scroll where they do
/// not all fit, and the way back to the keyboard stays at its foot.
class HintTray extends StatelessWidget {
  const HintTray({super.key, required this.children, required this.onBack});
  final List<Widget> children;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Flexible(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(onPressed: onBack, child: Text(tr.gameBackToKeyboard)),
      ],
    ),
  );
}

/// One row of the hint tray. Bought by holding until the ring around its price
/// is full (the row fills along with it); a tap too short says so in the row,
/// never in a toast that would cover the board (issue #305). For
/// keyboard, screen reader and switch users, by activating it twice.
class HintHoldRow extends StatefulWidget {
  const HintHoldRow({
    super.key,
    required this.kind,
    required this.price,
    required this.free,
    required this.lex,
    required this.onBuy,
    this.equations = false,
  });
  final HintKind kind;
  final int price;
  final int free;
  final int lex;
  final VoidCallback onBuy;

  /// The equations mode: its tiles are digits and signs.
  final bool equations;

  @override
  State<HintHoldRow> createState() => _HintHoldRowState();
}

class _HintHoldRowState extends State<HintHoldRow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _hold = AnimationController(
    vsync: this,
    duration: holdDuration,
  )..addStatusListener(_status);
  Offset? _down;
  bool _armed = false;
  Timer? _armTimer;

  /// A tap too short to buy: the row says so in its line, for a while.
  bool _short = false;
  Timer? _shortTimer;

  bool get _canBuy => widget.free > 0 || widget.lex >= widget.price;

  @override
  void dispose() {
    _armTimer?.cancel();
    _shortTimer?.cancel();
    _hold.dispose();
    super.dispose();
  }

  void _status(AnimationStatus s) {
    if (s != AnimationStatus.completed) return;
    _down = null;
    _buy();
    _hold.reset();
  }

  void _buy() {
    _armTimer?.cancel();
    if (_armed && mounted) setState(() => _armed = false);
    try {
      widget.onBuy();
    } catch (e) {
      appLog.w('hint', 'could not buy a hint: ${e.runtimeType}');
    }
  }

  void _arm() {
    _armTimer?.cancel();
    setState(() => _armed = true);
    _armTimer = Timer(armDuration, () {
      if (mounted) setState(() => _armed = false);
    });
  }

  /// A screen reader, keyboard or switch activation: the first arms, the second
  /// buys.
  void _activate() {
    if (!_canBuy) return;
    if (_armed) {
      _buy();
    } else {
      _arm();
    }
  }

  bool get _reduced => MediaQuery.of(context).disableAnimations;

  void _pointerDown(PointerDownEvent e) {
    if (!_canBuy || _reduced) return;
    _down = e.position;
    _shortTimer?.cancel();
    if (_short) setState(() => _short = false);
    _hold.forward(from: 0);
  }

  void _pointerMove(PointerMoveEvent e) {
    final d = _down;
    if (d == null) return;
    if ((e.position - d).distance > holdSlop) {
      _down = null;
      _hold.reset();
    }
  }

  void _pointerEnd(PointerEvent e) {
    if (!mounted) return;
    final held = _down != null;
    _down = null;
    if (!_canBuy) return;
    if (_reduced) {
      if (e is PointerUpEvent) _activate();
      return;
    }
    if (_hold.isAnimating) _hold.reset();
    if (held && e is PointerUpEvent) _tooShort();
  }

  /// Says in the row that the tap was too short, until the next press or
  /// [armDuration] has passed.
  void _tooShort() {
    try {
      _shortTimer?.cancel();
      setState(() => _short = true);
      _shortTimer = Timer(armDuration, () {
        if (mounted) setState(() => _short = false);
      });
    } catch (e) {
      appLog.w('hint', 'could not say the tap was short: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (fill, fg) = markColors(c, _markOf(widget.kind));
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final free = widget.free > 0;
    final short = widget.price - widget.lex;
    final sub = !_canBuy
        ? tr.gameNeedMoreLex(short)
        : _armed
        ? (free ? tr.gamePressAgainFree : tr.gamePressAgainLex(widget.price))
        : _short
        ? tooShortText
        : tr.gameHoldToBuy(hintDoes(widget.kind, equations: widget.equations));
    final tooShort = _canBuy && !_armed && _short;
    final title = hintTitle(widget.kind, equations: widget.equations);
    return Semantics(
      button: true,
      enabled: _canBuy,
      label: '$title, $sub',
      excludeSemantics: true,
      onTap: _canBuy ? _activate : null,
      child: Listener(
        onPointerDown: _pointerDown,
        onPointerMove: _pointerMove,
        onPointerUp: _pointerEnd,
        onPointerCancel: _pointerEnd,
        child: Opacity(
          opacity: _canBuy ? 1 : .55,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: c.outlineVariant)),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _hold,
                    builder: (context, _) => Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        key: const ValueKey('hold-fill'),
                        widthFactor: _hold.value,
                        heightFactor: 1,
                        child: ColoredBox(color: fill.withValues(alpha: .35)),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: fill,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: TileMark.under(
                          c,
                          _markOf(widget.kind),
                          36,
                          TablerIcon('bulb', size: 20, color: fg),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              sub,
                              style: TextStyle(
                                fontSize: 13,
                                color: tooShort ? c.primary : dim,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      HoldRing(
                        progress: _hold,
                        color: fill,
                        track: tonesOf(context).line,
                        child: free
                            ? Container(
                                height: 28,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: c.surfaceContainerHigh,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Text(
                                  tr.gameFreeLeft(widget.free),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1,
                                  ),
                                ),
                              )
                            : LexChip(widget.price),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a hint row says after a tap too short to buy.
String get tooShortText => tr.gameTapTooShort;

/// The ring around a hint's price while it is held: a hairline track in
/// [track], and over it, from the top left of the straight edge and clockwise,
/// the part of the hold done ([progress]) in the hint's [color]. It sits 4 out
/// from the [child] all round.
class HoldRing extends StatelessWidget {
  const HoldRing({
    super.key,
    required this.progress,
    required this.color,
    required this.track,
    required this.child,
  });
  final Animation<double> progress;
  final Color color, track;
  final Widget child;

  @override
  Widget build(BuildContext context) => CustomPaint(
    key: const ValueKey('hold-ring'),
    foregroundPainter: _RingPainter(progress, color, track),
    child: Padding(padding: const EdgeInsets.all(4), child: child),
  );
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.progress, this.color, this.track)
    : super(repaint: progress);
  final Animation<double> progress;
  final Color color, track;

  /// The outline of a stadium [size] big, its edge 1.5 in from the box,
  /// starting where the top's straight edge begins and running clockwise.
  static Path outline(Size size) {
    final r = Rect.fromLTWH(1.5, 1.5, size.width - 3, size.height - 3);
    final rad = r.height / 2;
    return Path()
      ..moveTo(r.left + rad, r.top)
      ..lineTo(r.right - rad, r.top)
      ..arcToPoint(
        Offset(r.right - rad, r.bottom),
        radius: Radius.circular(rad),
      )
      ..lineTo(r.left + rad, r.bottom)
      ..arcToPoint(Offset(r.left + rad, r.top), radius: Radius.circular(rad))
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 3 || size.height <= 3) return;
    final path = outline(size);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = track,
    );
    final p = progress.value.clamp(0.0, 1.0);
    if (p <= 0) return;
    final done = Path();
    var left = p * path.computeMetrics().fold(0.0, (a, m) => a + m.length);
    for (final m in path.computeMetrics()) {
      if (left <= 0) break;
      done.addPath(m.extractPath(0, min(left, m.length)), Offset.zero);
      left -= m.length;
    }
    canvas.drawPath(
      done,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.color != color || old.track != track || old.progress != progress;
}

/// A bought hint above the keyboard, in the tile colours and small: the green
/// hints of a board are one row of five with their letters in place, the
/// yellow or grey ones a row of single tiles.
class HintMiniRow extends StatelessWidget {
  const HintMiniRow({
    super.key,
    required this.kind,
    required String letter,
    int pos = 0,
    this.length = 5,
    this.onDoubleTap,
  }) : letters = const [],
       _one = (letter, pos);

  /// The hints [picks], all of [kind], in one row.
  HintMiniRow.group({
    super.key,
    required this.kind,
    required List<HintPick> picks,
    this.length = 5,
    this.onDoubleTap,
  }) : letters = [for (final p in picks) (p.letter, p.pos)],
       _one = null;

  final HintKind kind;
  final List<(String, int)> letters;
  final (String, int)? _one;

  /// The tiles of a green hint's row: the word's length.
  final int length;

  /// A double tap on a green hint's row puts its letters in their places on
  /// the row being typed and locks them, as a double tap on the greens does
  /// (a screen reader has it as the action "lock greens"). Null: no action.
  final VoidCallback? onDoubleTap;

  static const _size = 22.0;

  List<(String, int)> get _items => _one == null ? letters : [_one];

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final items = _items;
    final caption = switch (kind) {
      HintKind.green => tr.gameInPlace(items.length),
      HintKind.yellow => tr.gameInWordSomewhere(items.length),
      HintKind.grey => tr.gameNotInWord(items.length),
    };
    Widget tile(String ch, {Mark? mark, int at = 0}) => ExcludeSemantics(
      child: SizedBox(
        width: _size,
        height: _size,
        child: MarkTile(
          ch,
          seed: tileSeed(kind.name, at),
          mark: mark,
          size: _size,
        ),
      ),
    );
    final tiles = kind == HintKind.green
        ? [
            for (var i = 0; i < length; i++)
              Padding(
                padding: EdgeInsets.only(right: i < length - 1 ? 3 : 0),
                child: items.any((e) => e.$2 == i)
                    ? tile(
                        items.firstWhere((e) => e.$2 == i).$1,
                        mark: Mark.correct,
                        at: i,
                      )
                    : tile('', at: i),
              ),
          ]
        : [
            for (var i = 0; i < items.length; i++)
              Padding(
                padding: EdgeInsets.only(right: i < items.length - 1 ? 3 : 0),
                child: tile(items[i].$1, mark: _markOf(kind), at: i),
              ),
          ];
    final row = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ...tiles,
        const SizedBox(width: 10),
        // wraps under many letters on a narrow phone
        Flexible(
          child: Text(
            caption,
            style: TextStyle(
              fontSize: captionSize,
              color: c.onSurface.withValues(alpha: dimAlpha),
            ),
          ),
        ),
      ],
    );
    return Semantics(
      label: kind == HintKind.green
          ? tr.gameHintSpoken(
              '${[for (final e in items) tr.gameLetterPosition(e.$1, e.$2 + 1)].join(', ')}, $caption',
            )
          : tr.gameHintSpoken(
              '${[for (final e in items) e.$1].join(' ')} $caption',
            ),
      excludeSemantics: true,
      customSemanticsActions: onDoubleTap == null
          ? null
          : {CustomSemanticsAction(label: tr.gameLockLetters): onDoubleTap!},
      child: onDoubleTap == null
          ? row
          : GestureDetector(
              behavior: HitTestBehavior.opaque,
              onDoubleTap: onDoubleTap,
              child: row,
            ),
    );
  }
}

/// A hint bought, in a finished game's summary: a small square in the hint's
/// colour with a bulb, then what it gave: `b in place 1` for a green hint,
/// `h is in` for a yellow one, the letters ruled out as small grey tiles for
/// the grey hints of a board. [prefix] names the board in a quartet or a relay
/// race (`board 2 · `).
class HintEndLine extends StatelessWidget {
  const HintEndLine(this.group, {super.key, this.prefix = ''});
  final HintGroup group;
  final String prefix;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (fill, fg) = markColors(c, _markOf(group.kind));
    final style = TextStyle(
      fontSize: 13,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    final first = group.picks.first;
    final letters = [for (final p in group.picks) faceOf(p.letter)];
    final said = switch (group.kind) {
      HintKind.green => tr.gameLetterInPlace(letters.first, first.pos + 1),
      HintKind.yellow => tr.gameLetterIsIn(letters.first),
      HintKind.grey => tr.gameLettersNotIn(letters.join(' ')),
    };
    return Semantics(
      label: tr.gameHintSpoken('$prefix$said'),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(
          children: [
            Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                borderRadius: BorderRadius.circular(radiusInner),
              ),
              child: TileMark.under(
                c,
                _markOf(group.kind),
                26,
                Icon(Icons.lightbulb, size: 16, color: fg),
              ),
            ),
            const SizedBox(width: 10),
            if (group.kind == HintKind.grey) ...[
              if (prefix.isNotEmpty) Text(prefix, style: style),
              for (var i = 0; i < group.picks.length; i++)
                Padding(
                  padding: EdgeInsets.only(left: i > 0 ? 6 : 0),
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: MarkTile(
                      group.picks[i].letter,
                      seed: tileSeed('pick', i),
                      mark: Mark.absent,
                      size: 22,
                    ),
                  ),
                ),
            ] else
              Flexible(child: Text('$prefix$said', style: style)),
          ],
        ),
      ),
    );
  }
}

/// The lex an [EarnedRow] shows as a past chip, or null when the row shows why
/// it paid none instead (a hint was used, or the balance was full). For a game
/// opened again [paid] is what it paid (0 for none) and the level's lex stands
/// in for nothing paid; for the game just played [paid] is null and the day's
/// sum, or the level's lex, stands in.
int? _pastLex(Achievement a, {int? paid, bool? hinted, bool? full}) {
  if (hinted ?? appState.lex.lastHinted) return null;
  if (full ?? appState.lex.lastFull.contains(a.id)) return null;
  if (paid != null) return paid > 0 ? paid : lexValue(a);
  return appState.lex.lastToday[a.id] ?? lexValue(a);
}

/// An achievement a finished game earned, in the game's summary: its icon, its
/// name and, once lex is unlocked, its lex: a filled chip for what the game just
/// played paid, else a past (outlined) chip, or the reason when a hint was used
/// or the balance was full. Before lex it says what the achievement asks, as it
/// always did.
class EarnedRow extends StatelessWidget {
  const EarnedRow(this.a, {super.key, this.paid, this.hinted, this.full});
  final Achievement a;

  /// The lex it paid and whether the game had a hint, for a game opened again
  /// (the lex of the game just played when null).
  final int? paid;
  final bool? hinted;

  /// Whether it paid nothing for a full balance, for a game opened again.
  final bool? full;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final lex = appState.lexUnlocked;
    final paid = this.paid ?? appState.lex.lastPaid[a.id] ?? 0;
    final pastLex = _pastLex(a, paid: this.paid, hinted: hinted, full: full);
    // a tap opens the achievement: its levels, medals and the days earned
    void open() {
      try {
        showAchievementDetail(
          context,
          a,
          appState.ach[a.id] ?? AchState(),
          have: socialStats.medals(appState.lang),
        );
      } catch (e) {
        appLog.w('earned', 'detail: ${e.runtimeType}');
      }
    }

    return InkWell(
      key: ValueKey('earned-${a.id}'),
      onTap: open,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          children: [
            TablerIcon(a.icon, size: 30, color: c.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                lex ? a.title : '${a.title}  —  ${a.description}',
                style: TextStyle(color: c.primary, fontSize: 13),
              ),
            ),
            if (lex && this.paid == null && paid > 0) ...[
              // paid now, by the game just played: a filled chip
              const SizedBox(width: 8),
              LexChip(paid, plus: true),
            ] else if (lex) ...[
              // not paid here: the lex from the history as an outlined chip, or
              // the short reason (a hint, a full balance), small and dim
              const SizedBox(width: 8),
              if (pastLex case final n?)
                LexChip(
                  n,
                  plus: true,
                  past: true,
                  key: const ValueKey('earned-unpaid'),
                )
              else
                Text(
                  (hinted ?? appState.lex.lastHinted)
                      ? tr.gameHintWasUsed
                      : tr.gameLexFull(lexValue(a)),
                  key: const ValueKey('earned-unpaid'),
                  style: TextStyle(
                    fontSize: captionSize,
                    color: c.onSurface.withValues(alpha: dimAlpha),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Streak lex paid now for a level reached before (the balance was full then):
/// the achievement, that it was carried over, and what was paid.
class _CarriedRow extends StatelessWidget {
  const _CarriedRow(this.a, this.lex);
  final Achievement a;
  final int lex;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      key: ValueKey('carried-${a.id}'),
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          TablerIcon(a.icon, size: 30, color: c.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '${a.title}  —  ${tr.gameLexCarried}',
              style: TextStyle(color: c.primary, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          LexChip(lex, plus: true),
        ],
      ),
    );
  }
}

/// The medals a finished game earned, folded into one row (issue #272): the
/// lex they paid, how many, their icons and a chevron. A tap opens the list of
/// [EarnedRow]s under it, and a tap again folds it. It starts folded, so the
/// word stays in sight when a game earns many. Nothing when none were earned.
class EarnedFold extends StatefulWidget {
  const EarnedFold(
    this.earned, {
    super.key,
    this.paid,
    this.hinted,
    this.full,
    this.carried = const [],
  });
  final List<Achievement> earned;

  /// The streak lex the game paid for levels reached before it (see
  /// [Lex.lastCarried]); none for a game opened again.
  final List<LexCarry> carried;

  /// The lex each paid and whether the game had a hint, for a game opened
  /// again (the lex of the game just played when null), as in [EarnedRow].
  final Map<String, int>? paid;
  final bool? hinted;

  /// Those that paid nothing for a full balance, for a game opened again.
  final Set<String>? full;

  @override
  State<EarnedFold> createState() => _EarnedFoldState();
}

class _EarnedFoldState extends State<EarnedFold> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final earned = widget.earned;
    final lex = appState.lexUnlocked;
    final carried = <(Achievement, int)>[
      if (lex)
        for (final k in widget.carried)
          if (achievementById(k.id) case final a?)
            if (k.level < a.count) (a.atLevel(k.level), k.lex),
    ];
    if (earned.isEmpty && carried.isEmpty) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    // the lex the game just played paid; for a game opened again, the lex its
    // rows show as past chips (a row with a hint or a full balance adds none)
    var total = 0;
    for (final a in earned) {
      total += widget.paid == null
          ? appState.lex.lastPaid[a.id] ?? 0
          : _pastLex(
                  a,
                  paid: widget.paid![a.id] ?? 0,
                  hinted: widget.hinted,
                  full: widget.full?.contains(a.id) ?? false,
                ) ??
                0;
    }
    for (final (_, got) in carried) {
      total += got;
    }
    // the chip carries the lex; with none the row is just how many
    final chip = lex && total > 0;
    final n = earned.length;
    // only carried lex: no medal to count
    final count = n == 0 ? tr.gameLexCarried : tr.gameMedalCount(n);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const ValueKey('earned-fold'),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: SizedBox(
              height: 30,
              child: Row(
                children: [
                  if (chip) ...[
                    LexChip(total, plus: true, past: widget.paid != null),
                    const SizedBox(width: 10),
                  ],
                  Text(
                    chip ? 'lex · $count' : count,
                    style: TextStyle(color: c.primary, fontSize: 13),
                  ),
                  // the icons take what room is left, shrinking if they must
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final a
                                in n == 0
                                    ? [for (final (a, _) in carried) a]
                                    : earned)
                              Padding(
                                padding: const EdgeInsets.only(left: 3),
                                child: TablerIcon(
                                  a.icon,
                                  size: 18,
                                  color: c.primary,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TablerIcon(
                    _open ? 'chevron-up' : 'chevron-down',
                    size: 22,
                    color: c.onSurface.withValues(alpha: dimAlpha),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open)
          for (final a in earned)
            EarnedRow(
              a,
              paid: widget.paid == null ? null : widget.paid![a.id] ?? 0,
              hinted: widget.paid == null ? null : widget.hinted,
              full: widget.paid == null
                  ? null
                  : widget.full?.contains(a.id) ?? false,
            ),
        if (_open)
          for (final (a, got) in carried) _CarriedRow(a, got),
      ],
    );
  }
}
