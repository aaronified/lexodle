import 'package:flutter/material.dart';

import 'logic.dart';
import 'ui.dart';

/// Marks the tile [child] as the lie of its row: a dashed edge round it, and in
/// its corner a chip of the colour it showed ([said]), so the colour it has
/// been given is never taken for the row's own. With no [said] it is the plain
/// tile, in the same place of the tree, so a tile keeps its flip.
class LiarMark extends StatelessWidget {
  const LiarMark({
    super.key,
    required this.said,
    required this.size,
    required this.child,
  });
  final Mark? said;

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
        child,
        if (said != null) ...[
          Positioned.fill(
            left: -3,
            top: -3,
            right: -3,
            bottom: -3,
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('lie-edge'),
                painter: _DashedEdge(
                  c.onSurface,
                  (size < 30 ? radiusInner : radiusElement) + 3,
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

class _DashedEdge extends CustomPainter {
  const _DashedEdge(this.color, this.radius);
  final Color color;
  final double radius;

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
      ..strokeWidth = 1.5
      ..color = color;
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
  bool shouldRepaint(_DashedEdge old) =>
      old.color != color || old.radius != radius;
}
