import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'app_log.dart';
import 'tonal.dart';

/// A vertical scroller with a shadow on each edge that has more beyond it.
/// [AppScrollBehavior] puts one round every vertical scroller of the app.
class ScrollShadows extends StatefulWidget {
  const ScrollShadows({
    super.key,
    required this.direction,
    required this.child,
  });

  final AxisDirection direction;
  final Widget child;

  /// How tall each shadow is.
  static const height = 14.0;

  @override
  State<ScrollShadows> createState() => _ScrollShadowsState();
}

class _ScrollShadowsState extends State<ScrollShadows> {
  bool _top = false;
  bool _bottom = false;

  /// Takes the metrics of this scroller (not of one inside it, depth 0 only).
  bool _take(ScrollMetrics m, int depth) {
    if (depth != 0) return false;
    try {
      final reversed = widget.direction == AxisDirection.up;
      final top = (reversed ? m.extentAfter : m.extentBefore) > .5;
      final bottom = (reversed ? m.extentBefore : m.extentAfter) > .5;
      if (top == _top && bottom == _bottom) return false;
      void apply() {
        if (!mounted) return;
        setState(() {
          _top = top;
          _bottom = bottom;
        });
      }

      // a notification sent during layout cannot rebuild in that frame
      if (SchedulerBinding.instance.schedulerPhase ==
          SchedulerPhase.persistentCallbacks) {
        SchedulerBinding.instance.addPostFrameCallback((_) => apply());
      } else {
        apply();
      }
    } catch (e) {
      appLog.w('scroll', 'shadows failed ${e.runtimeType}');
    }
    return false;
  }

  Widget _shadow(String key, Color color, {required bool top}) => Positioned(
    left: 0,
    right: 0,
    top: top ? 0 : null,
    bottom: top ? null : 0,
    height: ScrollShadows.height,
    child: IgnorePointer(
      child: DecoratedBox(
        key: ValueKey(key),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    // nothing darkens pure black: there the edge is lifted instead
    final color = c.surface.computeLuminance() == 0
        ? tonesOf(context).s3
        : c.shadow.withValues(
            alpha: c.brightness == Brightness.dark ? .55 : .16,
          );
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (n) => _take(n.metrics, n.depth),
      child: NotificationListener<ScrollUpdateNotification>(
        onNotification: (n) => _take(n.metrics, n.depth),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            widget.child,
            if (_top) _shadow('scroll-shadow-top', color, top: true),
            if (_bottom) _shadow('scroll-shadow-bottom', color, top: false),
          ],
        ),
      ),
    );
  }
}
