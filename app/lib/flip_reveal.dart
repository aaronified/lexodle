import 'dart:math';

import 'package:flutter/material.dart';

/// Whether the flips of the boards (see [FlipReveal]) are over at once. A test
/// turns it on for the whole run (test/flutter_test_config.dart), so a game
/// screen settles the moment a guess is made.
class Flips {
  static bool instant = false;

  /// How long one tile takes to flip, and how long after the one before it a
  /// tile of a row starts.
  static const tile = Duration(milliseconds: 520);
  static const stagger = Duration(milliseconds: 260);

  /// A quick flip: a tile whose colour the player changed.
  static const quick = Duration(milliseconds: 260);

  /// How long a row of [n] tiles takes to flip, with [extra] after its last.
  static Duration rowTime(int n, {Duration extra = Duration.zero}) =>
      stagger * (n - 1) + tile + extra;
}

/// Shows what [builder] makes of [value], and when [value] changes turns over
/// like a card: the old face goes edge-on, the new face comes up. One
/// controller runs the whole flip, after [delay], so every tile of a row takes
/// the same time, whatever else is happening on the screen. A first build, a
/// test, and the reduced motion setting show the new face at once.
class FlipReveal extends StatefulWidget {
  const FlipReveal({
    super.key,
    required this.value,
    required this.builder,
    this.delay = Duration.zero,
    this.duration = Flips.tile,
  });

  /// What is shown; a change of it is a flip.
  final Object? value;
  final Widget Function(BuildContext context, Object? value) builder;
  final Duration delay;
  final Duration duration;

  @override
  State<FlipReveal> createState() => _FlipRevealState();
}

class _FlipRevealState extends State<FlipReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _running = false);
      }
    });
  late Object? _from = widget.value;
  late Object? _to = widget.value;
  var _running = false;

  /// How far through the flip the tile is, 0 to 1, after its delay.
  double get _t {
    final total = widget.delay + widget.duration;
    final ms = _c.value * total.inMilliseconds;
    return ((ms - widget.delay.inMilliseconds) / widget.duration.inMilliseconds)
        .clamp(0.0, 1.0);
  }

  @override
  void didUpdateWidget(FlipReveal old) {
    super.didUpdateWidget(old);
    if (old.value == widget.value) return;
    if (Flips.instant || MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
      _running = false;
      _from = _to = widget.value;
      return;
    }
    // a change in mid-flip goes on from the face that is on show
    _from = _running && _t >= .5 ? _to : (_running ? _from : _to);
    _to = widget.value;
    _running = true;
    _c.duration = widget.delay + widget.duration;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_running) return widget.builder(context, _to);
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        final t = _t;
        final face = t < .5 ? _from : _to;
        final turn = t < .5
            ? Curves.easeIn.transform(t * 2)
            : 1 - Curves.easeOut.transform((t - .5) * 2);
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, .0024)
            ..rotateX(-turn * pi / 2),
          child: widget.builder(context, face),
        );
      },
    );
  }
}
