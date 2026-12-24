import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import 'app_log.dart';
import 'motion.dart';

/// Keeps the row being typed in view, above whatever floats over the foot of
/// the boards (the tries left, the tips, the hints and the timer), and above
/// the hint tray.
class RowFollower {
  RowFollower(this.scroll);

  final ScrollController scroll;
  Object? _at;

  /// Call it as the boards are laid out, with [at] everything that moves the
  /// rows or the room for them (the guesses, the letters typed, the heights):
  /// when [at] differs from the last call, the view scrolls after this frame
  /// just enough for the [rows] to show above the [cover] px at its foot.
  /// Where they do not all fit (a quartet with full rows), the view stays put
  /// while any of them shows whole, and else moves to the nearest one: from the
  /// top, it never leaves the upper boards for the lower ones by itself. A player who scrolls
  /// by hand is left alone until something changes.
  void follow(
    Object at, {
    required Iterable<GlobalKey?> Function() rows,
    required double cover,
    required bool animate,
  }) {
    if (at == _at) return;
    _at = at;
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _show(rows, cover, animate),
    );
  }

  void _show(Iterable<GlobalKey?> Function() rows, double cover, bool animate) {
    try {
      if (!scroll.hasClients) return;
      final position = scroll.position;
      final now = position.pixels;
      var lowest = double.negativeInfinity;
      var highest = double.infinity;
      // the smallest scroll that shows one of the rows
      double? nearest;
      for (final key in rows()) {
        final box = key?.currentContext?.findRenderObject();
        if (box == null || !box.attached) continue;
        final view = RenderAbstractViewport.maybeOf(box);
        if (view == null) continue;
        // (a few px clear of what floats, as the page has under its last row)
        final least = view.getOffsetToReveal(box, 1).offset + cover + 8;
        final most = view.getOffsetToReveal(box, 0).offset;
        lowest = max(lowest, least);
        highest = min(highest, most);
        final step = max(min(now, most), least) - now;
        if (nearest == null || step.abs() < nearest.abs()) nearest = step;
      }
      if (nearest == null) return;
      final to = (lowest <= highest
              ? max(min(now, highest), lowest)
              : now + nearest)
          .clamp(position.minScrollExtent, position.maxScrollExtent);
      if ((to - position.pixels).abs() < .5) return;
      if (animate) {
        position.animateTo(to, duration: Motion.scroll, curve: Motion.enter);
      } else {
        position.jumpTo(to);
      }
    } catch (e) {
      appLog.w('board', 'could not follow the row: ${e.runtimeType}');
    }
  }
}
