import 'package:flutter/material.dart';

import 'flip_reveal.dart';

/// How long the app's animations take, in one place. The rule they follow: no
/// animation may look as if it stalls the game. A tap or a key is answered at
/// once and is never held back by an animation; a small move (a pop, a shake, a
/// squish, a settle) takes 100 to 300 ms; a sheet, a page or a panel takes 200
/// to 280 ms and slows into place. The flips of the boards are in [Flips], the
/// counts of a blind row in `FlapCount`.
class Motion {
  /// Whether nothing moves here: the reduced motion setting, or a test (see
  /// [Flips.instant]). What would have moved is shown where it ends.
  static bool off(BuildContext context) =>
      Flips.instant || MediaQuery.disableAnimationsOf(context);

  /// A tile pops a little as its letter is typed.
  static const pop = Duration(milliseconds: 120);
  static const popScale = 1.1;

  /// The row being typed shakes to the side when enter is refused.
  static const nudge = Duration(milliseconds: 300);

  /// The board jolts when a heart breaks, and the heart falls apart.
  static const rumble = Duration(milliseconds: 260);
  static const heartBreak = Duration(milliseconds: 420);

  /// A row of a quartet board opens or closes.
  static const squish = Duration(milliseconds: 250);

  /// A key goes down under the finger, and its letter pops up above it.
  static const keyPress = Duration(milliseconds: 100);
  static const keyPopup = Duration(milliseconds: 100);

  /// A dragged choice (the mode wheel, a swiper, a stepper, a slider, the
  /// calendar) runs on to where it lands when the finger lifts.
  static const settle = Duration(milliseconds: 180);

  /// A list scrolls to what was asked for.
  static const scroll = Duration(milliseconds: 200);

  /// A sheet or a page comes in, and goes out.
  static const sheet = Duration(milliseconds: 240);
  static const sheetOut = Duration(milliseconds: 200);

  /// A popup fades in over its scrim.
  static const dialog = Duration(milliseconds: 150);

  /// The end panel rises over the boards.
  static const panel = Duration(milliseconds: 240);

  /// What comes in slows into place; what leaves speeds away.
  static const enter = Curves.easeOutCubic;
  static const leave = Curves.easeIn;
}

/// Pops [child] (a tile) a little as its [letter] is typed: up to
/// [Motion.popScale] and back in [Motion.pop]. Only a letter that comes to an
/// empty tile pops; nothing waits for it, and the next letter can be typed
/// while it runs.
class LetterPop extends StatefulWidget {
  const LetterPop({super.key, required this.letter, required this.child});

  /// The letter on the tile, empty with none.
  final String letter;
  final Widget child;

  @override
  State<LetterPop> createState() => _LetterPopState();
}

class _LetterPopState extends State<LetterPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Motion.pop,
  );

  @override
  void didUpdateWidget(LetterPop old) {
    super.didUpdateWidget(old);
    if (old.letter.isEmpty && widget.letter.isNotEmpty) {
      if (Motion.off(context)) {
        _c.value = 0;
      } else {
        _c.forward(from: 0);
      }
    } else if (widget.letter.isEmpty && _c.isAnimating) {
      _c.value = 0;
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      final t = _c.value;
      // up to the top at the middle, and back
      final k = t == 0 || t == 1 ? 0.0 : 1 - (2 * t - 1).abs();
      return Transform.scale(
        scale: 1 + (Motion.popScale - 1) * k,
        child: child,
      );
    },
  );
}

/// A page that slides in over another: a [MaterialPageRoute] in the app's own
/// time ([Motion.sheet] in, [Motion.sheetOut] out), and at once when nothing
/// is to move.
class AppPageRoute<T> extends MaterialPageRoute<T> {
  AppPageRoute({required super.builder, super.settings});

  @override
  Duration get transitionDuration => routeTime(this, Motion.sheet);

  @override
  Duration get reverseTransitionDuration => routeTime(this, Motion.sheetOut);
}

/// How long [route] takes to come in or go out: [time], or nothing when
/// nothing is to move (see [Motion.off]).
Duration routeTime(Route<dynamic> route, Duration time) {
  if (Flips.instant) return Duration.zero;
  final context = route.navigator?.context;
  if (context != null && MediaQuery.disableAnimationsOf(context)) {
    return Duration.zero;
  }
  return time;
}

/// How a bottom sheet comes in and goes out: pass it as the
/// `sheetAnimationStyle` of `showModalBottomSheet`.
AnimationStyle sheetMotion(BuildContext context) => Motion.off(context)
    ? AnimationStyle.noAnimation
    : const AnimationStyle(
        duration: Motion.sheet,
        reverseDuration: Motion.sheetOut,
      );
