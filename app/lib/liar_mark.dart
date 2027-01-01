import 'package:flutter/material.dart';

import 'logic.dart';
import 'main.dart';
import 'tiles/look.dart';
import 'ui.dart';

/// Marks the tile [child] as the lie of its row: a dashed edge round it, and in
/// its corner a chip of the colour it showed ([said]), so the colour it has
/// been given is never taken for the row's own. With no [said] it is the plain
/// tile, in the same place of the tree, so a tile keeps its flip. A lie the
/// player [caught] has a solid edge in the accent colour, shown at the end.
class LiarMark extends StatelessWidget {
  const LiarMark({
    super.key,
    required this.said,
    required this.size,
    required this.child,
    this.caught = false,
  });
  final Mark? said;
  final bool caught;

  /// The width of the tile.
  final double size;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final said = this.said;
    final chip = (size * .3).clamp(9.0, 17.0);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        LieScope(caught: said == null ? null : caught, child: child),
        if (said != null) ...[
          Positioned.fill(
            left: -3,
            top: -3,
            right: -3,
            bottom: -3,
            child: IgnorePointer(
              // (a tile of a design draws the edge itself, along its own
              // outline: see LieScope)
              child: ValueListenableBuilder(
                valueListenable: appState.tileLookChanges,
                builder: (context, _, _) => !tileLook.bare
                    ? const SizedBox()
                    : CustomPaint(
                        key: ValueKey(caught ? 'lie-edge-caught' : 'lie-edge'),
                        painter: _Edge(
                          caught ? c.primary : c.onSurface,
                          (size < 30 ? radiusInner : radiusElement) + 3,
                          solid: caught,
                        ),
                      ),
              ),
            ),
          ),
          Positioned(
            top: -4,
            right: -4,
            child: IgnorePointer(
              child: Container(
                key: ValueKey('lie-chip-${said.name}'),
                width: chip,
                height: chip,
                decoration: BoxDecoration(
                  color: markColors(c, said).$1,
                  border: Border.all(color: c.surface, width: 1.5),
                  borderRadius: BorderRadius.circular(chip * .3),
                ),
                child: TileMark.onPart(c, said) == null
                    ? null
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: TileMark.onPart(c, said),
                      ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _Edge extends CustomPainter {
  const _Edge(this.color, this.radius, {required this.solid});
  final Color color;
  final double radius;
  final bool solid;

  @override
  void paint(Canvas canvas, Size size) {
    final edge = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(.75),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = solid ? 2 : 1.5
      ..color = color;
    if (solid) {
      canvas.drawPath(edge, paint);
      return;
    }
    for (final m in edge.computeMetrics()) {
      // whole dashes all the way round
      final n = (m.length / 7).round().clamp(4, 200);
      final step = m.length / n;
      for (var i = 0; i < n; i++) {
        canvas.drawPath(m.extractPath(i * step, (i + .57) * step), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Edge old) =>
      old.color != color || old.radius != radius || old.solid != solid;
}
