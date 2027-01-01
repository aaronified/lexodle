import 'dart:math';

import 'package:flutter/foundation.dart' show listEquals, mapEquals, setEquals;
import 'package:flutter/material.dart';

import 'motion.dart';

import 'app_log.dart';
import 'equations.dart' show faceOf;
import 'spoken.dart';
import 'swipe_clear.dart' show CursorDrag;
import 'haptics.dart';
import 'logic.dart';
import 'tiles/still.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show floatShadow;
import 'l10n/tr.dart';

/// The widest screen that counts as a phone: below it the keyboard is bigger.
const phoneWidth = 600.0;

/// The rows of letters of each keyboard layout: QWERTY for the languages in
/// Latin letters, then the Russian and the Ukrainian ЙЦУКЕН. The third row has
/// enter and backspace at its ends.
const keyboardLayouts = [
  ['qwertyuiop', 'asdfghjkl', 'zxcvbnm'],
  ['йцукенгшщзхъ', 'фывапролджэ', 'ячсмитьбю'],
  ['йцукенгшщзхї', 'фівапролджєґ', 'ячсмитьбю'],
];

/// The layout that has the most of [letters] (the first of them on a tie).
List<String> layoutFor(Set<String> letters) {
  int has(List<String> layout) =>
      layout.join().split('').where(letters.contains).length;
  var best = keyboardLayouts.first;
  for (final layout in keyboardLayouts.skip(1)) {
    if (has(layout) > has(best)) best = layout;
  }
  return best;
}

/// Hands back the keyboard of the build before while nothing it draws from has
/// changed, so that a build of the page around it (one per typed letter) does
/// not build every key again: the framework skips a widget that is the very
/// same object. The callbacks are not compared, only whether each is there:
/// they must do the same thing from one build to the next (methods of the
/// page's state, or closures over nothing but it). The theme and the text size
/// still reach the keys, which depend on them themselves.
class KeyboardReuse {
  LetterKeyboard? _last;
  Object? _strings;

  LetterKeyboard call(LetterKeyboard next) {
    final last = _last;
    if (last != null && identical(_strings, tr) && _same(last, next)) {
      return last;
    }
    _strings = tr;
    return _last = next;
  }

  static bool _same(LetterKeyboard a, LetterKeyboard b) =>
      a.key == b.key &&
      a.popups == b.popups &&
      a.numberPad == b.numberPad &&
      a.halves == b.halves &&
      a.enterEnabled == b.enterEnabled &&
      a.enterLabel == b.enterLabel &&
      a.faces == b.faces &&
      (a.onBlank == null) == (b.onBlank == null) &&
      (a.onCursor == null) == (b.onCursor == null) &&
      (a.onInfo == null) == (b.onInfo == null) &&
      setEquals(a.letters, b.letters) &&
      mapEquals(a.marks, b.marks) &&
      mapEquals(a.splits, b.splits) &&
      mapEquals(a.chances, b.chances) &&
      _sameQuads(a.quadMarks, b.quadMarks);

  static bool _sameQuads(
    Map<String, List<Mark?>> a,
    Map<String, List<Mark?>> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (final e in a.entries) {
      final other = b[e.key];
      if (other == null || !listEquals(e.value, other)) return false;
    }
    return true;
  }
}

/// The on-screen keyboard: the layout of the language's script (see
/// [layoutFor]) with the letters it uses, then the language's own extra letters
/// (accents and the like), with keys coloured by what the game has learned
/// about them.
class LetterKeyboard extends StatelessWidget {
  const LetterKeyboard({
    super.key,
    required this.letters,
    required this.onLetter,
    required this.onEnter,
    required this.onBack,
    this.onBlank,
    this.marks = const {},
    this.quadMarks = const {},
    this.halves = false,
    this.splits = const {},
    this.enterLabel,
    this.enterEnabled = true,
    this.numberPad = false,
    this.faces = faceOf,
    this.onCursor,
    this.chances = const {},
    this.popups = true,
    this.onInfo,
  });

  /// A long press on a letter key (or a digit or a sign of the number pad)
  /// asks why it is coloured as it is. Given the letter, not its face.
  final void Function(String letter)? onInfo;

  /// Per letter, the chance that a copy is in place (green) and that a copy is
  /// in the word and not yet in place (yellow): the key shows them as one
  /// column filling it from the bottom, the green first and the yellow on top of
  /// it. A letter with a mark of [marks] is drawn by its mark instead.
  final Map<String, (double, double)> chances;

  /// Moves the cursor of the row being typed by this many tiles: a drag along
  /// the space key (the blank, `_`) does it, as along a phone keyboard's space
  /// bar. Only the games give it; the solvers and the rest do not.
  final void Function(int by)? onCursor;

  /// The number pad of the equations, in place of the letters: the signs along
  /// the top, 7 8 9 / 4 5 6 / 1 2 3 with + and enter tall on the right, then 0
  /// and a wide backspace, and the space (a blank, whose drag moves the cursor)
  /// under it.
  final bool numberPad;

  /// What a key is drawn as.
  final String Function(String) faces;

  /// Whether a pressed letter key shows a small popup with its letter above it.
  /// The games turn it off when nothing could take the letter (the game is
  /// over): the key still sinks under the finger.
  final bool popups;

  final Set<String> letters;
  final Map<String, Mark> marks;

  /// For the games with several boards: per letter, what each board says about
  /// it. A key with any of these is split into equal parts, one per board in
  /// reading order (top left, top right, bottom left, bottom right; two boards
  /// have a half each, left and right), each in that board's feedback colour,
  /// with no edge or gap between them.
  final Map<String, List<Mark?>> quadMarks;

  /// Duo's own keys, while both its boards are in play: a letter key a board has
  /// marked is two halves with a gap between them, the left one board 1's and
  /// the right one board 2's (of [quadMarks]). A letter not tried yet is the
  /// ordinary key, and one that is out on both boards is one grey key.
  final bool halves;

  /// The keys cut in two for one board that disagrees with itself (liar): grey
  /// on the left, the colour given here on the right.
  final Map<String, Mark> splits;
  final void Function(String) onLetter;
  final VoidCallback onEnter;
  final VoidCallback onBack;

  /// Types a blank, a pencil mark for a letter not worked out yet. When set, a
  /// wide key for it sits on a row of its own under the letters.
  final VoidCallback? onBlank;
  final String? enterLabel;

  /// False greys the enter key out and makes it do nothing (the maker's create
  /// key until the word is ready).
  final bool enterEnabled;

  @override
  Widget build(BuildContext context) => ToastAnchor(
    // a toast sits above the keys, never over them
    child: LayoutBuilder(
      builder: (context, box) => _build(context, box.maxWidth < phoneWidth),
    ),
  );

  Widget _build(BuildContext context, bool phone) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    // on a phone the keys are taller and wider (the keys of the phone's own
    // keyboard are about this size), with the letters bigger
    final keyHeight = phone ? 56.0 : 46.0;
    final gap = phone ? 2.0 : 2.5;
    final base = layoutFor(letters);
    final extra = letters.where((l) => !base.join().contains(l)).toList()
      ..sort();
    final rows = <List<String>>[
      for (final r in base) r.split('').where(letters.contains).toList(),
    ];
    // The space row: the same number of extra letters on each side of the
    // space, 0 to 3 (see [planExtras]).
    var sides = <String>[];
    if (onBlank == null) {
      for (var i = 0; i < extra.length; i += 10) {
        rows.add(extra.sublist(i, min(i + 10, extra.length)));
      }
    } else {
      final free =
          1 + base.join().split('').where((l) => !letters.contains(l)).length;
      final plan = planExtras(extra, free);
      for (var i = 0; i < plan.above.length; i += 10) {
        rows.add(plan.above.sublist(i, min(i + 10, plan.above.length)));
      }
      for (var i = 0; i < plan.tucked.length; i++) {
        rows[const [1, 0, 2][min(i, 2)]].add(plan.tucked[i]);
      }
      sides = plan.sides;
    }
    final perSide = sides.length ~/ 2;
    // the enter key, greyed out when it cannot be used
    final enterTap = enterEnabled ? onEnter : () {};
    final enterColors = enterEnabled
        ? (c.primary, c.onPrimary)
        : (c.surfaceContainerHighest, c.onSurface.withValues(alpha: dimAlpha));
    final enterFeel = enterEnabled ? Haptic.submit : Haptic.key;
    // enter and backspace flank the third row of letters
    const actionRow = 2;

    // Letters take the feedback colours; the two action keys have colours of
    // their own, from the scheme: enter is the accent, backspace the error
    // container, so neither can be mistaken for a letter or its feedback.
    Widget key(
      String label,
      VoidCallback tap, {
      Mark? mark,
      double flex = 1,
      (Color fill, Color fg)? colors,
      List<Mark?>? quad,
      (double, double)? chance,
      Haptic feel = Haptic.key,
      void Function(int by)? drag,
      String? ch,
    }) {
      // a single letter, digit or sign shows a popup; enter, delete, the space and
      // the words on the action keys do not
      final popup = popups && label.length == 1 && label != '_' && drag == null;
      final info = onInfo;
      final long = info != null && ch != null ? () => info(ch) : null;
      // each press has its own feel (see [Haptic])
      void press() {
        Haptics.fire(feel);
        tap();
      }

      // what a screen reader says of the key (#343): the enter key by its word,
      // the others by the letter and what the game has said of it
      Widget spoken(Widget child) => Semantics(
        container: true,
        button: true,
        enabled: tap != enterTap || enterEnabled,
        label: switch (label) {
          '⌫' => tr.sharedKeyDelete,
          '_' => tr.sharedKeyBlank,
          _ when ch != null && splits[ch] != null => tr.liarSpokenSplit(
            label,
            markWords(splits[ch]!),
          ),
          _ => keyLabel(label, mark: mark, boards: quad),
        },
        hint: drag == null ? null : tr.sharedDragCursor,
        onTap: press,
        onLongPress: long,
        onLongPressHint: long == null ? null : tr.sharedHearKey,
        excludeSemantics: true,
        child: child,
      );

      final split = ch == null ? null : splits[ch];
      if (split != null) quad = [Mark.absent, split];
      // a duo letter is split once a board has a mark for it; before that it
      // is the ordinary key
      final tried = quad != null && quad.any((m) => m != null);
      final halved = split != null || halves && ch != null && tried;
      if (halved || tried) {
        return Expanded(
          flex: (flex * 10).round(),
          child: spoken(
            Padding(
              padding: EdgeInsets.all(gap),
              child: _Press(
                popup: popup,
                popupFill: tones.s3,
                popupFg: c.onSurface,
                pressFill: quad == null ? tones.s1 : null,
                child: InkWell(
                  onTap: press,
                  onLongPress: long,
                  borderRadius: BorderRadius.circular(radiusInner),
                  child: halved
                      ? _HalvedKey(
                          label: label,
                          marks: quad ?? const [null, null],
                          height: keyHeight,
                          size: phone ? 20 : 16,
                        )
                      : _QuadKey(label: label, marks: quad!, height: keyHeight),
                ),
              ),
            ),
          ),
        );
      }
      if (chance != null && mark == null) {
        return Expanded(
          flex: (flex * 10).round(),
          child: spoken(
            Padding(
              padding: EdgeInsets.all(gap),
              child: _Press(
                popup: popup,
                popupFill: tones.s3,
                popupFg: c.onSurface,
                child: InkWell(
                  onTap: press,
                  onLongPress: long,
                  borderRadius: BorderRadius.circular(radiusInner),
                  child: _ChanceKey(
                    label: label,
                    green: chance.$1,
                    yellow: chance.$2,
                    height: keyHeight,
                  ),
                ),
              ),
            ),
          ),
        );
      }
      // a key not tried yet is outlined, like an empty tile; a mark or an
      // action key is a plain fill of its own
      Color? fill;
      var fg = c.onSurface;
      if (mark != null) (fill, fg) = markColors(c, mark);
      if (colors != null) (fill, fg) = colors;
      // a long label ("enter", "create") shrinks to fit the key, not break
      final letter = FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label,
          maxLines: 1,
          style: TextStyle(
            fontSize: label.length > 1 ? captionSize : (phone ? 21 : 16),
            fontWeight: FontWeight.bold,
            color: fg,
          ),
        ),
      );
      final foot = colors == null ? TileMark.onKey(c, mark) : null;
      final button = InkWell(
        onTap: press,
        onLongPress: long,
        borderRadius: BorderRadius.circular(radiusInner),
        child: Container(
          height: keyHeight,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fill,
            border: fill == null ? Border.all(color: tones.line) : null,
            borderRadius: BorderRadius.circular(radiusInner),
          ),
          child: foot == null
              ? letter
              : SizedBox.expand(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [letter, foot],
                  ),
                ),
        ),
      );
      // the key sinks under the finger (an untried one takes the tonal fill) and
      // a letter shows a popup above it; the action keys and the space only sink
      final pressed = _Press(
        popup: popup,
        popupFill: fill ?? tones.s3,
        popupFg: fg,
        pressFill: mark == null && colors == null ? tones.s1 : null,
        child: button,
      );
      return Expanded(
        flex: (flex * 10).round(),
        child: spoken(
          Padding(
            padding: EdgeInsets.all(gap),
            // a drag along the key (the space) moves the cursor; a tap presses it
            child: drag == null
                ? pressed
                : CursorDrag(onMove: drag, child: pressed),
          ),
        ),
      );
    }

    if (numberPad) {
      // one cell of the pad, and a key two cells tall for + and enter
      final cell = keyHeight + 2 * gap;
      Widget digit(String ch) =>
          key(faces(ch), () => onLetter(ch), mark: marks[ch], ch: ch);
      Widget tall(Widget k) => SizedBox(
        height: cell * 2,
        child: Column(children: [k]),
      );
      return Center(
        child: ConstrainedBox(
          // a number pad is narrower than a row of letters
          constraints: const BoxConstraints(maxWidth: 340),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: phone ? 2 : 6),
            child: Column(
              children: [
                Row(children: [digit('='), digit('/'), digit('*'), digit('-')]),
                Row(
                  children: [
                    Expanded(
                      flex: 30,
                      child: Column(
                        children: [
                          Row(children: [digit('7'), digit('8'), digit('9')]),
                          Row(children: [digit('4'), digit('5'), digit('6')]),
                        ],
                      ),
                    ),
                    Expanded(flex: 10, child: tall(digit('+'))),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      flex: 30,
                      child: Column(
                        children: [
                          Row(children: [digit('1'), digit('2'), digit('3')]),
                          Row(
                            children: [
                              digit('0'),
                              key(
                                '⌫',
                                onBack,
                                flex: 2,
                                colors: (c.errorContainer, c.onErrorContainer),
                                feel: Haptic.erase,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    Expanded(
                      flex: 10,
                      child: tall(
                        key(
                          enterLabel ?? tr.sharedEnter,
                          enterTap,
                          colors: enterColors,
                          feel: enterFeel,
                        ),
                      ),
                    ),
                  ],
                ),
                // the space: a tap is a blank, a drag along it moves the cursor
                if (onBlank != null)
                  Row(children: [key('_', onBlank!, flex: 4, drag: onCursor)]),
              ],
            ),
          ),
        ),
      );
    }

    final pad = Padding(
      padding: EdgeInsets.symmetric(horizontal: phone ? 2 : 6),
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++)
            Row(
              children: [
                // a short row of a language's extra letters keeps keys of the
                // same size, centred, not stretched across the whole row
                if (i > 2 && rows[i].length < 10)
                  Spacer(flex: (10 - rows[i].length) * 5),
                if (i == actionRow)
                  key(
                    enterLabel ?? tr.sharedEnter,
                    enterTap,
                    flex: 1.6,
                    colors: enterColors,
                    feel: enterFeel,
                  ),
                for (final l in rows[i])
                  key(
                    faces(l),
                    () => onLetter(l),
                    mark: marks[l],
                    quad: quadMarks[l],
                    chance: chances[l],
                    ch: l,
                  ),
                if (i == actionRow)
                  key(
                    '⌫',
                    onBack,
                    flex: 1.6,
                    colors: (c.errorContainer, c.onErrorContainer),
                    feel: Haptic.erase,
                  ),
                if (i > 2 && rows[i].length < 10)
                  Spacer(flex: (10 - rows[i].length) * 5),
              ],
            ),
          if (onBlank != null)
            Row(
              children: [
                // the space is never wider than 6 keys; 3 + 3 letters leave 4
                if (perSide < 2) Spacer(flex: (10 - 2 * perSide - 6) * 5),
                for (final l in sides.take(perSide))
                  key(
                    faces(l),
                    () => onLetter(l),
                    mark: marks[l],
                    quad: quadMarks[l],
                    chance: chances[l],
                    ch: l,
                  ),
                key(
                  '_',
                  onBlank!,
                  flex: min(6, 10 - 2 * perSide) / 1,
                  drag: onCursor,
                ),
                for (final l in sides.skip(perSide))
                  key(
                    faces(l),
                    () => onLetter(l),
                    mark: marks[l],
                    quad: quadMarks[l],
                    chance: chances[l],
                    ch: l,
                  ),
                if (perSide < 2) Spacer(flex: (10 - 2 * perSide - 6) * 5),
              ],
            ),
        ],
      ),
    );
    return pad;
  }
}

/// One key split in four by board: a 2 x 2 of the boards' colours, the letter
/// over it in whichever of the page's two text colours reads best on their
/// average. The parts are painted without anti-aliasing at their shared edges,
/// so no seam shows between them.
/// A key under the finger: it sinks to 93% in 90 ms (an untried key takes the
/// [pressFill] tone under it), and a key with a [popup] shows a small key with
/// its letter above it, so the finger does not hide the letter. The popup stays
/// inside the screen (the keys at the edge shift it inward). Reduced motion
/// shows the same without the animation.
class _Press extends StatefulWidget {
  const _Press({
    required this.child,
    required this.popup,
    required this.popupFill,
    required this.popupFg,
    this.pressFill,
  });
  final Widget child;
  final bool popup;
  final Color popupFill, popupFg;
  final Color? pressFill;

  @override
  State<_Press> createState() => _PressState();
}

class _PressState extends State<_Press> {
  bool _down = false;
  OverlayEntry? _entry;
  static const _popupWidth = 44.0, _popupHeight = 56.0, _gap = 6.0;

  void _on(PointerDownEvent e) {
    setState(() => _down = true);
    if (!widget.popup) return;
    try {
      final box = context.findRenderObject() as RenderBox?;
      final overlay = Overlay.maybeOf(context);
      if (box == null || !box.attached || overlay == null) return;
      // (where the key is in the overlay, which is as wide as the window or, in
      // the first run, as the column)
      final under = overlay.context.findRenderObject();
      if (under is! RenderBox || !under.hasSize) return;
      final at = box.localToGlobal(Offset.zero, ancestor: under);
      final screen = under.size.width;
      final left = (at.dx + box.size.width / 2 - _popupWidth / 2).clamp(
        4.0,
        screen - _popupWidth - 4,
      );
      final top = at.dy - _popupHeight - _gap;
      final label = _label(widget.child);
      if (label == null) return;
      final still = Motion.off(context);
      _entry = OverlayEntry(
        builder: (_) => Positioned(
          left: left,
          top: top,
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: still ? 1 : 0, end: 1),
              duration: still ? Duration.zero : Motion.keyPopup,
              curve: Curves.easeOut,
              builder: (context, t, child) => Opacity(
                opacity: t,
                child: Transform.translate(
                  offset: Offset(0, (1 - t) * 6),
                  child: Transform.scale(scale: .9 + .1 * t, child: child),
                ),
              ),
              child: Container(
                key: const ValueKey('key-popup'),
                width: _popupWidth,
                height: _popupHeight,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: widget.popupFill,
                  borderRadius: BorderRadius.circular(radiusElement),
                  boxShadow: floatShadow(context),
                ),
                // (a Material above the letter: an overlay has none, and a text
                // with none draws the yellow double underline of a missing one)
                child: Material(
                  type: MaterialType.transparency,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: widget.popupFg,
                      decoration: TextDecoration.none,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      overlay.insert(_entry!);
    } catch (e) {
      appLog.w('keyboard', 'popup failed ${e.runtimeType}');
      _hide();
    }
  }

  /// The letter on the key: the first [Text] under it.
  String? _label(Widget w) {
    String? found;
    void visit(Element el) {
      if (found != null) return;
      final wd = el.widget;
      if (wd is Text && wd.data != null) {
        found = wd.data;
        return;
      }
      el.visitChildren(visit);
    }

    (context as Element).visitChildren(visit);
    return found;
  }

  void _hide() {
    _entry?.remove();
    _entry = null;
  }

  void _off([PointerEvent? e]) {
    _hide();
    if (mounted && _down) setState(() => _down = false);
  }

  @override
  void dispose() {
    _hide();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final still = Motion.off(context);
    return Listener(
      onPointerDown: _on,
      onPointerUp: _off,
      onPointerCancel: _off,
      child: AnimatedScale(
        scale: _down ? .93 : 1,
        duration: still ? Duration.zero : Motion.keyPress,
        curve: Curves.easeOut,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _down ? widget.pressFill : null,
            borderRadius: BorderRadius.circular(radiusInner),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _QuadKey extends StatelessWidget {
  const _QuadKey({
    required this.label,
    required this.marks,
    required this.height,
  });
  final String label;
  final List<Mark?> marks;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // two boards have a half each, more a quarter
    final parts = marks.length == 2 ? 2 : 4;
    final colors = [
      for (var i = 0; i < parts; i++)
        i < marks.length && marks[i] != null
            ? markColors(c, marks[i]!).$1
            : null,
    ];
    // the average of what is behind the letter, an unset part being the page
    final base = tonesOf(context).s1;
    final shown = [for (final x in colors) x ?? base];
    final avg = Color.fromARGB(
      255,
      shown.map((x) => (x.r * 255).round()).reduce((a, b) => a + b) ~/ parts,
      shown.map((x) => (x.g * 255).round()).reduce((a, b) => a + b) ~/ parts,
      shown.map((x) => (x.b * 255).round()).reduce((a, b) => a + b) ~/ parts,
    );
    // the letter has an outline of the opposite colour, so it reads over any of
    // the four parts, yellow and green included
    final ink = onColor(c, avg);
    // (the other of the page's two text colours)
    final halo = ink == c.surface ? c.onSurface : c.surface;
    // the key's fill is the tonal one, so a key the boards have all greyed (or
    // left clear) still stands out from the page, with no shadow or edge
    // a quarter no board has marked is untried: the key is outlined like any
    // untried key, and filled only when every board has marked it
    final untried = colors.any((x) => x == null);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: untried ? null : base,
        borderRadius: BorderRadius.circular(radiusInner),
      ),
      position: DecorationPosition.background,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: untried ? Border.all(color: tonesOf(context).line) : null,
          borderRadius: BorderRadius.circular(radiusInner),
        ),
        position: DecorationPosition.foreground,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radiusInner),
          child: SizedBox(
            height: height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CustomPaint(
                  key: ValueKey('quad-$label'),
                  painter: QuadPainter(colors),
                ),
                Center(child: _HaloText(label, ink, halo)),
                if (isColourBlind(c))
                  for (var i = 0; i < parts; i++)
                    if (i < marks.length) ?_partMark(c, i),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The mark of the part of board [i] (a row of two over a row of two), in the
  /// middle of its width and at the key's outer edge, clear of the letter. A
  /// half has its mark at the foot, as a whole key does.
  Widget? _partMark(ColorScheme c, int i) {
    final sign = TileMark.onPart(c, marks[i]);
    if (sign == null) return null;
    return Align(
      alignment: Alignment(
        i.isEven ? -1 : 1,
        i < 2 && marks.length != 2 ? -1 : 1,
      ),
      child: FractionallySizedBox(
        widthFactor: .5,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: SizedBox(
            height: TileMark.partHeight,
            child: Center(child: sign),
          ),
        ),
      ),
    );
  }
}

/// One key of duo or liar, cut in two with a gap between the halves. In duo, a
/// key a board has marked: a half for each board, coloured by what that board
/// says of the letter, and outlined if it has said nothing.
/// The letter lies over both with the ring of the quartet's. A letter that is
/// out on both boards is one grey key, as in the games of one board.
class _HalvedKey extends StatelessWidget {
  const _HalvedKey({
    required this.label,
    required this.marks,
    required this.height,
    required this.size,
  });
  final String label;
  final List<Mark?> marks;
  final double height, size;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (marks.every((m) => m == Mark.absent)) {
      final (fill, ink) = markColors(c, Mark.absent);
      return Container(
        key: ValueKey('out-$label'),
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(radiusInner),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.bold,
            color: ink,
          ),
        ),
      );
    }
    const outer = Radius.circular(radiusInner), inner = Radius.circular(2);
    Widget half(int i) {
      final mark = marks[i];
      final sign = TileMark.onPart(c, mark);
      return Expanded(
        child: Container(
          key: ValueKey('half-$label-$i'),
          alignment: Alignment.bottomCenter,
          padding: const EdgeInsets.only(bottom: 5),
          decoration: BoxDecoration(
            color: mark == null ? null : markColors(c, mark).$1,
            border: mark == null
                ? Border.all(color: tonesOf(context).line)
                : null,
            borderRadius: BorderRadius.horizontal(
              left: i == 0 ? outer : inner,
              right: i == 0 ? inner : outer,
            ),
          ),
          child: sign == null
              ? null
              : SizedBox(
                  height: TileMark.partHeight,
                  child: Center(child: sign),
                ),
        ),
      );
    }

    return SizedBox(
      height: height,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [half(0), const SizedBox(width: 2), half(1)],
          ),
          Center(child: _HaloText(label, c.onSurface, c.surface, size: size)),
        ],
      ),
    );
  }
}

/// A split key on its own, as the help draws it: grey on the left, [mark] on the
/// right.
class SplitKey extends StatelessWidget {
  const SplitKey(this.letter, this.mark, {super.key});
  final String letter;
  final Mark mark;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 34,
    child: _HalvedKey(
      label: letter,
      marks: [Mark.absent, mark],
      height: 44,
      size: 17,
    ),
  );
}

/// One key that shows a letter's chances as a column filling it from the
/// bottom: green (a copy in place) at the foot, yellow (a copy in the word, not
/// in place yet) on top of it. The letter is drawn as the quartet keyboard's.
class _ChanceKey extends StatelessWidget {
  const _ChanceKey({
    required this.label,
    required this.green,
    required this.yellow,
    required this.height,
  });
  final String label;
  final double green;
  final double yellow;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    var g = green.clamp(0.0, 1.0), y = yellow.clamp(0.0, 1.0);
    if (g + y > 1) {
      final k = 1 / (g + y);
      g *= k;
      y *= k;
    }
    // a letter that is not certain never fills its key: a strip is left, so a
    // likely word (the chances weigh the words by how common they are) does not
    // look like a sure one
    const unsure = .88;
    if (g + y < .999 && g + y > unsure) {
      final k = unsure / (g + y);
      g *= k;
      y *= k;
    }
    final inner = height;
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: tonesOf(context).s1,
        borderRadius: BorderRadius.circular(radiusInner),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(2),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: g * inner,
              child: ColoredBox(
                key: ValueKey('chance-g-$label'),
                color: markColors(c, Mark.correct).$1,
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: g * inner,
              height: y * inner,
              child: ColoredBox(
                key: ValueKey('chance-y-$label'),
                color: markColors(c, Mark.present).$1,
              ),
            ),
            Center(child: _HaloText(label, c.onSurface, c.surface)),
            ?_fillMark(c, Mark.correct, 0, g * inner),
            ?_fillMark(c, Mark.present, g * inner, y * inner),
          ],
        ),
      ),
    );
  }

  /// The mark of the fill of [mark] that starts [from] the foot of the key and
  /// is [high]: at its left, clear of the letter, half way up the fill. A
  /// sliver too low to hold its mark has none.
  Widget? _fillMark(ColorScheme c, Mark mark, double from, double high) {
    final sign = TileMark.onPart(c, mark);
    if (sign == null || high < (mark == Mark.correct ? 3.5 : 6.5)) return null;
    return Positioned(
      left: 1.5,
      bottom: from,
      height: high,
      child: Center(widthFactor: 1, child: sign),
    );
  }
}

/// Paints [colors] (null = leave clear) as the four quarters of its box, or as
/// its two halves, side by side, when there are two.
class QuadPainter extends CustomPainter {
  QuadPainter(this.colors);
  final List<Color?> colors;

  @override
  void paint(Canvas canvas, Size size) {
    final halves = colors.length == 2;
    final w = size.width / 2, h = halves ? size.height : size.height / 2;
    for (var i = 0; i < colors.length; i++) {
      final color = colors[i];
      if (color == null) continue;
      final x = (i % 2) * w, y = (i ~/ 2) * h;
      canvas.drawRect(
        Rect.fromLTWH(
          x,
          y,
          w + (i % 2 == 0 ? .5 : 0),
          h + (i < 2 && !halves ? .5 : 0),
        ),
        Paint()
          ..color = color
          ..isAntiAlias = false,
      );
    }
  }

  @override
  bool shouldRepaint(QuadPainter old) =>
      old.colors.toString() != colors.toString();
}

/// A letter drawn over colours of every kind: in [color], with a ring of
/// shadows of [halo] all round it (and a soft one), so it can be read on yellow,
/// green and grey alike. One Text, so it is found and tapped as any letter; its
/// nine blurs are worked out once (see [StillText]).
class _HaloText extends StatelessWidget {
  const _HaloText(this.text, this.color, this.halo, {this.size = 17});
  final String text;
  final Color color;
  final Color halo;
  final double size;

  @override
  Widget build(BuildContext context) => StillText(
    reach: 14,
    text: Text(
      text,
      style: TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w900,
        color: color,
        shadows: [
          for (final (dx, dy) in const [
            (-2.0, 0.0),
            (2.0, 0.0),
            (0.0, -2.0),
            (0.0, 2.0),
            (-1.4, -1.4),
            (1.4, -1.4),
            (-1.4, 1.4),
            (1.4, 1.4),
          ])
            Shadow(color: halo, offset: Offset(dx, dy), blurRadius: 1.5),
          Shadow(color: halo.withValues(alpha: .85), blurRadius: 6),
        ],
      ),
    ),
  );
}

/// Where a language's extra letters (accents) go on the keyboard. The space row
/// fills first: up to 3 letters on each side of the space. An odd letter left
/// over is tucked into a free place of the three letter rows (the tenth of the
/// second row, or the place of a letter the language never uses). When that is
/// not enough, rows of up to 10 are built above the space row.
({List<String> above, List<String> sides, List<String> tucked}) planExtras(
  List<String> extra,
  int free,
) {
  (int, int)? fit(int n) {
    for (final s in const [6, 4, 2, 0]) {
      if (s <= n && n - s <= free) return (s, n - s);
    }
    return null;
  }

  var above = 0;
  while (fit(extra.length - above) == null) {
    above = min(above + 10, extra.length);
  }
  final rest = extra.sublist(above);
  final (s, t) = fit(rest.length)!;
  return (
    above: extra.sublist(0, above),
    sides: rest.sublist(0, s),
    tucked: rest.sublist(s),
  );
}
