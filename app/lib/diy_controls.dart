import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';

import 'app_log.dart';
import 'flick.dart';
import 'haptics.dart';
import 'mode_wheel.dart' show modeSwipeSpeed;
import 'stepper_choice.dart' show StepperDots, stepperBoxDecoration;
import 'ui.dart';

/// The width of a chevron's hit area.
const _chevronWidth = 44.0;

/// The width of a chevron's hit area in the stepper's look.
const _filledChevronWidth = 38.0;

/// The height of the swipe and dropdown boxes.
const _boxHeight = 58.0;

/// A choice among a few labelled values, like the free play strip in small:
/// a hairline box with the title over the chosen label, chevrons at both
/// sides. Dragging slides the labels like a ratchet (a tick for each one
/// passed) and settles on the nearest; the chevrons step one. It stops at the
/// first and the last choice and does not loop.
///
/// [filled] gives it the look of the mode settings' stepper: the flat tonal
/// box with no edge, the caption in the on-surface variant, the material
/// chevrons (dim at an end), and a dot for each choice under the value.
class SwipeChoice<T> extends StatefulWidget {
  const SwipeChoice({
    super.key,
    required this.title,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.semanticLabel,
    this.filled = false,
  });

  final String title;
  final List<(T, String)> items;
  final bool filled;
  final T selected;

  /// Called when the box settles on a choice other than [selected].
  final ValueChanged<T> onChanged;
  final String? semanticLabel;

  @override
  State<SwipeChoice<T>> createState() => _SwipeChoiceState<T>();
}

class _SwipeChoiceState<T> extends State<SwipeChoice<T>>
    with SingleTickerProviderStateMixin {
  double _pos = 0;
  int _ticked = 0;
  double _from = 0, _to = 0;
  bool _dragging = false;
  double _slot = 100;

  /// Running over several choices on a flick; and caught there by a finger.
  bool _gliding = false, _caught = false;
  static const _time = Duration(milliseconds: 160);
  late final AnimationController _anim = AnimationController(
    vsync: this,
    duration: _time,
  );

  int get _last => math.max(0, widget.items.length - 1);
  int get _selectedIndex {
    final i = widget.items.indexWhere((e) => e.$1 == widget.selected);
    return i < 0 ? 0 : i;
  }

  int get _nearest => _pos.round().clamp(0, _last);

  @override
  void initState() {
    super.initState();
    _pos = _selectedIndex.toDouble();
    _ticked = _selectedIndex;
    _anim.addListener(() {
      final t = Curves.easeOutCubic.transform(_anim.value);
      setState(() => _setPos(_from + (_to - _from) * t));
    });
  }

  @override
  void didUpdateWidget(SwipeChoice<T> old) {
    super.didUpdateWidget(old);
    if (!_dragging &&
        !_caught &&
        !_anim.isAnimating &&
        (old.selected != widget.selected || old.items != widget.items)) {
      _pos = _selectedIndex.toDouble();
      _ticked = _selectedIndex;
    }
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  void _setPos(double p) {
    _pos = p.clamp(0.0, _last.toDouble());
    final k = _pos.round();
    if (k != _ticked) {
      _ticked = k;
      try {
        Haptics.fire(Haptic.tap);
      } catch (e) {
        appLog.w('swipe-choice', 'could not tick: ${e.runtimeType}');
      }
    }
  }

  /// Runs on to item [target]; with [notify], then reports the value it
  /// lands on, and slides back if the parent refuses it.
  void _goTo(int target, {bool notify = true, double velocity = 0}) {
    _caught = false;
    try {
      target = target.clamp(0, _last);
      final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      void settle() {
        if (!mounted) return;
        _gliding = false;
        setState(() {
          _pos = target.toDouble();
          _ticked = target;
        });
        if (!notify || widget.items.isEmpty) return;
        final v = widget.items[target].$1;
        if (v != widget.selected) {
          try {
            widget.onChanged(v);
          } catch (e) {
            appLog.w(
              'swipe-choice',
              'could not change the choice: ${e.runtimeType}',
            );
          }
          // a refusal leaves `selected` as it was: slide back to it
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted || _dragging || _anim.isAnimating) return;
            if (_selectedIndex != _pos.round()) {
              _goTo(_selectedIndex, notify: false);
            }
          });
        }
      }

      if (reduced || _pos == target.toDouble()) {
        _anim.stop();
        setState(() => _setPos(target.toDouble()));
        settle();
        return;
      }
      _from = _pos;
      _to = target.toDouble();
      _gliding = (_to - _from).abs() > 1.5 && velocity != 0;
      _anim.duration = _gliding
          ? glideTime((_to - _from) * _slot, velocity, _time)
          : _time;
      _anim.forward(from: 0).then((_) => settle());
    } catch (e) {
      appLog.w('swipe-choice', 'could not move: ${e.runtimeType}');
    }
  }

  /// A finger put down stops a glide where it is.
  void _catch(PointerDownEvent _) {
    if (!_gliding) return;
    _anim.stop();
    _gliding = false;
    _caught = true;
  }

  /// A finger that caught a glide and left without dragging: the nearest.
  void _lift(PointerEvent _) {
    if (!_caught) return;
    scheduleMicrotask(() {
      if (mounted && _caught) _goTo(_nearest);
    });
  }

  void _start(DragStartDetails d) {
    _dragging = true;
    _anim.stop();
  }

  void _update(DragUpdateDetails d) {
    setState(() => _setPos(_pos - d.delta.dx / _slot));
  }

  void _end(double velocity) {
    _dragging = false;
    var target = _pos.round();
    if (velocity.abs() >= modeSwipeSpeed) {
      final steps = flickSteps(velocity, _last);
      target = velocity < 0 ? _pos.floor() + steps : _pos.ceil() - steps;
    }
    _goTo(target, velocity: velocity);
  }

  double get _chevronW => widget.filled ? _filledChevronWidth : _chevronWidth;

  Widget _chevron(ColorScheme c, bool next, bool enabled) {
    final title = widget.title;
    return Positioned(
      top: 0,
      bottom: 0,
      left: next ? null : 0,
      right: next ? 0 : null,
      width: _chevronW,
      child: ExcludeSemantics(
        child: GestureDetector(
          key: ValueKey('swipe-$title-${next ? 'next' : 'prev'}'),
          behavior: HitTestBehavior.opaque,
          onTap: enabled ? () => _goTo(_nearest + (next ? 1 : -1)) : null,
          child: Center(
            child: widget.filled
                ? Icon(
                    next ? Icons.chevron_right : Icons.chevron_left,
                    size: chooserIconSize,
                    color: enabled ? c.onSurface : disabledArrowColor(c),
                  )
                : Text(
                    next ? '›' : '‹',
                    style: TextStyle(
                      fontSize: 20,
                      color: enabled ? c.onSurface : disabledArrowColor(c),
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// The caption over the label of item [i]. In the stepper's look the dots
  /// go under the label: the nearest item shows them, moved back to the
  /// middle so they stay still while the labels slide; the others keep their
  /// room.
  Widget _item(ColorScheme c, int i) {
    final here = i == _nearest;
    final color = here ? c.onSurface : c.onSurface.withValues(alpha: dimAlpha);
    final filled = widget.filled;
    return SizedBox(
      width: _slot,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                widget.title,
                maxLines: 1,
                softWrap: false,
                style: TextStyle(
                  fontSize: captionSize,
                  height: 1.1,
                  letterSpacing: filled ? 1 : 1.2,
                  color: filled
                      ? c.onSurfaceVariant
                      : c.onSurface.withValues(alpha: dimAlpha),
                ),
              ),
              const SizedBox(height: 2),
              // a long word in another language shrinks to its slot
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.items[i].$2,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: filled ? 14 : 13,
                    height: 1.15,
                    fontWeight: here ? FontWeight.bold : FontWeight.normal,
                    color: color,
                  ),
                ),
              ),
              if (filled) ...[
                const SizedBox(height: 5),
                Visibility.maintain(
                  visible: here,
                  child: Transform.translate(
                    offset: Offset((_pos - i) * _slot, 0),
                    child: StepperDots(
                      key: here ? ValueKey('swipe-${widget.title}-dots') : null,
                      count: widget.items.length,
                      index: i,
                      small: true,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final items = widget.items;
    if (items.isEmpty) return const SizedBox(height: _boxHeight);
    final many = items.length > 1;
    final n = _nearest;
    final box = Semantics(
      container: true,
      slider: many,
      label: widget.semanticLabel ?? widget.title,
      value: items[n].$2,
      increasedValue: items[math.min(n + 1, _last)].$2,
      decreasedValue: items[math.max(n - 1, 0)].$2,
      onIncrease: many && n < _last ? () => _goTo(n + 1) : null,
      onDecrease: many && n > 0 ? () => _goTo(n - 1) : null,
      child: GestureDetector(
        key: ValueKey('swipe-${widget.title}'),
        behavior: HitTestBehavior.opaque,
        dragStartBehavior: DragStartBehavior.down,
        onHorizontalDragStart: many ? _start : null,
        onHorizontalDragUpdate: many ? _update : null,
        onHorizontalDragEnd: many ? (d) => _end(d.primaryVelocity ?? 0) : null,
        // (a catching tap cancels the drag before it is a tap)
        onHorizontalDragCancel: many
            ? () => _caught ? _dragging = false : _end(0)
            : null,
        child: Container(
          width: double.infinity,
          height: _boxHeight,
          decoration: widget.filled
              ? stepperBoxDecoration(context)
              : BoxDecoration(
                  border: Border.fromBorderSide(hairline(c)),
                  borderRadius: BorderRadius.circular(6),
                ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(
              widget.filled ? radiusContainer : 5,
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                final w = box.maxWidth.isFinite ? box.maxWidth : 180.0;
                _slot = math.max(60.0, w - 2 * _chevronW);
                final mid = _nearest;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: ExcludeSemantics(
                        // the labels fade out a long way before the sides: only
                        // the middle third is solid
                        child: ShaderMask(
                          blendMode: BlendMode.dstIn,
                          shaderCallback: (r) => LinearGradient(
                            colors: [
                              c.surface.withValues(alpha: 0),
                              c.surface,
                              c.surface,
                              c.surface.withValues(alpha: 0),
                            ],
                            stops: const [.12, .36, .64, .88],
                          ).createShader(r),
                          child: Stack(
                            children: [
                              for (
                                var i = math.max(0, mid - 2);
                                i <= math.min(_last, mid + 2);
                                i++
                              )
                                Positioned(
                                  left: w / 2 - _slot / 2 + (i - _pos) * _slot,
                                  top: 0,
                                  bottom: 0,
                                  width: _slot,
                                  child: _item(c, i),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    _chevron(c, false, many && mid > 0),
                    _chevron(c, true, many && mid < _last),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    return Listener(
      onPointerDown: _catch,
      onPointerUp: _lift,
      onPointerCancel: _lift,
      child: box,
    );
  }
}

/// A choice on a line: the title at the left, the chosen label (bold) and its
/// hint at the right, and a native slider with a stop for every item under it.
class LineSlider<T> extends StatelessWidget {
  const LineSlider({
    super.key,
    required this.title,
    required this.items,
    required this.selected,
    required this.onChanged,
    this.enabled = true,
    this.onDisabledTap,
  });

  final String title;
  final List<(T, String, String)> items;
  final T selected;
  final ValueChanged<T> onChanged;

  /// Greyed and still: a tap anywhere calls [onDisabledTap].
  final bool enabled;
  final VoidCallback? onDisabledTap;

  void _change(double v) {
    try {
      final i = v.round().clamp(0, items.length - 1);
      final value = items[i].$1;
      if (value != selected) onChanged(value);
    } catch (e) {
      appLog.w('line-slider', 'could not change the value: ${e.runtimeType}');
    }
  }

  void _tapDisabled() {
    try {
      onDisabledTap?.call();
    } catch (e) {
      appLog.w('line-slider', 'could not tap while off: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    if (items.isEmpty) return const SizedBox.shrink();
    final idx = math.max(0, items.indexWhere((e) => e.$1 == selected));
    final it = items[idx];
    // off, the words take a solid grey that still reads (#307); only the
    // track fades
    final off = enabled ? null : disabledArrowColor(c);
    final dim = off ?? c.onSurface.withValues(alpha: dimAlpha);
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: captionSize,
                letterSpacing: 1.5,
                color: dim,
              ),
            ),
            const Spacer(),
            Text(
              it.$2,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: off,
              ),
            ),
            if (it.$3.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                it.$3,
                style: TextStyle(fontSize: captionSize, color: dim),
              ),
            ],
          ],
        ),
        Opacity(
          opacity: enabled ? 1 : .35,
          child: SizedBox(
            height: 28,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                showValueIndicator: ShowValueIndicator.never,
                trackHeight: 2,
                activeTrackColor: c.primary,
                inactiveTrackColor: c.outlineVariant,
                thumbColor: c.primary,
                activeTickMarkColor: Colors.transparent,
                inactiveTickMarkColor: Colors.transparent,
                disabledActiveTrackColor: c.primary,
                disabledInactiveTrackColor: c.outlineVariant,
                disabledThumbColor: c.primary,
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
              ),
              child: Slider(
                key: ValueKey('slider-$title'),
                min: 0,
                max: math.max(1, items.length - 1).toDouble(),
                divisions: math.max(1, items.length - 1),
                value: idx.toDouble(),
                label: null,
                semanticFormatterCallback: (_) => it.$2,
                onChanged: enabled && items.length > 1 ? _change : null,
              ),
            ),
          ),
        ),
      ],
    );
    if (enabled) return body;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tapDisabled,
      child: AbsorbPointer(child: body),
    );
  }
}

/// A full-width hairline box with the title over [child] (the caller's flag and
/// code), a ▾ at the right edge; a tap calls [onTap]. [filled] gives it the
/// look of a [SwipeChoice] that is [SwipeChoice.filled].
class DropdownBox extends StatelessWidget {
  const DropdownBox({
    super.key,
    required this.title,
    required this.child,
    required this.onTap,
    this.filled = false,
  });

  final String title;
  final Widget child;
  final VoidCallback onTap;
  final bool filled;

  void _tap() {
    try {
      onTap();
    } catch (e) {
      appLog.w('dropdown-box', 'could not open: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = filled
        ? c.onSurfaceVariant
        : c.onSurface.withValues(alpha: dimAlpha);
    return Semantics(
      button: true,
      label: title,
      child: GestureDetector(
        key: ValueKey('dropdown-$title'),
        behavior: HitTestBehavior.opaque,
        onTap: _tap,
        child: Container(
          width: double.infinity,
          height: _boxHeight,
          decoration: filled
              ? stepperBoxDecoration(context)
              : BoxDecoration(
                  border: Border.fromBorderSide(hairline(c)),
                  borderRadius: BorderRadius.circular(6),
                ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: captionSize,
                      height: 1.1,
                      letterSpacing: filled ? 1 : 1.2,
                      color: dim,
                    ),
                  ),
                  const SizedBox(height: 2),
                  DefaultTextStyle.merge(
                    style: TextStyle(
                      fontSize: filled ? 14 : 13,
                      fontWeight: FontWeight.bold,
                    ),
                    child: child,
                  ),
                ],
              ),
              Positioned(
                right: 12,
                child: Text('▾', style: TextStyle(fontSize: 13, color: dim)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
