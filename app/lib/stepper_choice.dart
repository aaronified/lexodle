import 'haptics.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'flick.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show ChoiceItem, ChoiceSlider, showPickerSheet;
import 'l10n/tr.dart';

/// How much of a chevron, the dots and the box of an [StepperChoice.off] one
/// is left.
const _offAlpha = .38;

/// The width of a compact stepper's caption column: the same as the row
/// labels of the difficulty matrix, so the two line up.
const stepperCaptionWidth = 84.0;

/// A one-at-a-time slider, `‹ skill only ›`, with a label and a subtitle.
///
/// It changes by the chevrons, by the arrow keys, by horizontal scrolling (a
/// wheel with shift, or a trackpad), and by dragging or swiping. A drag moves
/// the value with the pointer: the current one slides away and fades while its
/// neighbour slides in and fades up, and letting go either completes the step
/// or settles back. The chevrons dim at either end.
class StepperChoice<T> extends StatefulWidget {
  const StepperChoice({
    super.key,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.semanticLabel,
    this.compact = false,
    this.inside = false,
    this.narrow = false,
    this.caption,
    this.leading,
    this.popupTitle,
    this.onTap,
    this.off = false,
  });

  /// Greyed out, the choice of a setting that does not apply: the words take a
  /// grey that still reads (#307) and the rest fades. It does not stop touch:
  /// the caller absorbs that.
  final bool off;

  /// What leads the label of a value (a language's flag), on the box and in
  /// the popup.
  final Widget? Function(T value)? leading;

  /// With it, a tap on the box opens the popup list of the choices under this
  /// title ([showPickerSheet]), as a tap on a [ChoiceSlider]'s name does.
  final String? popupTitle;

  /// Called when the box is tapped, in place of that popup (a language opens
  /// the language sheet).
  final VoidCallback? onTap;

  /// A shorter box (48 high), its name in a column of its own on the left
  /// with the dots under it, for a page that has to fit one screen.
  final bool compact;

  /// The name of the setting, beside the box when [compact], or at the top
  /// inside it when [inside].
  final String? caption;

  /// Everything in one box (the game modes popup): the caption (if any) on
  /// top, the label, the description on one line, and the dots at the bottom.
  /// With a caption it is a small box (52 high, a 13 label) for two in a row;
  /// without, a full-width box (56 high, a 15 label).
  final bool inside;

  /// Narrow chevrons (26 wide, a 20 icon), for a box half a row wide.
  final bool narrow;

  final List<(T value, String label, String? sub)> items;
  final T selected;
  final ValueChanged<T> onChanged;
  final String? semanticLabel;

  @override
  State<StepperChoice<T>> createState() => _StepperChoiceState<T>();
}

class _StepperChoiceState<T> extends State<StepperChoice<T>>
    with SingleTickerProviderStateMixin {
  late int _index = _indexOf(widget.selected);
  final _focus = FocusNode();
  static const _time = Duration(milliseconds: 220);
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: _time,
  );

  /// Running over several values on a flick, [_from] and [_to] then counted in
  /// values from [_start]; caught there by a finger; and a caught value not
  /// yet reported.
  bool _gliding = false, _caught = false, _owed = false;
  int _start = 0;

  /// How far the current value is dragged, in pixels (negative is leftwards).
  double _dx = 0;
  double _width = 1;
  double _from = 0, _to = 0;
  bool _busy = false;

  double _wheel = 0;

  /// A step by wheel is followed by a short pause, so a trackpad's coasting
  /// does not carry on through several values.
  Timer? _cooldown;

  int _indexOf(T v) => max(0, widget.items.indexWhere((i) => i.$1 == v));

  @override
  void initState() {
    super.initState();
    _anim.addListener(() {
      final t = Curves.easeOutCubic.transform(_anim.value);
      final at = _from + (_to - _from) * t;
      setState(() {
        if (!_gliding) {
          _dx = at;
          return;
        }
        // the value nearest to where the glide is, and how far off it is
        final i = _wrap(_start + at.round());
        if (i != _index) Haptics.fire(Haptic.tap);
        _index = i;
        _dx = (at.round() - at) * _width;
      });
    });
  }

  @override
  void didUpdateWidget(StepperChoice<T> old) {
    super.didUpdateWidget(old);
    // the choices can change under it (the lengths of another language)
    if (!_busy &&
        !_owed &&
        (_index >= widget.items.length ||
            widget.items[_index].$1 != widget.selected)) {
      _index = _indexOf(widget.selected);
    }
  }

  @override
  void dispose() {
    _cooldown?.cancel();
    _anim.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// The swiper is a loop: from the last value the next is the first, and the
  /// other way round. With one value there is nothing to move to.
  bool _can(int dir) => widget.items.length > 1;

  int _wrap(int i) =>
      (i % widget.items.length + widget.items.length) % widget.items.length;

  /// Slides to the neighbour in direction [dir] (+1 next, -1 previous).
  void _step(int dir) {
    if (_busy) return;
    if (!_can(dir)) return _settle();
    _caught = false;
    _anim.duration = _time;
    _busy = true;
    Haptics.fire(Haptic.tap);
    _from = _dx;
    _to = dir > 0 ? -_width : _width;
    _anim.forward(from: 0).then((_) {
      if (!mounted) return;
      setState(() {
        _index = _wrap(_index + dir);
        _dx = 0;
        _busy = false;
      });
      _owed = false;
      widget.onChanged(widget.items[_index].$1);
    });
  }

  /// A hard flick: on over [steps] values in direction [dir], reporting only
  /// the one it lands on.
  void _glide(int dir, int steps, double velocity) {
    _caught = false;
    _start = _index;
    _from = -_dx / _width;
    _to = (dir * steps).toDouble();
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      setState(() {
        _index = _wrap(_start + dir * steps);
        _dx = 0;
      });
      return _report();
    }
    _busy = true;
    _gliding = true;
    _anim.duration = glideTime((_to - _from) * _width, velocity, _time);
    _anim.forward(from: 0).then((_) {
      if (!mounted) return;
      setState(() {
        _dx = 0;
        _busy = false;
        _gliding = false;
      });
      _report();
    });
  }

  void _report() {
    _owed = false;
    final value = widget.items[_index].$1;
    if (value == widget.selected) return;
    try {
      widget.onChanged(value);
    } catch (e) {
      appLog.w('stepper', 'choice failed ${e.runtimeType}');
    }
  }

  /// A finger put down stops a glide on the nearest value.
  void _catch(PointerDownEvent _) {
    if (!_gliding) return;
    _anim.stop();
    _gliding = false;
    _busy = false;
    _caught = true;
    _owed = true;
  }

  /// A finger that caught a glide and left without dragging settles it.
  void _lift(PointerEvent _) {
    if (!_caught) return;
    scheduleMicrotask(() {
      if (!mounted || !_caught) return;
      _caught = false;
      _settle();
    });
  }

  bool get _tappable => widget.onTap != null || widget.popupTitle != null;

  /// A tap on the box: [StepperChoice.onTap], or the popup of the choices.
  Future<void> _openPopup() async {
    try {
      // the tap that caught a glide opens nothing
      if (_caught) return;
      final tap = widget.onTap;
      if (tap != null) return tap();
      final title = widget.popupTitle;
      if (title == null || widget.items.length < 2) return;
      final now = widget.items[_index].$1;
      final picked = await showPickerSheet<T>(
        context,
        title: title,
        selected: now,
        items: [
          for (final (v, label, sub) in widget.items)
            ChoiceItem<T>(
              value: v,
              label: label,
              sub: sub,
              leading: widget.leading?.call(v),
            ),
        ],
      );
      if (!mounted || picked == null || picked == now) return;
      setState(() => _index = _indexOf(picked));
      widget.onChanged(picked);
    } catch (e) {
      appLog.w('stepper', 'popup failed ${e.runtimeType}');
    }
  }

  /// Slides back to rest.
  void _settle() {
    if (_busy) return;
    if (_dx == 0) {
      if (_owed) _report();
      return;
    }
    _anim.duration = _time;
    _busy = true;
    _from = _dx;
    _to = 0;
    _anim.forward(from: 0).then((_) {
      if (!mounted) return;
      setState(() {
        _dx = 0;
        _busy = false;
      });
      if (_owed) _report();
    });
  }

  void _drag(double delta) {
    if (_busy) return;
    _caught = false;
    final dir = (_dx + delta) < 0 ? 1 : -1;
    // a loop has a neighbour both ways; one value alone pulls against a rubber band
    final d = _can(dir) ? delta : delta * .3;
    setState(() => _dx = (_dx + d).clamp(-_width, _width));
  }

  void _release(double velocity) {
    if (_busy) return;
    // caught and let go without dragging: the nearest value
    if (_caught) {
      _caught = false;
      return _settle();
    }
    final byVelocity = velocity.abs() > 500;
    final dir = byVelocity ? (velocity < 0 ? 1 : -1) : (_dx < 0 ? 1 : -1);
    if ((byVelocity || _dx.abs() > _width * .3) && _can(dir)) {
      final steps = byVelocity
          ? flickSteps(velocity, widget.items.length - 1)
          : 1;
      steps > 1 ? _glide(dir, steps, velocity) : _step(dir);
    } else {
      _settle();
    }
  }

  // (a catching tap cancels the drag before it is a tap: leave it caught)
  void _cancel() {
    if (!_caught) _release(0);
  }

  void _scroll(PointerScrollEvent e) {
    final horizontal = e.scrollDelta.dx.abs() > e.scrollDelta.dy.abs();
    final shift = HardwareKeyboard.instance.isShiftPressed;
    final d = horizontal ? e.scrollDelta.dx : (shift ? e.scrollDelta.dy : 0.0);
    if (d == 0) return;
    // claim the event so the page does not also scroll
    GestureBinding.instance.pointerSignalResolver.register(e, (_) {
      _wheel += d;
      if (_wheel.abs() > 30 && !_busy && _cooldown == null) {
        _step(_wheel > 0 ? 1 : -1);
        _wheel = 0;
        _cooldown = Timer(const Duration(milliseconds: 140), () {
          _cooldown = null;
        });
      }
    });
  }

  KeyEventResult _key(FocusNode _, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
      _step(1);
    } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  Widget _item(ColorScheme c, int i, {Key? key}) {
    final (value, label, sub) = widget.items[i];
    final off = widget.off ? disabledArrowColor(c) : null;
    final lead = widget.leading?.call(value);
    final text = Text(
      label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: TextStyle(
        fontSize: widget.inside
            ? (widget.caption != null ? captionSize : 15)
            : widget.compact
            ? 15
            : 18,
        fontWeight: FontWeight.bold,
        color: off,
      ),
    );
    return SizedBox(
      key: key,
      width: _width,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: widget.inside ? 0 : 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (lead == null)
              text
            else
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Opacity(opacity: widget.off ? _offAlpha : 1, child: lead),
                  const SizedBox(width: 8),
                  Flexible(child: text),
                ],
              ),
            // a long description wraps rather than being cut short (in a box
            // that holds everything it keeps to one line)
            if (sub != null)
              Text(
                sub,
                textAlign: TextAlign.center,
                maxLines: widget.inside ? 1 : null,
                overflow: widget.inside ? TextOverflow.ellipsis : null,
                style: TextStyle(
                  fontSize: captionSize,
                  // set close, so `skill, luck, words left` keeps to one line at 360
                  letterSpacing: widget.compact ? -.55 : null,
                  color: off ?? c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final n = widget.items.length;
    // nothing to choose from (a list still loading): nothing drawn
    if (n == 0) return const SizedBox.shrink();
    final dir = _dx < 0 ? 1 : -1;
    final p = (_dx.abs() / _width).clamp(0.0, 1.0);

    final height = widget.inside
        ? (widget.caption != null ? 52.0 : 56.0)
        : widget.compact
        ? 48.0
        : 64.0;
    final chevronWidth = widget.narrow ? 26.0 : 38.0;
    final short = widget.compact || widget.inside;
    final faded = widget.off
        ? c.onSurfaceVariant.withValues(alpha: _offAlpha)
        : null;
    Widget chevron(int d, IconData icon, String tip) => IconButton(
      tooltip: tip,
      onPressed: _can(d) ? () => _step(d) : null,
      icon: Icon(icon, size: widget.narrow ? 20 : chooserIconSize),
      // drawn narrower in a short box, so a description has room on one
      // line, but 48 wide to touch: the rest lies over the value's side. At an
      // end the chevron stays 3:1 against its box
      style: short
          ? IconButton.styleFrom(
              padding: d < 0
                  ? EdgeInsets.only(right: 48 - chevronWidth)
                  : EdgeInsets.only(left: 48 - chevronWidth),
              minimumSize: const Size(48, 48),
              fixedSize: const Size(48, 48),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              foregroundColor: faded,
              disabledForegroundColor: disabledArrowColor(c),
              // the highlight is drawn about the glyph, not the whole area
              overlayColor: Colors.transparent,
              splashFactory: NoSplash.splashFactory,
            ).copyWith(
              foregroundBuilder: (context, states, child) => DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color:
                      states.contains(WidgetState.pressed) ||
                          states.contains(WidgetState.hovered) ||
                          states.contains(WidgetState.focused)
                      ? c.onSurface.withValues(alpha: .1)
                      : null,
                ),
                child: child,
              ),
            )
          : IconButton.styleFrom(
              foregroundColor: faded,
              disabledForegroundColor: disabledArrowColor(c),
            ),
    );
    // the chevron's place in the row: the button itself, or in a short box the
    // room it is drawn in, the button being laid over it
    Widget slot(int d, IconData icon, String tip) => short
        ? SizedBox(width: chevronWidth, height: 48)
        : chevron(d, icon, tip);
    Widget over(int d, IconData icon, String tip) => Positioned(
      top: 0,
      bottom: 0,
      left: d < 0 ? 0 : null,
      right: d > 0 ? 0 : null,
      width: 48,
      child: Center(
        // a swipe that starts on the chevron still swipes the value
        child: GestureDetector(
          onHorizontalDragUpdate: (e) => _drag(e.delta.dx),
          onHorizontalDragEnd: (e) => _release(e.primaryVelocity ?? 0),
          onHorizontalDragCancel: _cancel,
          child: chevron(d, icon, tip),
        ),
      ),
    );

    final drawn = StepperDots(
      count: n,
      index: _index,
      small: widget.compact || widget.inside,
      // in the narrow caption column many dots (the languages) take two rows
      wrap: widget.compact && !widget.inside,
      alignment: widget.compact && !widget.inside
          ? MainAxisAlignment.start
          : MainAxisAlignment.center,
    );
    final dots = Opacity(opacity: widget.off ? _offAlpha : 1, child: drawn);
    final fill = stepperBoxDecoration(context);

    return Semantics(
      container: true,
      label: widget.semanticLabel,
      value: widget.items[_index].$2,
      increasedValue: _can(1) ? widget.items[_wrap(_index + 1)].$2 : null,
      decreasedValue: _can(-1) ? widget.items[_wrap(_index - 1)].$2 : null,
      onIncrease: _can(1) ? () => _step(1) : null,
      onDecrease: _can(-1) ? () => _step(-1) : null,
      onTap: _tappable ? _openPopup : null,
      child: Listener(
        onPointerDown: _catch,
        onPointerUp: _lift,
        onPointerCancel: _lift,
        child: Focus(
          focusNode: _focus,
          onKeyEvent: _key,
          child: _layout(
            dots,
            Container(
              constraints: BoxConstraints(minHeight: height),
              decoration: widget.off
                  ? fill.copyWith(
                      color: fill.color!.withValues(alpha: _offAlpha),
                    )
                  : fill,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  Row(
                    children: [
                      slot(-1, Icons.chevron_left, tr.homePrevious),
                      Expanded(
                        child: Listener(
                          onPointerSignal: (e) {
                            if (e is PointerScrollEvent) _scroll(e);
                          },
                          onPointerPanZoomUpdate: (e) => _drag(e.panDelta.dx),
                          onPointerPanZoomEnd: (_) => _release(0),
                          child: GestureDetector(
                            key: const ValueKey('step-viewport'),
                            behavior: HitTestBehavior.opaque,
                            // a click puts the arrow keys on this slider
                            onTapDown: (_) => _focus.requestFocus(),
                            // like a slider's name, a tap opens its choices
                            onTap: _tappable ? _openPopup : null,
                            onHorizontalDragUpdate: (d) => _drag(d.delta.dx),
                            onHorizontalDragEnd: (d) =>
                                _release(d.primaryVelocity ?? 0),
                            onHorizontalDragCancel: _cancel,
                            child: ClipRect(
                              child: LayoutBuilder(
                                builder: (context, box) {
                                  _width = max(1, box.maxWidth);
                                  final slides = Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      Transform.translate(
                                        offset: Offset(_dx, 0),
                                        child: Opacity(
                                          key: const ValueKey('step-current'),
                                          opacity: 1 - p,
                                          child: _item(c, _index),
                                        ),
                                      ),
                                      if (_dx != 0 && _can(dir))
                                        Transform.translate(
                                          offset: Offset(
                                            _dx + (dir > 0 ? _width : -_width),
                                            0,
                                          ),
                                          child: Opacity(
                                            key: const ValueKey(
                                              'step-incoming',
                                            ),
                                            opacity: p,
                                            child: _item(
                                              c,
                                              _wrap(_index + dir),
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                  return ConstrainedBox(
                                    constraints: BoxConstraints(
                                      minHeight: height,
                                    ),
                                    child: widget.inside
                                        ? _inside(c, slides, dots)
                                        : slides,
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      ),
                      slot(1, Icons.chevron_right, tr.homeNext),
                    ],
                  ),
                  if (short) over(-1, Icons.chevron_left, tr.homePrevious),
                  if (short) over(1, Icons.chevron_right, tr.homeNext),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The inside of a box that holds everything ([StepperChoice.inside]): the
  /// caption and the dots stay put while the value slides between them.
  Widget _inside(ColorScheme c, Widget slides, Widget dots) => Column(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      if (widget.caption != null)
        Text(
          widget.caption!,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: captionSize,
            letterSpacing: 1,
            height: 1.1,
            color: widget.off ? disabledArrowColor(c) : c.onSurfaceVariant,
          ),
        ),
      slides,
      const SizedBox(height: 3),
      dots,
    ],
  );

  /// The box with its dots: under it, or when [StepperChoice.compact] beside
  /// it, under the caption in a column of their own.
  Widget _layout(Widget dots, Widget box) {
    if (widget.inside) return box;
    if (!widget.compact) {
      return Column(children: [box, const SizedBox(height: 8), dots]);
    }
    final c = Theme.of(context).colorScheme;
    final caption = widget.caption;
    // at large text a caption too long for its column goes over the box, the
    // dots beside it, rather than break inside a word
    if (caption != null &&
        largerText(context) &&
        longestWordWidth(
              context,
              caption,
              const TextStyle(fontSize: captionSize, letterSpacing: 0),
            ) >
            stepperCaptionWidth - 10) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(2, 0, 2, 2),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    caption,
                    style: TextStyle(
                      fontSize: captionSize,
                      letterSpacing: 0,
                      color: widget.off
                          ? disabledArrowColor(c)
                          : c.onSurfaceVariant,
                    ),
                  ),
                ),
                dots,
              ],
            ),
          ),
          box,
        ],
      );
    }
    return Row(
      children: [
        SizedBox(
          width: stepperCaptionWidth,
          child: Padding(
            padding: const EdgeInsets.only(left: 2, right: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.caption != null)
                  Text(
                    widget.caption!,
                    style: TextStyle(
                      fontSize: captionSize,
                      letterSpacing: 0,
                      color: widget.off
                          ? disabledArrowColor(c)
                          : c.onSurfaceVariant,
                    ),
                  ),
                const SizedBox(height: 6),
                dots,
              ],
            ),
          ),
        ),
        Expanded(child: box),
      ],
    );
  }
}

/// The box of a [StepperChoice]: a flat tonal fill at the container radius,
/// with no edge. Other choosers that take the stepper's look use it too.
BoxDecoration stepperBoxDecoration(BuildContext context) => BoxDecoration(
  color: tonesOf(context).s1,
  borderRadius: BorderRadius.circular(radiusContainer),
);

/// The dots of a [StepperChoice]: one for each of [count] choices, the one at
/// [index] in the accent and the rest in the outline variant. [small] ones (5
/// across, 2 apart each side) go in a compact stepper; else 6 across, 3 apart.
class StepperDots extends StatelessWidget {
  const StepperDots({
    super.key,
    required this.count,
    required this.index,
    this.small = false,
    this.alignment = MainAxisAlignment.center,
    this.wrap = false,
  });

  final int count;
  final int index;
  final bool small;
  final MainAxisAlignment alignment;

  /// Wraps onto a second row when there are too many dots for the width.
  final bool wrap;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dots = [
      for (var i = 0; i < count; i++)
        Container(
          width: small ? 5 : 6,
          height: small ? 5 : 6,
          margin: EdgeInsets.symmetric(horizontal: small ? 2 : 3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: i == index ? c.primary : c.outlineVariant,
          ),
        ),
    ];
    if (wrap) return Wrap(runSpacing: 3, children: dots);
    return Row(mainAxisAlignment: alignment, children: dots);
  }
}
