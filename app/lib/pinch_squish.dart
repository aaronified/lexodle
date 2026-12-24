import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_log.dart';
import 'modes.dart';
import 'main.dart';

/// Wraps a play board: two fingers moving together squish the past rows of
/// [mode], apart open them; so does Ctrl and the scroll wheel on a computer.
/// Raw pointer events, so it does not fight taps or scrolling. The board is
/// rebuilt by [builder] when the setting changes.
class PinchSquish extends StatefulWidget {
  const PinchSquish({super.key, required this.mode, required this.builder});
  final GameMode mode;
  final WidgetBuilder builder;

  /// How close (together) and how far (apart) the fingers go, of where they
  /// began, for the gesture to count.
  static const together = .8;
  static const apart = 1.25;

  /// Whether the latest touch on a board had two fingers: a swipe made of it
  /// is no swipe.
  static bool pinched = false;

  @override
  State<PinchSquish> createState() => _PinchSquishState();
}

class _PinchSquishState extends State<PinchSquish> {
  final _points = <int, Offset>{};

  /// The fingers' distance when the second came down; 0 once used.
  double _from = 0;

  double get _distance {
    final p = _points.values.toList();
    return (p[0] - p[1]).distance;
  }

  void _down(PointerDownEvent e) {
    if (e.kind != PointerDeviceKind.touch) return;
    if (_points.isEmpty) PinchSquish.pinched = false;
    _points[e.pointer] = e.position;
    if (_points.length == 2) PinchSquish.pinched = true;
    _from = _points.length == 2 ? _distance : 0;
  }

  void _move(PointerMoveEvent e) {
    if (!_points.containsKey(e.pointer)) return;
    _points[e.pointer] = e.position;
    if (_points.length != 2 || _from <= 0) return;
    final ratio = _distance / _from;
    if (ratio < PinchSquish.together) {
      _from = 0;
      _squish(widget.mode, true);
    } else if (ratio > PinchSquish.apart) {
      _from = 0;
      _squish(widget.mode, false);
    }
  }

  void _up(PointerEvent e) {
    _points.remove(e.pointer);
    _from = 0;
    // over once the last finger is up, and the swipe it may have ended has
    // read it: a swipe on another page must not be taken for a pinch
    if (_points.isEmpty) scheduleMicrotask(() => PinchSquish.pinched = false);
  }

  @override
  void dispose() {
    PinchSquish.pinched = false;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerDown: _down,
    onPointerMove: _move,
    onPointerUp: _up,
    onPointerCancel: _up,
    onPointerSignal: (e) => _signal(widget.mode, e),
    child: ListenableBuilder(
      listenable: appState,
      builder: (context, _) => widget.builder(context),
    ),
  );
}

void _squish(GameMode mode, bool on) {
  try {
    appState.setSquishIn(mode, on);
  } catch (e) {
    appLog.w('squish', 'could not squish: ${e.runtimeType}');
  }
}

/// Ctrl and the wheel (or a trackpad's pinch, which the web gives as a scale).
/// The first to register for an event gets it, so a scroll view under it does
/// not also scroll (see [PinchWheel]).
void _signal(GameMode mode, PointerSignalEvent e) {
  final bool on;
  if (e is PointerScaleEvent && e.scale != 1) {
    on = e.scale < 1;
  } else if (e is PointerScrollEvent &&
      e.scrollDelta.dy != 0 &&
      HardwareKeyboard.instance.isControlPressed) {
    on = e.scrollDelta.dy > 0;
  } else {
    return;
  }
  GestureBinding.instance.pointerSignalResolver.register(
    e,
    (_) => _squish(mode, on),
  );
}

/// The content of a board's scroll view, inside [PinchSquish]: it takes
/// Ctrl and the wheel before the scroll view does.
class PinchWheel extends StatelessWidget {
  const PinchWheel({super.key, required this.mode, required this.child});
  final GameMode mode;
  final Widget child;

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.translucent,
    onPointerSignal: (e) => _signal(mode, e),
    child: child,
  );
}
