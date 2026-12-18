// Android's own bars, drawn over a screen for the README's pictures: the status
// bar (the time, a notification dot, wifi, signal, battery) and the gesture
// handle. A widget test has neither, and a phone picture without them does not
// look like a phone. The shapes are the stock Android ones (a filled fan, a
// filled wedge, an upright battery), drawn here as paths so no icon font of the
// system's is needed and no maker's mark is copied. The time is in the app's
// own font, the only one the tests load.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// What the bars take from the screen, in logical pixels: a test sets the
/// view's padding to these so the app lays itself out between them, as it does
/// on a phone.
const systemBarTop = 36.0;
const systemBarBottom = 24.0;

/// Light ink, for a dark page: tone 90 of the app's olive grey (lib/tonal.dart).
const _light = Color(0xFFDDDDCF);

/// Dark ink, for the cream of the light theme: tone 15 of the olive grey.
const _dark = Color(0xFF18170E);

/// [child] with the bars over it. Taps go through to the app.
class SystemBars extends StatelessWidget {
  const SystemBars({
    super.key,
    required this.child,
    this.time = '9:30',
    this.dark = true,
  });

  final Widget child;
  final String time;

  /// Whether the page under the bars is dark (light ink) or light (dark ink).
  final bool dark;

  @override
  Widget build(BuildContext context) {
    final ink = dark ? _light : _dark;
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Stack(
        fit: StackFit.expand,
        children: [
          child,
          IgnorePointer(
            child: Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: systemBarTop,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(26, 6, 24, 0),
                  child: Row(
                    children: [
                      Text(
                        time,
                        style: TextStyle(
                          fontFamily: 'JetBrainsMono',
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: ink,
                          decoration: TextDecoration.none,
                        ),
                      ),
                      const SizedBox(width: 8),
                      // the dot Android shows for a notification waiting
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: ink,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const Spacer(),
                      CustomPaint(
                        size: const Size(52, 15),
                        painter: _StatusIcons(ink),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IgnorePointer(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Container(
                  width: 108,
                  height: 4,
                  decoration: BoxDecoration(
                    color: ink,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wifi, signal and battery, left to right, in a box 52 by 15.
class _StatusIcons extends CustomPainter {
  const _StatusIcons(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final ink = Paint()..color = color;
    final faint = Paint()..color = color.withValues(alpha: 0.35);
    final h = size.height;

    // wifi: a quarter fan standing on its point
    final r = h * 1.02;
    final fan = Path()
      ..moveTo(9, h)
      ..arcTo(
        Rect.fromCircle(center: Offset(9, h), radius: r),
        -math.pi * 3 / 4,
        math.pi / 2,
        false,
      )
      ..close();
    canvas.drawPath(fan, ink);

    // signal: a wedge rising to the right, most of it lit
    const sx = 22.0;
    final wedge = Path()
      ..moveTo(sx, h)
      ..lineTo(sx + h - 1, h)
      ..lineTo(sx + h - 1, 1)
      ..close();
    canvas.drawPath(wedge, faint);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(sx, 0, (h - 1) * 0.78, h));
    canvas.drawPath(wedge, ink);
    canvas.restore();

    // battery: upright, a cap on top, four fifths full
    const bx = 42.0, bw = 9.0;
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(bx, 2, bw, h - 2),
      const Radius.circular(1.6),
    );
    canvas.drawRect(Rect.fromLTWH(bx + 2.5, 0.5, bw - 5, 2), ink);
    canvas.drawRRect(body, faint);
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(bx, 2 + (h - 2) * 0.2, bw, h));
    canvas.drawRRect(body, ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StatusIcons old) => old.color != color;
}
