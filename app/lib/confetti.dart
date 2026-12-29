import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'motion.dart';
import 'ui.dart' show yellowOf;

/// One piece of confetti: where it starts, how it flies and what it looks like.
typedef _Piece = ({
  double wait,
  Offset from,
  Offset speed,
  double width,
  double height,
  double angle,
  double spin,
  Color colour,
});

/// Confetti over the whole screen, in the colours of the tiles. It is drawn on
/// a layer that takes no touches and removes itself when the last piece has
/// faded, so nothing waits for it. With nothing to move (see [Motion.off])
/// there is none.
class Confetti {
  const Confetti._();

  /// Confetti falling from the top: a game won.
  static void rain(BuildContext context) => _show(context, 110, null);

  /// A small burst from [at], in global coordinates: a board solved, or an
  /// achievement.
  static void burst(BuildContext context, Offset at, {int pieces = 26}) =>
      _show(context, pieces, at);

  static void _show(BuildContext context, int pieces, Offset? at) {
    try {
      if (!context.mounted || Motion.off(context)) return;
      final overlay = Overlay.maybeOf(context, rootOverlay: true);
      if (overlay == null) return;
      final c = Theme.of(context).colorScheme;
      final colours = [c.secondary, yellowOf(c), c.primary, c.onSurface];
      // (mostly the tiles' green and yellow)
      final mix = [...colours, c.secondary, yellowOf(c)];
      final width = MediaQuery.sizeOf(context).width;
      final box = overlay.context.findRenderObject();
      final from = at == null || box is! RenderBox ? at : box.globalToLocal(at);
      final rng = Random();
      double r() => rng.nextDouble();
      final list = <_Piece>[
        for (var i = 0; i < pieces; i++)
          () {
            final a = r() * pi * 2, v = 70 + r() * 190;
            return (
              wait: from == null ? r() * .26 : 0.0,
              from: from ?? Offset(r() * width, -12 - r() * 40),
              speed: from == null
                  ? Offset((r() - .5) * 110, 220 + r() * 330)
                  : Offset(cos(a) * v, sin(a) * v - 90),
              width: 5 + r() * 5,
              height: 3 + r() * 4,
              angle: r() * 6,
              spin: (r() - .5) * 16,
              colour: mix[i % mix.length],
            );
          }(),
      ];
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _ConfettiLayer(
          key: ValueKey(from == null ? 'confetti-rain' : 'confetti-burst'),
          pieces: list,
          life: from == null ? 1.5 : .7,
          gravity: from == null ? 260 : 520,
          onDone: () {
            try {
              entry.remove();
              entry.dispose();
            } catch (e) {
              appLog.w('confetti', 'not removed: ${e.runtimeType}');
            }
          },
        ),
      );
      overlay.insert(entry);
    } catch (e) {
      appLog.w('confetti', 'not shown: ${e.runtimeType}');
    }
  }
}

class _ConfettiLayer extends StatefulWidget {
  const _ConfettiLayer({
    super.key,
    required this.pieces,
    required this.life,
    required this.gravity,
    required this.onDone,
  });
  final List<_Piece> pieces;

  /// How long a piece flies, in seconds.
  final double life;
  final double gravity;
  final VoidCallback onDone;

  @override
  State<_ConfettiLayer> createState() => _ConfettiLayerState();
}

class _ConfettiLayerState extends State<_ConfettiLayer>
    with SingleTickerProviderStateMixin {
  late final double _seconds =
      widget.life + widget.pieces.fold(0.0, (m, p) => max(m, p.wait));

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (_seconds * 1000).ceil()),
  );

  @override
  void initState() {
    super.initState();
    _c.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Positioned.fill(
    child: IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ConfettiPainter(
            _c,
            _seconds,
            widget.pieces,
            widget.life,
            widget.gravity,
          ),
        ),
      ),
    ),
  );
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.at, this.seconds, this.pieces, this.life, this.gravity)
    : super(repaint: at);
  final Animation<double> at;
  final double seconds;
  final List<_Piece> pieces;
  final double life;
  final double gravity;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint();
    for (final p in pieces) {
      final s = at.value * seconds - p.wait;
      if (s < 0 || s >= life) continue;
      final k = s / life;
      paint.color = p.colour.withValues(alpha: k > .75 ? (1 - k) * 4 : 1);
      canvas.save();
      canvas.translate(
        p.from.dx + p.speed.dx * s,
        p.from.dy + p.speed.dy * s + gravity * s * s / 2,
      );
      canvas.rotate(p.angle + p.spin * s);
      // it flutters: its height comes and goes
      final h = p.height * cos(s * 7 + p.angle).abs() + 1;
      canvas.drawRect(
        Rect.fromLTWH(-p.width / 2, -p.height / 2, p.width, h),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.pieces != pieces;
}
