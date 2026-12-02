import 'dart:math';

import 'package:flutter/material.dart';

import 'motion.dart';

/// A count shown as the leaf of a date calendar. With no [count] it is a
/// greyed box with no number ([blank]). When the count comes, the box flaps
/// from blank to 0 and then once for each number up to the count (blank, 0, 1,
/// 2, 3), taking its colour ([fill], with [ink] for the digit) from the first
/// flap: the top half of the leaf on show falls round its bottom edge, then
/// the bottom half of the next one comes down over the old, with a 1 px split
/// across the middle while it flaps.
///
/// One controller runs every flap of a count. A flap takes [step], or less so
/// that a big count is still over within [longest]. A first build that already
/// has its count, a test and the reduced motion setting show the count at
/// once, and so does a change of [epoch] while it flaps (a new guess was made).
class FlapCount extends StatefulWidget {
  const FlapCount({
    super.key,
    required this.count,
    required this.size,
    required this.fill,
    required this.ink,
    required this.blank,
    this.epoch,
  });

  /// The number, or null for the box with no number.
  final int? count;
  final double size;
  final Color fill, ink, blank;

  /// A change of it, with [count] as it was, ends the flaps at once.
  final Object? epoch;

  /// How long one flap takes, and the longest all the flaps of a count take.
  static const step = Duration(milliseconds: 100);
  static const longest = Duration(milliseconds: 600);

  /// How long the flaps up to [count] take: one from blank to 0, then one for
  /// each number.
  static Duration total(int count) {
    final ms = step.inMilliseconds * (max(0, count) + 1);
    return Duration(milliseconds: min(ms, longest.inMilliseconds));
  }

  @override
  State<FlapCount> createState() => _FlapCountState();
}

class _FlapCountState extends State<FlapCount>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _running = false);
      }
    });
  var _running = false;

  /// The count the flaps run up to.
  var _to = 0;

  void _snap() {
    _c.stop();
    _running = false;
  }

  @override
  void didUpdateWidget(FlapCount old) {
    super.didUpdateWidget(old);
    final n = widget.count;
    if (old.count == n) {
      if (_running && old.epoch != widget.epoch) _snap();
      return;
    }
    // only a count that comes to a blank box flaps: one that goes, or changes,
    // is shown as it is
    if (n == null || old.count != null || Motion.off(context)) {
      _snap();
      return;
    }
    _to = max(0, n);
    _running = true;
    _c.duration = FlapCount.total(_to);
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// A whole leaf: the box with number [n], or the blank box with none.
  Widget _leaf(int? n) => Container(
    width: widget.size,
    height: widget.size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: n == null ? widget.blank : widget.fill,
      borderRadius: BorderRadius.circular(3),
    ),
    child: n == null
        ? null
        : Text(
            '$n',
            style: TextStyle(
              fontSize: widget.size * .5,
              fontWeight: FontWeight.bold,
              color: widget.ink,
            ),
          ),
  );

  /// The top or the bottom half of the leaf of [n].
  Widget _half(int? n, {required bool top}) => ClipRect(
    child: Align(
      alignment: top ? Alignment.topCenter : Alignment.bottomCenter,
      heightFactor: .5,
      child: _leaf(n),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!_running) return _leaf(widget.count);
    final size = widget.size;
    return SizedBox(
      width: size,
      height: size,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          // the flaps: number k comes with flap k, over the one before it
          // (the blank box before 0)
          final flaps = _to + 1;
          final x = _c.value * flaps;
          final k = min(x.floor(), flaps - 1);
          final p = (x - k).clamp(0.0, 1.0);
          final from = k == 0 ? null : k - 1;
          final falling = p < .5;
          return Stack(
            children: [
              // behind the flap: the top of the next number, the bottom of
              // the one on show
              Positioned(top: 0, left: 0, child: _half(k, top: true)),
              Positioned(bottom: 0, left: 0, child: _half(from, top: false)),
              if (falling)
                Positioned(
                  top: 0,
                  left: 0,
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0024)
                      ..rotateX(-p * pi),
                    child: _half(from, top: true),
                  ),
                )
              else
                Positioned(
                  bottom: 0,
                  left: 0,
                  child: Transform(
                    alignment: Alignment.topCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, .0024)
                      ..rotateX((1 - p) * pi),
                    child: _half(k, top: false),
                  ),
                ),
              // the split between the two halves
              Positioned(
                left: 0,
                right: 0,
                top: size / 2 - .5,
                height: 1,
                child: ColoredBox(
                  color: Theme.of(context).scaffoldBackgroundColor,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
