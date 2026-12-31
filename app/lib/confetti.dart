import 'dart:math';

import 'package:confetti/confetti.dart';
import 'package:flutter/material.dart';

import 'app_log.dart';
import 'motion.dart';
import 'ui.dart' show yellowOf;

/// A weight of paper: how hard it is pulled down, how much the air holds it,
/// how hard it is thrown and how big it is cut. The package gives each piece a
/// mass of its own, but the speed it ends up falling at depends only on pull
/// and drag (about 60 * sqrt(pull / drag) px a second), so it is these that
/// make one piece float and another drop.
typedef _Paper = ({
  double pull,
  double drag,
  double minForce,
  double maxForce,
  Size minSize,
  Size maxSize,
});

// (sqrt(drag * maxForce) stays near 1: above that the package's lightest
// pieces overshoot and shoot off)
const _Paper _light = (
  pull: .45,
  drag: .1,
  minForce: 4,
  maxForce: 15,
  minSize: Size(6, 5),
  maxSize: Size(11, 9),
);
const _Paper _middle = (
  pull: .8,
  drag: .055,
  minForce: 8,
  maxForce: 27,
  minSize: Size(8, 6),
  maxSize: Size(15, 11),
);
const _Paper _heavy = (
  pull: 1.4,
  drag: .032,
  minForce: 14,
  maxForce: 44,
  minSize: Size(10, 8),
  maxSize: Size(17, 13),
);
const _papers = [_light, _middle, _heavy];

/// One handful thrown from [at]: [aim] is the angle (0 is right, -pi/2 up), or
/// null for every way.
typedef _Handful = ({
  Offset at,
  double? aim,
  _Paper paper,
  int pieces,
  double force,
});

/// Confetti over the whole screen, in the colours of the tiles, thrown by the
/// confetti package. It is drawn on a layer that takes no touches and removes
/// itself once it has faded, so nothing waits for it. With nothing to move
/// (see [Motion.off]) there is none.
class Confetti {
  const Confetti._();

  /// How long each stays on the screen.
  static const rainLife = Duration(milliseconds: 4800);
  static const burstLife = Duration(milliseconds: 1600);

  /// Two cannons at the sides and a puff above: a game won.
  static void rain(BuildContext context) => _show(context, 150, null);

  /// A small burst from [at], in global coordinates: a board solved, or an
  /// achievement.
  static void burst(BuildContext context, Offset at, {int pieces = 30}) =>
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
      final box = overlay.context.findRenderObject();
      // (the window, not the column the page is in)
      final size = box is RenderBox && box.hasSize
          ? box.size
          : MediaQuery.sizeOf(context);
      final from = at == null || box is! RenderBox ? at : box.globalToLocal(at);
      // the package moves its pieces by the frame: this keeps a fast screen
      // throwing them as far as a 60 Hz one does
      final rate = (View.of(context).display.refreshRate / 60).clamp(1.0, 2.0);
      final handfuls = from == null
          ? _cannons(size, pieces)
          : [
              for (final paper in _papers)
                (
                  at: from,
                  aim: null,
                  paper: paper,
                  pieces: max(1, pieces ~/ _papers.length),
                  force: .35,
                ),
            ];
      late final OverlayEntry entry;
      entry = OverlayEntry(
        builder: (_) => _ConfettiLayer(
          key: ValueKey(from == null ? 'confetti-rain' : 'confetti-burst'),
          handfuls: handfuls,
          colours: mix,
          rate: rate,
          life: from == null ? rainLife : burstLife,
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

  /// The win: from each side, low down, a fan of handfuls thrown up and
  /// inwards, each at its own angle and weight (one handful of the package's
  /// goes one way only), and light paper puffed out near the top.
  static List<_Handful> _cannons(Size size, int pieces) {
    final rng = Random();
    double spread(double by) => (rng.nextDouble() - .5) * by;
    const fan = 6;
    final puff = pieces ~/ 5;
    final each = (pieces - puff) ~/ (fan * 2);
    return [
      for (final left in [true, false])
        for (var i = 0; i < fan; i++)
          (
            at: Offset(
              left ? -4 : size.width + 4,
              size.height * (.62 + spread(.16)),
            ),
            // from nearly straight up to well across
            aim: () {
              final up = -1.45 + i * .15 + spread(.2);
              return left ? up : -pi - up;
            }(),
            paper: _papers[(i + (left ? 0 : 1)) % _papers.length],
            pieces: each,
            force: 1.0,
          ),
      for (final paper in [_light, _middle])
        (
          at: Offset(size.width * (.5 + spread(.3)), size.height * .24),
          aim: null,
          paper: paper,
          pieces: puff ~/ 2,
          force: .7,
        ),
    ];
  }
}

/// A scrap of paper of [size], cut as a square-cornered piece, a thin strip, a
/// disc or a triangle, around its middle (so it tumbles about itself).
Path _scrap(Size size, Random rng) {
  final w = size.width, h = size.height;
  final middle = Rect.fromCenter(center: Offset.zero, width: w, height: h);
  return switch (rng.nextInt(6)) {
    0 => Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: h / 2)),
    1 =>
      Path()
        ..moveTo(0, -h / 2)
        ..lineTo(w / 2, h / 2)
        ..lineTo(-w / 2, h / 2)
        ..close(),
    2 => Path()..addRect(Rect.fromLTWH(-w * .7, -h / 6, w * 1.4, h / 3)),
    _ => Path()..addRect(middle),
  };
}

class _ConfettiLayer extends StatefulWidget {
  const _ConfettiLayer({
    super.key,
    required this.handfuls,
    required this.colours,
    required this.rate,
    required this.life,
    required this.onDone,
  });
  final List<_Handful> handfuls;
  final List<Color> colours;

  /// The screen's frames a second, over 60.
  final double rate;
  final Duration life;
  final VoidCallback onDone;

  @override
  State<_ConfettiLayer> createState() => _ConfettiLayerState();
}

class _ConfettiLayerState extends State<_ConfettiLayer>
    with SingleTickerProviderStateMixin {
  // the package only lets go of a piece once it is off the screen, so how long
  // the confetti lasts is kept here
  late final AnimationController _life = AnimationController(
    vsync: this,
    duration: widget.life,
  );

  late final Animation<double> _fade = _life.drive(
    TweenSequence([
      TweenSequenceItem(tween: ConstantTween(1.0), weight: 75),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 25),
    ]),
  );

  late final List<ConfettiController> _throws = [
    for (final _ in widget.handfuls)
      ConfettiController(duration: widget.life)..play(),
  ];

  @override
  void initState() {
    super.initState();
    _life.forward().whenComplete(() {
      if (mounted) widget.onDone();
    });
  }

  @override
  void dispose() {
    try {
      _life.dispose();
      for (final t in _throws) {
        t.dispose();
      }
    } catch (e) {
      appLog.w('confetti', 'not disposed: ${e.runtimeType}');
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final rng = Random();
    final k = widget.rate;
    return Positioned.fill(
      child: IgnorePointer(
        child: FadeTransition(
          opacity: _fade,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (final (i, h) in widget.handfuls.indexed)
                Positioned(
                  left: h.at.dx,
                  top: h.at.dy,
                  child: ConfettiWidget(
                    confettiController: _throws[i],
                    // thrown once, all together
                    emissionFrequency: 0,
                    numberOfParticles: h.pieces,
                    blastDirectionality: h.aim == null
                        ? BlastDirectionality.explosive
                        : BlastDirectionality.directional,
                    blastDirection: h.aim ?? 0,
                    minBlastForce: h.paper.minForce * h.force * k * k,
                    maxBlastForce: h.paper.maxForce * h.force * k * k,
                    // (the package reads 0..1 as a pull of 0.1..5)
                    gravity: (h.paper.pull * k - .1) / 4.9,
                    particleDrag: h.paper.drag * k,
                    minimumSize: h.paper.minSize,
                    maximumSize: h.paper.maxSize,
                    colors: widget.colours,
                    createParticlePath: (size) => _scrap(size, rng),
                    pauseEmissionOnLowFrameRate: false,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
