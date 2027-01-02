import 'dart:math';

/// A flick up to [_hard] (logical pixels a second) carries one item, up to
/// [_harder] two, and beyond that three: a swiper stays easy to aim.
const _hard = 2500.0;
const _harder = 5000.0;

/// The longest a glide over several items takes.
const _longest = 1200;

/// How many items a flick at [velocity] carries, never more than [most].
int flickSteps(double velocity, int most) {
  final v = velocity.abs();
  if (most <= 1) return max(0, most);
  final steps = !v.isFinite || v <= _hard ? 1 : (v <= _harder ? 2 : 3);
  return min(most, steps);
}

/// How long to glide [distance] pixels along `Curves.easeOutCubic` from a
/// release at [velocity], so it leaves the finger at the finger's speed (the
/// curve starts at three times its average); never under [least].
Duration glideTime(double distance, double velocity, Duration least) {
  final v = velocity.abs();
  if (v < 1 || !v.isFinite) return least;
  final ms = (3000 * distance.abs() / v).round();
  return Duration(milliseconds: ms.clamp(least.inMilliseconds, _longest));
}
