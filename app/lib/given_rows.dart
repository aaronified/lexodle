import 'package:flutter/material.dart';

import 'tonal.dart';
import 'ui.dart';

/// The rows a game opens with (see rescue.dart), told from the player's own by
/// the panel they stand on. The tiles are the board's: whatever the style, the
/// texture or the size, and squished or not, they look as any other row does, so
/// their colours read the same.
///
/// [child] is the rows, each with the board's gap under it.
class GivenRows extends StatelessWidget {
  const GivenRows({super.key, required this.child, this.edge = 5});
  final Widget child;

  /// How far the panel reaches past the tiles at the top and the sides. It is
  /// drawn outside them, so the tiles keep the size of the rows below.
  final double edge;

  @override
  Widget build(BuildContext context) {
    final tones = tonesOf(context);
    return Padding(
      padding: EdgeInsets.only(bottom: edge),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned(
            left: -edge,
            right: -edge,
            top: -edge,
            bottom: 0,
            child: DecoratedBox(
              key: const ValueKey('given-panel'),
              decoration: BoxDecoration(
                // (on a dark page s2 is the grey of a tile, which would be lost
                // in it)
                color: Theme.of(context).brightness == Brightness.dark
                    ? tones.s1
                    : tones.s2,
                borderRadius: BorderRadius.circular(radiusElement),
              ),
            ),
          ),
          child,
        ],
      ),
    );
  }
}
