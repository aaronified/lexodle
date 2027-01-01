// The chip of a next guess, the same on every solver page.
import 'package:flutter/material.dart';

import 'ui.dart';

/// The box of a chip of a solver page: a hairline, and the chosen one marked.
BoxDecoration solverChipBox(ColorScheme c, bool selected) => BoxDecoration(
  color: selected ? c.surfaceContainerHighest : null,
  borderRadius: BorderRadius.circular(4),
  border: Border.all(
    color: selected ? c.onSurface : hairlineColor(c),
    width: selected ? 1 : hairlineWidth,
  ),
);

/// A next guess to pick: [word] as it is shown ([label], the word itself when
/// null) over a [note] on it. The words are laid out by [fit] in the [room]
/// of the chip, when given.
Widget solverChip(
  ColorScheme c, {
  required String word,
  String? label,
  required String note,
  required bool selected,
  required VoidCallback onTap,
  BoxConstraints room = const BoxConstraints(minWidth: 78),
  Widget Function(Widget words)? fit,
}) {
  final words = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label ?? word,
        style: const TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.5,
        ),
      ),
      Text(
        note,
        style: TextStyle(
          fontSize: captionSize,
          color: c.onSurface.withValues(alpha: dimAlpha),
        ),
      ),
    ],
  );
  return InkWell(
    key: ValueKey('alt-$word'),
    borderRadius: BorderRadius.circular(4),
    onTap: onTap,
    child: Container(
      constraints: room,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: solverChipBox(c, selected),
      child: fit == null ? words : fit(words),
    ),
  );
}
