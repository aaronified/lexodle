import 'dart:math' show max, min;

import 'app_log.dart';

import 'equations.dart' show faceOf;

import 'package:flutter/material.dart';

import 'svg_asset.dart';

import 'lex.dart' show HintKind;
import 'logic.dart';
import 'medal.dart';
import 'motion.dart';
import 'words.dart';
import 'main.dart';
import 'tiles/contour.dart';
import 'tiles/ids.dart' show monoFont;
import 'tiles/look.dart';
import 'tiles/strips.dart' show stripDesigns;
import 'tiles/view.dart';
import 'tonal.dart';
import 'l10n/tr.dart';

export 'medal.dart' show Medal;

/// The one soft line of the app: [outlineVariant], about 1.5 to 2 : 1 against
/// the ground and lighter than the shade of a card, so it shows on both sides
/// (a line between the two would vanish), and far quieter than [ColorScheme.outline].
Color hairlineColor(ColorScheme c) => c.outlineVariant;

/// Width of [hairline].
const hairlineWidth = 0.75;

/// The border of a card, an outlined control, a dialog or a sheet.
BorderSide hairline(ColorScheme c) =>
    BorderSide(color: hairlineColor(c), width: hairlineWidth);

/// How long a toast of [text] stays: long enough to read it (1.5 s, and 40 ms
/// for each letter past 25), and never over 3 s.
Duration toastDuration(String text) {
  final ms = 1500 + 40 * (text.length > 25 ? text.length - 25 : 0);
  return Duration(milliseconds: ms > 3000 ? 3000 : ms);
}

/// How opaque a toast's background is: the board behind it shows through a
/// little. Its text keeps its full colour.
const toastAlpha = .75;

/// The height of a one-line toast.
const toastHeight = 48.0;

/// How far a toast must be dragged, in any direction, to be dismissed.
const toastDragDismiss = 60.0;

/// How far above the top of a screen's keyboard, or of the pills over it, a
/// toast sits on a screen that has one (see [ToastAnchor]).
const toastLiftGap = 2.0;

/// The bottom margin of a toast on a screen with no [ToastAnchor] (the floating
/// snack bar's own).
const toastFootGap = 10.0;

/// The soft shadow under a toast, drawn only outside it so it does not darken
/// the see-through background.
const toastShadow = BoxShadow(
  color: Color(0x59000000),
  offset: Offset(0, 3),
  blurRadius: 8,
);

/// A floating one-line toast, replacing any that is showing.
void showToast(BuildContext context, String text) =>
    showToastOn(ScaffoldMessenger.of(context), text);

/// [showToast] on a messenger already in hand (one kept across an await). On a
/// screen with a keyboard it sits above the keyboard (and the pills over it),
/// so it never covers a key.
void showToastOn(ScaffoldMessengerState messenger, String text) {
  messenger
    ..clearSnackBars()
    ..showSnackBar(toastBar(messenger, Text(text), toastDuration(text)));
}

/// The snack bar every toast is: the app's own box around [content], which
/// can be closed or dragged away.
SnackBar toastBar(
  ScaffoldMessengerState messenger,
  Widget content,
  Duration duration, {
  Key? key,
}) => SnackBar(
  key: key,
  behavior: SnackBarBehavior.floating,
  duration: duration,
  // the toast draws its own box, which can be dragged away
  backgroundColor: Colors.transparent,
  elevation: 0,
  padding: EdgeInsets.zero,
  clipBehavior: Clip.none,
  dismissDirection: DismissDirection.none,
  margin: EdgeInsets.fromLTRB(
    15,
    5,
    15,
    ToastAnchor.liftFor(messenger) ?? toastFootGap,
  ),
  content: _Toast(content),
);

/// Marks the top of what a toast must not cover: the keyboard of a screen, or
/// the pills that float over it. While one is on the screen in front, a toast
/// sits [toastLiftGap] above the highest of them instead of at the foot.
class ToastAnchor extends StatefulWidget {
  const ToastAnchor({super.key, required this.child});
  final Widget child;

  static final _anchors = <_ToastAnchorState>[];

  /// The bottom margin that puts a toast of [messenger] just above the anchors
  /// of the screen in front, or null when that screen has none.
  static double? liftFor(ScaffoldMessengerState messenger) {
    double? lift;
    for (final a in List.of(_anchors)) {
      try {
        final l = a._lift(messenger);
        if (l != null && (lift == null || l > lift)) lift = l;
      } catch (e) {
        appLog.w('toast', 'could not place a toast: ${e.runtimeType}');
      }
    }
    return lift;
  }

  @override
  State<ToastAnchor> createState() => _ToastAnchorState();
}

class _ToastAnchorState extends State<ToastAnchor> {
  @override
  void initState() {
    super.initState();
    ToastAnchor._anchors.add(this);
  }

  @override
  void dispose() {
    ToastAnchor._anchors.remove(this);
    super.dispose();
  }

  /// How far above the foot of its scaffold's safe area a toast must stop to
  /// clear this anchor; null when the anchor is not on the screen in front.
  double? _lift(ScaffoldMessengerState messenger) {
    if (!mounted) return null;
    if (ScaffoldMessenger.maybeOf(context) != messenger) return null;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return null;
    final box = context.findRenderObject() as RenderBox?;
    final scaffoldContext = context
        .findAncestorStateOfType<ScaffoldState>()
        ?.context;
    final scaffold = scaffoldContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached || !box.hasSize) return null;
    if (scaffold == null || !scaffold.attached || !scaffold.hasSize) {
      return null;
    }
    // the scaffold floats its toast above the foot of its safe area (the
    // padding is read where the scaffold is: a SafeArea under it removes it)
    final top = box.localToGlobal(Offset.zero).dy;
    final foot =
        scaffold.localToGlobal(Offset(0, scaffold.size.height)).dy -
        MediaQuery.viewPaddingOf(scaffoldContext!).bottom;
    return max(toastFootGap, foot - top + toastLiftGap);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The box of a toast: its text and a close button, on a see-through ground.
/// A drag of more than [toastDragDismiss] in any direction dismisses it; a
/// shorter one lets it spring back.
class _Toast extends StatefulWidget {
  const _Toast(this.content);
  final Widget content;

  @override
  State<_Toast> createState() => _ToastState();
}

class _ToastState extends State<_Toast> with SingleTickerProviderStateMixin {
  Offset _offset = Offset.zero;
  Offset _from = Offset.zero;

  late final _back = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 200),
  )..addListener(_springBack);

  void _springBack() =>
      setState(() => _offset = Offset.lerp(_from, Offset.zero, _back.value)!);

  @override
  void dispose() {
    _back.dispose();
    super.dispose();
  }

  void _close(SnackBarClosedReason reason) {
    try {
      ScaffoldMessenger.of(context).hideCurrentSnackBar(reason: reason);
    } catch (e) {
      appLog.w('toast', 'could not close a toast: ${e.runtimeType}');
    }
  }

  void _dragEnd() {
    if (_offset.distance > toastDragDismiss) {
      _close(SnackBarClosedReason.swipe);
      return;
    }
    _from = _offset;
    if (Motion.off(context)) {
      setState(() => _offset = Offset.zero);
    } else {
      _back.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Transform.translate(
      offset: _offset,
      child: GestureDetector(
        key: const ValueKey('toast'),
        behavior: HitTestBehavior.opaque,
        // the toast reads as its text and its close button; the drag is for
        // the eye and the finger (a screen reader dismisses it as a snack bar)
        excludeFromSemantics: true,
        onPanStart: (_) => _back.stop(),
        onPanUpdate: (d) => setState(() => _offset += d.delta),
        onPanEnd: (_) => _dragEnd(),
        onPanCancel: _dragEnd,
        child: CustomPaint(
          painter: _ToastShadowPainter(),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.inverseSurface.withValues(alpha: toastAlpha),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: toastHeight),
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 0, 14),
                          child: widget.content,
                        ),
                      ),
                      ExcludeSemantics(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(12, 4, 16, 4),
                          child: Opacity(
                            opacity: .8,
                            child: Text(
                              '×',
                              style: DefaultTextStyle.of(context).style
                                  .copyWith(fontSize: 18, height: 1),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  // the touch area of the ×: 48 wide and the toast's height,
                  // over the end of the text's side, so nothing moves
                  Positioned(
                    top: 0,
                    bottom: 0,
                    right: 0,
                    width: 48,
                    child: Semantics(
                      container: true,
                      button: true,
                      label: tr.sharedClose,
                      excludeSemantics: true,
                      onTap: () => _close(SnackBarClosedReason.dismiss),
                      child: GestureDetector(
                        key: const ValueKey('toast-close'),
                        behavior: HitTestBehavior.opaque,
                        excludeFromSemantics: true,
                        onTap: () => _close(SnackBarClosedReason.dismiss),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// [toastShadow] around a toast's box, and none under it.
class _ToastShadowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final box = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(4),
    );
    final outside = Path.combine(
      PathOperation.difference,
      Path()..addRect((Offset.zero & size).inflate(40)),
      Path()..addRRect(box),
    );
    canvas.save();
    canvas.clipPath(outside);
    canvas.drawRRect(box.shift(toastShadow.offset), toastShadow.toPaint());
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ToastShadowPainter old) => false;
}

/// The sizes of the one-line choosers (the steppers and the mode button): the
/// label, the line under it, and the icons, so they read alike wherever they are.
const chooserLabelSize = 16.0;
const chooserSubSize = captionSize;
const chooserIconSize = 24.0;

/// The mode icon in the title of a game screen.
const headerIconSize = 20.0;

/// Radius by role: inner marks and keys, elements (buttons, fields, tiles, icon
/// tiles), containers (groups, cards), and the top of a sheet. Pills, chips and
/// switches are fully round.
const radiusInner = 6.0;
const radiusElement = 10.0;
const radiusContainer = 12.0;
const radiusSheet = 28.0;

/// The radius of a flat card, the kind with a hairline edge.
const radiusFlat = 6.0;

/// How far a page's and a sheet's cards, text and titles stand in from the
/// sides.
const pageMargin = 16.0;

/// The space between an app bar and the first thing of its page.
const pageTopGap = 4.0;

/// The space between a sheet's title row and its first thing. It is the foot of
/// the head (SheetHeader): a sheet's body adds no padding of its own on top.
const sheetTopGap = 8.0;

/// The space left clear at the end of a tab's scroll, over the tab bar.
const tabEndGap = 24.0;

/// The title in the bar of a game, a lesson or a first-run screen.
const barTitleStyle = TextStyle(fontSize: 14, letterSpacing: 1.5);

/// The title of a sheet.
const sheetTitleStyle = TextStyle(fontSize: 22, fontWeight: FontWeight.w700);

/// How strongly secondary text (captions, notes) shows against the page: dim,
/// but still readable (4.5:1) in both themes.
const dimAlpha = .66;

/// The wrong-place yellow. The scheme's tertiary is too close to its green in
/// a muted Material You palette, so the yellow is its own warm hue, kept at a
/// lightness that reads in both themes: a bright yellow on the dark page, and
/// a deeper amber on the light one, where a pale yellow would vanish (3.20:1 on
/// the cream page, 3.55:1 on the white one of high contrast).
Color yellowOf(ColorScheme c) {
  if (isColourBlind(c)) return c.secondaryFixedDim;
  final dark = c.brightness == Brightness.dark;
  if (isHighContrast(c)) return dark ? strongYellow.$1 : strongYellow.$2;
  return dark ? Tonal.yellow(85) : Tonal.yellow(60);
}

/// Feedback colours. Green (secondary) is the right letter in the right place,
/// yellow the right letter in the wrong place; both are solid tiles with no
/// edge of their own. Absent letters recede into the surface, still the
/// quietest of the three but readable: 4.5:1 on their grey tile (n70 on n25
/// when dark, 5.36:1; n40 on n85 when light, 4.82:1), and one tone more under
/// high contrast (n75, 6.30:1; n35, 5.84:1). With the colour-blind tiles on the
/// right place is blue instead ([colourBlindTiles]).
(Color fill, Color fg) markColors(ColorScheme c, Mark m) => switch (m) {
  Mark.correct =>
    isColourBlind(c)
        ? (c.secondaryFixed, c.onSecondaryFixed)
        : (c.secondary, c.onSecondary),
  Mark.present => (
    yellowOf(c),
    isColourBlind(c) ? c.onSecondaryFixedVariant : onColor(c, yellowOf(c)),
  ),
  Mark.absent =>
    isHighContrast(c)
        ? (c.brightness == Brightness.dark
              ? (Tonal.neutral(40), Tonal.neutral(100))
              : (Tonal.neutral(80), Tonal.neutral(0)))
        : (c.brightness == Brightness.dark
              ? (Tonal.neutral(25), Tonal.neutral(70))
              : (Tonal.neutral(85), Tonal.neutral(40))),
};

/// The mark of a coloured tile, key or square with the colour-blind tiles on, so
/// what it says never rests on its hue: a bar for the right place, a ring for
/// the wrong place, nothing for an absent letter, in the letter's colour. All
/// the places it goes are null (or do nothing) with the setting off.
class TileMark extends StatelessWidget {
  const TileMark._({
    super.key,
    required this.width,
    required this.height,
    this.edge,
    required this.color,
  });

  /// The mark of [mark] at the foot of a tile [size] wide, in a [Stack], or null
  /// when it has none. [inset] is the width of the tile's border, which the
  /// stack is inside of.
  static Widget? onTile(
    ColorScheme c,
    Mark? mark,
    double size, {
    double inset = 0,
  }) => _foot(
    _of(c, mark, _barOf(size), _ringOf(size), _edgeOf(size)),
    (mark == Mark.correct ? size * .11 : size * .1) - inset,
  );

  // full on a large tile; on a small one they shrink with it
  static Size _barOf(double size) =>
      Size(size * .42, max(min(3, max(1.5, size * .075)), size * .06));
  static double _ringOf(double size) => max(min(5, size * .25), size * .1);
  static double _edgeOf(double size) => max(min(1.5, size * .08), size * .03);

  /// How far the letter (half of [size] high) of a tile goes up to clear the
  /// mark: nothing on a large tile, and the same for every colour, the grey
  /// included, so the letters of a row stay on one line. The foot of a g or a y
  /// is .785 of the tile down.
  static double liftOf(ColorScheme c, Mark? mark, double size) =>
      mark == null || !isColourBlind(c)
      ? 0
      : max(0, size * .785 + .8 - (size * .9 - _ringOf(size)));

  /// The mark of [mark] on a squished strip [width] wide, with the size of its
  /// letter and how far that goes up; null with the setting off. The strip is
  /// too low for a mark under its letter: it sits to the left of it (a hint's
  /// bulb is on the right). A strip too narrow for that beside a wide letter (a
  /// long word) has a smaller letter, as its full tile has, with the mark under
  /// it.
  static ({Widget? sign, double font, double lift})? onStrip(
    ColorScheme c,
    Mark? mark,
    double width,
  ) {
    if (mark == null || !isColourBlind(c)) return null;
    if (width < 25) {
      return (
        sign: _foot(_of(c, mark, Size(width * .42, 2), 3.75, 1.25), .5),
        font: 9,
        lift: 3.25,
      );
    }
    // the room beside the letter, which is 8 wide
    final room = (width - 8) / 2;
    final sign = _of(
      c,
      mark,
      Size(min(7, room - 1.5), 2),
      min(5, room - 1.75),
      1.25,
    );
    return (
      sign: sign == null
          ? null
          : Positioned(left: (room - sign.width) / 2, child: sign),
      font: captionSize,
      lift: 0,
    );
  }

  /// [child] (a number or an icon) in the middle of a square [size] wide, with
  /// the mark of [mark] at its foot and the child up to clear it.
  static Widget under(ColorScheme c, Mark? mark, double size, Widget child) {
    final foot = onTile(c, mark, size);
    if (foot == null) return child;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: Offset(0, -liftOf(c, mark, size)),
            child: child,
          ),
          foot,
        ],
      ),
    );
  }

  /// The mark of [mark] in the middle of a square with no letter, a chip of a
  /// legend say, [size] wide; null when it has none.
  static Widget? onChip(ColorScheme c, Mark? mark, double size) {
    final sign = _of(
      c,
      mark,
      Size(size * .5, max(2, size * .16)),
      max(5, size * .44),
      1.5,
    );
    return sign == null ? null : Center(child: sign);
  }

  /// The mark of [mark] on a key of the keyboard, or null when it has none.
  static Widget? onKey(ColorScheme c, Mark? mark) => _foot(
    _of(c, mark, const Size(14, 3), 6, 1.5),
    mark == Mark.correct ? 7 : 6,
  );

  /// The small mark of a part of a key (a quarter of a quartet's, a fill of a
  /// key of chances), or null when it has none.
  static Widget? onPart(ColorScheme c, Mark? mark) =>
      _of(c, mark, const Size(7, 2.5), partHeight, 1.5);
  static const partHeight = 5.5;

  static Widget? _foot(TileMark? sign, double bottom) =>
      sign == null ? null : Positioned(bottom: bottom, child: sign);

  static TileMark? _of(
    ColorScheme c,
    Mark? mark,
    Size bar,
    double ring,
    double edge,
  ) {
    if (mark == null || !isColourBlind(c)) return null;
    final color = markColors(c, mark).$2;
    return switch (mark) {
      Mark.correct => TileMark._(
        key: const ValueKey('mark-bar'),
        width: bar.width,
        height: bar.height,
        color: color,
      ),
      Mark.present => TileMark._(
        key: const ValueKey('mark-ring'),
        width: ring,
        height: ring,
        edge: edge,
        color: color,
      ),
      Mark.absent => null,
    };
  }

  final double width, height;

  /// The thickness of the ring; null for the bar, which is filled.
  final double? edge;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: edge == null
        ? BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))
        : BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: color, width: edge!),
          ),
  );
}

/// A count of a blind game: [n] in a square [size] wide of the colour of
/// [mark], with its mark at the foot ([TileMark]).
class CountSquare extends StatelessWidget {
  const CountSquare(this.n, this.mark, {super.key, required this.size});
  final int n;
  final Mark mark;
  final double size;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final (fill, fg) = markColors(c, mark);
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(3),
      ),
      child: TileMark.under(
        c,
        mark,
        size,
        Text(
          '$n',
          style: TextStyle(
            fontSize: size * .5,
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      ),
    );
  }
}

/// A small square with no letter in the colour of [mark], as a guess is drawn
/// in a list or a legend, with its mark ([TileMark]).
class MarkSquare extends StatelessWidget {
  const MarkSquare(
    this.mark, {
    super.key,
    required this.size,
    required this.radius,
  });
  final Mark mark;
  final double size, radius;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: markColors(c, mark).$1,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: TileMark.onChip(c, mark, size),
    );
  }
}

/// Whether text is drawn larger than normal.
bool largerText(BuildContext context) =>
    MediaQuery.textScalerOf(context).scale(10) > 10;

/// The width [text] takes on one line in [style], at the current text size.
double lineWidth(BuildContext context, String text, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    textScaler: MediaQuery.textScalerOf(context),
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// The width of the longest word of [text]: in less room a word breaks.
double longestWordWidth(BuildContext context, String text, TextStyle style) =>
    [for (final word in text.split(' ')) lineWidth(context, word, style)]
        .fold(0, max);

/// Whether [c] is a high contrast scheme ([schemeOf] with `contrast`): the
/// only schemes whose dim text is the text itself.
bool isHighContrast(ColorScheme c) => c.onSurfaceVariant == c.onSurface;

/// The colour of a stepper's chevron that cannot be pressed (at an end):
/// 3:1 at least on the fills it sits on (n55 on n20 when dark, 3.74:1; n50 on
/// n95 when light, 4.27:1). The words of a control that is off take it too, in
/// place of fading them (#307).
Color disabledArrowColor(ColorScheme c) =>
    c.brightness == Brightness.dark ? Tonal.neutral(55) : Tonal.neutral(50);

/// The bulb a bought hint leaves on a finished board: a bright yellow for a
/// yellow hint and a strong green for a green one, the same in both themes,
/// each with a glow of a darker shade of its own hue (the tile colours are too
/// soft to read on a green tile). Grey hints leave no bulb on the board.
const hintBulbYellow = Color(0xFFF6D83C);
const hintBulbYellowGlow = Color(0xFF8A6A10);
const hintBulbGreen = Color(0xFF2F8A2A);
const hintBulbGreenGlow = Color(0xFF1F4A1B);

/// The fill and the glow of the bulb of a hint of [kind] (null for grey).
(Color fill, Color glow)? hintBulbColors(HintKind kind) => switch (kind) {
  HintKind.yellow => (hintBulbYellow, hintBulbYellowGlow),
  HintKind.green => (hintBulbGreen, hintBulbGreenGlow),
  HintKind.grey => null,
};

/// A small bulb in a hint's colour, with a thin white edge painted under its
/// fill and a soft glow of a darker shade of its hue: the mark on a tile of a
/// finished board where a bought hint gave its letter.
class HintBulb extends StatelessWidget {
  const HintBulb(this.kind, {super.key, required this.size});
  final HintKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = hintBulbColors(kind);
    if (colors == null) return const SizedBox.shrink();
    final (fill, glow) = colors;
    const icon = Icons.lightbulb;
    // the edge is 1.6 of the glyph's 24 units (1.3 on the smallest bulbs),
    // half of it under the fill
    final edge = (size < 12 ? 1.3 : 1.6) * size / 24;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Text(
            String.fromCharCode(icon.codePoint),
            style: TextStyle(
              inherit: false,
              fontFamily: icon.fontFamily,
              package: icon.fontPackage,
              fontSize: size,
              height: 1,
              foreground: Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = edge
                ..strokeJoin = StrokeJoin.round
                ..color = const Color(0xFFFFFFFF),
              shadows: [Shadow(color: glow, blurRadius: 2.5)],
            ),
          ),
          Icon(icon, size: size, color: fill),
        ],
      ),
    );
  }
}

/// The one colour of each measure, wherever it shows: skill is blue, luck
/// yellow, risk green, bits violet. A number keeps its colour whatever its sign or size;
/// for luck the +/- sign carries the direction. The shades are brighter on the
/// dark and black pages and deeper on the light one, so they read on all three.
Color skillColor(ColorScheme c) =>
    c.brightness == Brightness.dark ? Tonal.blue(70) : Tonal.blue(40);

Color luckColor(ColorScheme c) =>
    c.brightness == Brightness.dark ? Tonal.yellow(85) : Tonal.yellow(50);

Color riskColor(ColorScheme c) =>
    c.brightness == Brightness.dark ? Tonal.green(70) : Tonal.green(40);

/// The red of a heart, brighter on the dark and black pages, deeper on the light.
Color heartColor(ColorScheme c) =>
    c.brightness == Brightness.dark ? Tonal.red(70) : Tonal.red(40);

Color bitsColor(ColorScheme c) => c.brightness == Brightness.dark
    ? const Color(0xFFA98BFF)
    : const Color(0xFF7A4FD0);

/// The colour of the measure [which] ('skill', 'luck', 'risk', 'bits').
Color metricColor(ColorScheme c, String which) => switch (which) {
  'skill' => skillColor(c),
  'luck' => luckColor(c),
  'bits' => bitsColor(c),
  _ => riskColor(c),
};

/// The colour of a playstyle behaviour: a gambler is risk's green, a maximiser
/// skill's blue, an eliminator bits' violet, a closer luck's yellow, a prober the
/// accent. A style takes the colour of its early habit.
Color behaviourColor(ColorScheme c, String label) => switch (label) {
  'gambler' => riskColor(c),
  'maximiser' => skillColor(c),
  'eliminator' => bitsColor(c),
  'closer' => luckColor(c),
  _ => c.primary,
};

/// [text] with the words skill, luck and risk (and only those) in their own
/// colours, wherever they stand in it. Returns spans to put in a [Text.rich].
List<InlineSpan> measureSpans(ColorScheme c, String text) {
  final spans = <InlineSpan>[];
  var at = 0;
  // the measures by their name here and, in text not translated, in English
  final names = {
    'skill': 'skill',
    'luck': 'luck',
    'risk': 'risk',
    tr.sharedTextSkill: 'skill',
    tr.sharedTextLuck: 'luck',
    tr.sharedTextRisk: 'risk',
  };
  for (final m in RegExp(
    '(?<![\\p{L}\\p{N}_])(${names.keys.join('|')})(?![\\p{L}\\p{N}_])',
    caseSensitive: false,
    unicode: true,
  ).allMatches(text)) {
    if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
    spans.add(
      TextSpan(
        text: m[0],
        style: TextStyle(color: metricColor(c, names[m[0]!.toLowerCase()]!)),
      ),
    );
    at = m.end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return spans;
}

Color medalColor(ColorScheme c, Medal m) {
  final dark = c.brightness == Brightness.dark;
  return switch (m) {
    Medal.bronze => dark ? const Color(0xFFD28A4D) : const Color(0xFFA45F1D),
    Medal.silver => dark ? const Color(0xFFC4C8CF) : const Color(0xFF6F7782),
    Medal.gold => dark ? const Color(0xFFF0C219) : const Color(0xFFA57C00),
    Medal.platinum => dark ? const Color(0xFF7FDCD8) : const Color(0xFF2F8A99),
  };
}

/// A line that starts with a measure's term and number ('skill 82', 'luck +20',
/// 'risk 30'): the words up to the first colon or dot in the measure's colour,
/// the rest plain. Returns plain text when [text] does not start with [lead].
Widget metricLine(
  BuildContext context,
  String text,
  String which, {
  TextStyle? style,
  Key? key,
  TextAlign? textAlign,
}) {
  final c = Theme.of(context).colorScheme;
  final base = style ?? DefaultTextStyle.of(context).style;
  final stops = [
    for (final m in [text.indexOf(':'), text.indexOf(' ·')])
      if (m >= 0) m,
  ];
  final end = stops.isEmpty
      ? text.length
      : stops.reduce((x, y) => x < y ? x : y);
  final name = switch (which) {
    'skill' => tr.sharedTextSkill,
    'luck' => tr.sharedTextLuck,
    'risk' => tr.sharedTextRisk,
    _ => which,
  };
  if (!text.startsWith(which) && !text.startsWith(name)) {
    return Text(text, key: key, style: style, textAlign: textAlign);
  }
  return Text.rich(
    TextSpan(
      children: [
        TextSpan(
          text: text.substring(0, end),
          style: TextStyle(color: metricColor(c, which)),
        ),
        TextSpan(text: text.substring(end)),
      ],
    ),
    key: key,
    style: base,
    textAlign: textAlign,
  );
}

/// The colour of a difficulty position, [t] from 0 (easiest) to 1 (hardest):
/// the scheme's green (secondary) turning to its purple (primary) through the
/// hues between, so it follows the theme. The hue is counted up or down from the
/// one to the other, not by the shorter way round the wheel, which is what
/// [HSLColor.lerp] does since Flutter 3.50.
Color difficultyColor(ColorScheme c, double t) {
  final from = HSLColor.fromColor(c.secondary);
  final to = HSLColor.fromColor(c.primary);
  final at = t.clamp(0.0, 1.0);
  return HSLColor.lerp(
    from,
    to,
    at,
  )!.withHue(from.hue + (to.hue - from.hue) * at).toColor();
}

/// Readable text on [bg]: the lighter or the darker of the scheme's two
/// surface colours, whichever contrasts more (measured on the light grounds,
/// where the amber of the wrong place sits near the middle; by the lightness of
/// [bg] on the dark ones).
Color onColor(ColorScheme c, Color bg) {
  final light = c.surface.computeLuminance() > c.onSurface.computeLuminance()
      ? c.surface
      : c.onSurface;
  final dark = identical(light, c.surface) ? c.onSurface : c.surface;
  final l = bg.computeLuminance();
  if (c.brightness == Brightness.dark) return l > .35 ? dark : light;
  final onLight = (light.computeLuminance() + .05) / (l + .05);
  final onDark = (l + .05) / (dark.computeLuminance() + .05);
  return onDark >= onLight ? dark : light;
}

/// A language's flag, drawn as an icon from assets/flags: `svg:<name>`, or
/// `svg:<a>+<b>` for a language that merges two variants. Like an icon, [size]
/// is the flag's height; its width follows the flag (36:26, the catalan 3:2),
/// with 2 dp corners. Anything else draws an empty box of the same size.
class FlagBadge extends StatelessWidget {
  const FlagBadge(this.flag, {super.key, this.size = 20});
  final String flag;
  final double size;

  /// Width over height of the flag drawn in assets/flags/[name].svg.
  static double aspect(String name) => name == 'ca' ? 1.5 : 36 / 26;

  @override
  Widget build(BuildContext context) {
    if (!flag.startsWith('svg:')) {
      return SizedBox(width: size * aspect(''), height: size);
    }
    final parts = flag.substring(4).split('+');
    final width = size * aspect(parts.first);
    Widget one(String name) =>
        svgAsset('assets/flags/$name.svg', width: width, height: size);
    // two flags side by side, each cropped to its half
    Widget half(String name, Alignment side) => ClipRect(
      child: Align(alignment: side, widthFactor: .5, child: one(name)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: SizedBox(
        width: width,
        height: size,
        child: parts.length == 2
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  half(parts[0], Alignment.centerLeft),
                  half(parts[1], Alignment.centerRight),
                ],
              )
            : one(parts.first),
      ),
    );
  }
}

/// The badge (the flag) of the language with this [code], or nothing while the
/// languages are not read yet or there is no such language.
Widget languageBadge(String code, {double size = 14}) {
  for (final l in WordBank.loadedLanguages ?? const <Language>[]) {
    if (l.code == code) return FlagBadge(l.flag, size: size);
  }
  return const SizedBox.shrink();
}

/// A Tabler filled icon from assets/icons, tinted with [color].
class TablerIcon extends StatelessWidget {
  const TablerIcon(
    this.name, {
    super.key,
    required this.size,
    required this.color,
  });
  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => svgAsset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
  );
}

/// One letter tile, the one every board draws: filled by its [mark], or an
/// outline when it has none (the line tone while empty, the faint one with a
/// letter); the [cursor] tile has the ink edge and a glow, soft on the cream
/// and stronger on the dark grounds. Tappable when [onTap] is given.
/// How long a tile takes to squish or open (a row of a quartet board).
const squishDuration = Motion.squish;

/// The colour of the dot on a tile the counts settled (the helper's dot):
/// black in the light theme, white in the dark one, whatever the tile's
/// colour, so it reads the same on every tile and the lessons can name it.
Color helperDotColor(ColorScheme c) => c.onSurface;

/// What is random on a tile comes from where it is, so that it stays itself
/// across rebuilds and reopened games, and neighbours differ (two of the same
/// letter too). Give it what names the place: a game, a row, a column. The same
/// parts give the same number on every run and platform (Object.hash does not).
int tileSeed(Object? a, [Object? b, Object? c, Object? d]) {
  var h = 0x811c9dc5;
  for (final u in '$a|$b|$c|$d'.codeUnits) {
    h = (h ^ u) & 0x3fffffff;
    // times 16777619, in two parts so that it is exact on the web too
    h = (h * 403 + ((h & 0x3f) << 24)) & 0x3fffffff;
  }
  return h;
}

class MarkTile extends StatelessWidget {
  const MarkTile(
    this.ch, {
    super.key,
    this.mark,
    required this.size,
    this.onTap,
    this.cursor = false,
    this.locked = false,
    this.fixed = false,
    this.helper = false,
    this.wrong = false,
    this.seen,
    this.missed = false,
    this.hint,
    this.bad = false,
    this.squished,
    this.look,
    this.seed,
  });

  /// The tile's own place (see [tileSeed]); the letter stands in without it.
  final int? seed;

  /// Drawn in this look and not the one in use (the previews of the tiles
  /// page).
  final TileLook? look;
  final String ch;
  final Mark? mark;
  final double size;
  final VoidCallback? onTap;

  /// Whether the letter is locked: a thin accent edge and a lock in the corner.
  final bool locked;

  /// Whether the lock is the game's own (a green) and not the player's (pink).
  final bool fixed;

  /// Whether this is the slot the next typed letter goes into.
  final bool cursor;

  /// Whether the helper set this colour: a dot in the corner, black in the
  /// light theme and white in the dark one ([helperDotColor]), on any tile.
  final bool helper;

  /// Whether the row's colours do not match its counts: a red dot.
  final bool wrong;

  /// For a tile of a blind game with no colour: the colour its letter has on
  /// another tile, as a small dot in the corner (grey, yellow or green).
  final Mark? seen;

  /// The end of a blind game: the colour pencilled here was not the real one;
  /// the tile shows the real colour with a red edge and a soft red glow.
  final bool missed;

  /// On the winning word of a finished game: the hint (yellow or green) that
  /// gave this tile's letter, as a small bulb in the corner where the dots of a
  /// blind game sit. A grey hint shows nothing here.
  final HintKind? hint;

  /// Whether the typed word is not in the list: its letters and edge red.
  final bool bad;

  /// A squished tile: a thin strip, as wide as [size] and [squishedHeight] high,
  /// for a row of a quartet or relay board that is not the one to type. Null
  /// for a tile that never squishes; a squishable one (true or false) opens
  /// and closes smoothly.
  final bool? squished;

  static const squishedHeight = 15.0;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: appState.tileLookChanges,
    builder: (context, _, _) => _tile(context),
  );

  Widget _tile(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final look = this.look ?? tileLook;
    final styled = !look.bare;
    Color? fill;
    Color fg = c.onSurface;
    Color? border = ch.isEmpty ? tones.line : tones.faint;
    var borderWidth = ch.isEmpty ? 1.0 : 1.5;
    // the game's lock (a green in lockdown) is green; the player's own is pink
    final lockColor = fixed ? markColors(c, Mark.correct).$1 : c.primary;
    if (mark != null) {
      (fill, fg) = markColors(c, mark!);
      border = null;
    } else if (ch.isNotEmpty && locked) {
      border = lockColor;
      borderWidth = 1;
    }
    if (missed && mark != null) {
      border = c.error;
      borderWidth = 2;
    }
    if (bad && mark == null) {
      fg = c.error;
      border = c.error;
      borderWidth = 1.5;
    }
    if (cursor) {
      border = c.onSurface;
      borderWidth = 2;
    }
    final dark = c.brightness == Brightness.dark;
    // a soft edge that stays inside the gap between tiles, so a board's bounds
    // do not clip it
    final (glow, blur) = missed
        ? (c.error.withValues(alpha: dark ? .55 : .4), 6.0)
        : cursor
        ? (c.onSurface.withValues(alpha: dark ? .38 : .24), dark ? 6.0 : 5.0)
        : (null, 0.0);
    // a design has its own edge: only what says something stays, and it follows
    // the shape of the design (see tiles/contour.dart)
    final says = cursor || bad || locked || missed;
    final lie = styled ? LieScope.maybeOf(context) : null;
    final edges = [
      if (styled && border != null && says)
        tileEdge(border, borderWidth, glow: glow, blur: blur),
      if (lie case final caught?)
        tileEdge(
          caught ? c.primary : c.onSurface,
          caught ? 2 : 1.5,
          out: 2.25,
          dashed: !caught,
        ),
    ];
    // what is in the corners stays where the flat tile has it, inside its edge
    final inset = styled && border != null && says ? borderWidth : 0.0;
    // a blank is a space typed as a pencil mark, shown as a dim underscore
    final isBlank = ch == ' ';
    final height = squished == true ? squishedHeight : size;
    final strip = squished == true ? TileMark.onStrip(c, mark, size) : null;
    final sign = squished == true
        ? strip?.sign
        : TileMark.onTile(
            c,
            mark,
            size,
            inset: border == null ? 0 : borderWidth,
          );
    final lift = squished == true
        ? strip?.lift ?? stripDesigns[look.style?.number]?.lift ?? 0
        : TileMark.liftOf(c, mark, size);
    final letter = Text(
      isBlank ? '_' : faceOf(ch),
      style: TextStyle(
        fontFamily: look.font.family,
        fontSize: squished == true ? strip?.font ?? captionSize : size * .5,
        height: squished == true ? 1 : null,
        fontWeight: FontWeight.bold,
        color: isBlank ? fg.withValues(alpha: dimAlpha) : fg,
      ),
    );
    return GestureDetector(
      onTap: onTap,
      // only the height of a squishable tile is animated: its colours change
      // at once (a flip brings them), so nothing fades on after the turn
      child: _Squish(
        width: size,
        height: height,
        animated: squished != null,
        child: Container(
          alignment: Alignment.center,
          decoration: styled
              ? null
              : BoxDecoration(
                  color: fill,
                  border: border == null
                      ? null
                      : Border.all(color: border, width: borderWidth),
                  borderRadius: BorderRadius.circular(
                    squished == true
                        ? 4
                        : (size < 30 ? radiusInner : radiusElement),
                  ),
                  boxShadow: glow == null
                      ? null
                      : [BoxShadow(color: glow, blurRadius: blur)],
                ),
          // the whole tile, so the lock sits in its corner, not by the letter
          child: SizedBox.expand(
            child: Stack(
              alignment: Alignment.center,
              // (the line of a design may lie a pixel past its box)
              clipBehavior: styled ? Clip.none : Clip.hardEdge,
              children: [
                if (styled && squished == true) ...[
                  Positioned.fill(
                    child: StyledStrip(
                      look: look,
                      mark: mark,
                      letter: ch,
                      size: size,
                      seed: seed,
                      edges: edges,
                      hinted: hint != null && hint != HintKind.grey,
                    ),
                  ),
                  lift == 0
                      ? letter
                      : Transform.translate(
                          offset: Offset(0, -lift),
                          child: letter,
                        ),
                  ?sign,
                ] else if (styled)
                  StyledTile(
                    look: look,
                    mark: mark,
                    letter: isBlank ? '_' : faceOf(ch),
                    size: size,
                    ink: isBlank ? fg.withValues(alpha: dimAlpha) : fg,
                    seed: seed,
                    edges: edges,
                  )
                else ...[
                  lift == 0
                      ? letter
                      : Transform.translate(
                          offset: Offset(0, -lift),
                          child: letter,
                        ),
                  ?sign,
                ],
                if (wrong)
                  Positioned(
                    top: 4 + inset,
                    left: 4 + inset,
                    child: Container(
                      key: const ValueKey('wrong-dot'),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: c.error,
                      ),
                    ),
                  ),
                if (seen != null && mark == null)
                  Positioned(
                    top: 4 + inset,
                    right: 4 + inset,
                    child: Container(
                      key: const ValueKey('seen-dot'),
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: markColors(c, seen!).$1,
                      ),
                    ),
                  ),
                if (helper)
                  Positioned(
                    top: 4 + inset,
                    right: 4 + inset,
                    child: Container(
                      key: const ValueKey('helper-dot'),
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: helperDotColor(c),
                      ),
                    ),
                  ),
                if (locked)
                  Positioned(
                    top: 3 + inset,
                    right: 3 + inset,
                    child: TablerIcon(
                      'lock',
                      key: const ValueKey('locked'),
                      size: size * .22,
                      color: lockColor,
                    ),
                  ),
                if (hint != null && hint != HintKind.grey)
                  _hintBulb(hint!, height, inset),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The bulb of [kind] in the top right corner: 15 on a full tile (12 on a
  /// blind game's smaller ones), 10 on the small tiles of a quartet, and in
  /// the middle of the height of a squished strip [height] high.
  Widget _hintBulb(HintKind kind, double height, double edge) {
    final small = size < 32 || squished == true;
    final bulb = small ? 10.0 : (size * .3).clamp(12.0, 16.0).toDouble();
    final inset = (small ? 1.0 : 3.0) + edge;
    return Positioned(
      top: squished == true ? max(0.0, (height - bulb) / 2) : inset,
      right: inset,
      child: HintBulb(
        kind,
        key: ValueKey('hint-bulb-${kind.name}'),
        size: bulb,
      ),
    );
  }
}

/// Tells the tile under it that it is the lie of its row (see `LiarMark`): null
/// when it is not, else whether the player caught it.
class LieScope extends InheritedWidget {
  const LieScope({super.key, required this.caught, required super.child});
  final bool? caught;

  static bool? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<LieScope>()?.caught;

  @override
  bool updateShouldNotify(LieScope old) => old.caught != caught;
}

/// A box [width] wide and [height] high; when [animated], a change of its
/// height (a row of a quartet board opening or closing) takes
/// [squishDuration], slowing into place.
class _Squish extends StatelessWidget {
  const _Squish({
    required this.width,
    required this.height,
    required this.animated,
    required this.child,
  });
  final double width, height;
  final bool animated;
  final Widget child;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: height),
    duration: animated && !Motion.off(context) ? squishDuration : Duration.zero,
    curve: Motion.enter,
    child: child,
    builder: (context, h, child) =>
        SizedBox(width: width, height: h, child: child),
  );
}

/// The smallest text of the app: 13 (#342). Every caption, note and label under
/// the normal text takes it; only a letter that scales with a tiny tile is less.
const captionSize = 13.0;

/// Figures of one width (a font without them, Merienda, ignores this).
const tabularFigures = [FontFeature.tabularFigures()];

/// The family for figures that change in place: [monoFont] when the theme's
/// has no figures of one width, else null (the theme's own).
String? steadyFamily(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.fontFamily == 'TileMerienda'
    ? monoFont
    : null;

/// Small tracked lowercase caption, the section label of the whole app.
class Caption extends StatelessWidget {
  const Caption(this.text, {super.key, this.textAlign, this.color})
    : span = null;

  /// A caption with parts of it in colour (see [metricParts]).
  const Caption.rich(TextSpan this.span, {super.key, this.textAlign})
    : text = '',
      color = null;
  final String text;
  final TextSpan? span;
  final TextAlign? textAlign;

  /// In place of the usual dim ink (a board that waits).
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: captionSize,
      letterSpacing: 2,
      color:
          color ??
          Theme.of(context).colorScheme.onSurface.withValues(alpha: dimAlpha),
    );
    return span == null
        ? Text(text, textAlign: textAlign, style: style)
        : Text.rich(span!, textAlign: textAlign, style: style);
  }
}

/// [text] as a span in the colour of the measure [which].
TextSpan metricSpan(ColorScheme c, String text, String which) => TextSpan(
  text: text,
  style: TextStyle(color: metricColor(c, which)),
);

/// A line made of [parts]: each is its text and the measure it stands for
/// ('skill', 'luck', 'daring'), or null for plain text.
TextSpan metricParts(ColorScheme c, List<(String, String?)> parts) => TextSpan(
  children: [
    for (final (t, which) in parts)
      which == null ? TextSpan(text: t) : metricSpan(c, t, which),
  ],
);

/// The one dialog of the app, with a hairline edge: a title, a close cross at
/// the top right, [children] that scroll and [actions] (buttons) in a row at
/// the bottom right. Its fill is one tone under the buttons', so they show.
class HairlineDialog extends StatelessWidget {
  const HairlineDialog({
    super.key,
    required this.title,
    required this.children,
    this.titleColor,
    this.leading,
    this.actions,
    this.closeKey = const ValueKey('dialog-close'),
    this.closeTooltip,
  });
  final String title;
  final Color? titleColor;
  final Widget? leading;
  final List<Widget> children;
  final List<Widget>? actions;
  final Key closeKey;
  final String? closeTooltip;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Dialog(
      backgroundColor: tonesOf(context).s1,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      insetPadding: const EdgeInsets.symmetric(horizontal: 11, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(3),
        side: hairline(c),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(19, 8, 8, 0),
              child: Row(
                children: [
                  if (leading != null) ...[leading!, const SizedBox(width: 10)],
                  Expanded(
                    child: Text(
                      title,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: titleColor,
                      ),
                    ),
                  ),
                  IconButton(
                    key: closeKey,
                    tooltip: closeTooltip ?? tr.sharedClose,
                    icon: const Icon(Icons.close),
                    padding: EdgeInsets.zero,
                    alignment: Alignment.center,
                    constraints: const BoxConstraints.tightFor(
                      width: 48,
                      height: 48,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  19,
                  4,
                  19,
                  actions == null ? 20 : 4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: children,
                ),
              ),
            ),
            if (actions != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    for (final (i, a) in actions!.indexed) ...[
                      if (i > 0) const SizedBox(width: 4),
                      a,
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Shows a [HairlineDialog].
Future<T?> showHairlineDialog<T>(
  BuildContext context, {
  required String title,
  Color? titleColor,
  Widget? leading,
  required List<Widget> children,
  List<Widget>? actions,
}) => showDialog<T>(
  context: context,
  builder: (context) => HairlineDialog(
    title: title,
    titleColor: titleColor,
    leading: leading,
    actions: actions,
    children: children,
  ),
);

/// A small round "i" that opens [text] in a dialog: the long explanations live
/// behind it, beside the heading they belong to. The words skill, luck and risk
/// in the text are in their own colours.
///
/// [InfoDot.lines] opens short lines instead, one idea each: a line may carry a
/// small dim heading over it, and a hairline parts it from the next.
class InfoDot extends StatelessWidget {
  const InfoDot(this.text, {super.key, this.title = ''}) : lines = null;
  const InfoDot.lines(
    List<(String?, String)> this.lines, {
    super.key,
    this.title = '',
  }) : text = '';
  final String text;
  final String title;

  /// The lines, each its heading (null: none) and its text.
  final List<(String?, String)>? lines;

  Widget _body(ColorScheme c) {
    const style = TextStyle(fontSize: 13, height: 1.5);
    final lines = this.lines;
    if (lines == null) {
      return Text.rich(TextSpan(children: measureSpans(c, text)), style: style);
    }
    return Column(
      key: const ValueKey('info-lines'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, (head, line)) in lines.indexed)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: i == lines.length - 1
                ? null
                : BoxDecoration(border: Border(bottom: hairline(c))),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (head != null)
                  Text(
                    head,
                    style: TextStyle(
                      fontSize: captionSize,
                      letterSpacing: 1,
                      color: c.onSurface.withValues(alpha: dimAlpha),
                    ),
                  ),
                Text.rich(
                  TextSpan(children: measureSpans(c, line)),
                  style: style,
                ),
              ],
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return Semantics(
      button: true,
      label: tr.sharedExplain,
      excludeSemantics: true,
      child: InkResponse(
        onTap: () => showHairlineDialog<void>(
          context,
          title: title,
          children: [_body(c)],
        ),
        radius: 16,
        child: Container(
          width: 18,
          height: 18,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c.surfaceContainerHighest,
          ),
          child: Text(
            'i',
            style: TextStyle(
              fontSize: captionSize,
              fontWeight: FontWeight.bold,
              fontStyle: FontStyle.italic,
              color: dim,
            ),
          ),
        ),
      ),
    );
  }
}
