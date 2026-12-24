import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'geography.dart';
import 'l10n/tr.dart';
import 'ui.dart';

/// The slot of a themed row's info dot on each side of its tiles, and that
/// slot with the 16 dp page edge after it: the dot's touch area, 48 wide.
const placeSlot = 32.0;
const placeArea = placeSlot + 16;

/// The small round "i" to the right of a guess of the themed wordle: it opens
/// what the place is.
///
/// With [slot] it is the game's dot: a 24 dp dot in full ink, centred in the
/// first [slot] dp of the space its parent gives it, and that whole space (the
/// slot, the page edge after it and the row's pitch) is the touch area; the
/// dot sits [below] above the foot of that space, on its row's tiles. Without
/// it, the 20 dp dim dot that is its own touch area.
class PlaceDot extends StatefulWidget {
  const PlaceDot(
    this.place, {
    super.key,
    this.slot,
    this.below = 0,
    this.small = false,
  });
  final Place place;
  final double? slot;
  final double below;

  /// Beside a squished row: as low as the strip.
  final bool small;

  @override
  State<PlaceDot> createState() => _PlaceDotState();
}

class _PlaceDotState extends State<PlaceDot> {
  Offset? _down;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final slot = widget.slot;
    final big = slot != null;
    final dotSize = widget.small
        ? MarkTile.squishedHeight
        : (big ? 24.0 : 20.0);
    final dot = Container(
      width: dotSize,
      height: dotSize,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: c.surfaceContainerHighest,
      ),
      child: Text(
        'i',
        style: TextStyle(
          fontSize: big && !widget.small ? 14 : captionSize,
          height: 1,
          fontStyle: FontStyle.italic,
          fontWeight: FontWeight.bold,
          color: big ? c.onSurface : dim,
        ),
      ),
    );
    return Semantics(
      button: true,
      label: tr.gameAboutPlace(widget.place.name),
      // a Listener, not a tap recognizer: the dot sits inside the area where a
      // double tap locks the greens, and a recognizer there would wait out the
      // double tap's time before it fired
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _down = e.position,
        onPointerUp: (e) {
          final d = _down;
          _down = null;
          if (d != null && (e.position - d).distance <= kTouchSlop) {
            showPlaceInfo(context, widget.place);
          }
        },
        onPointerCancel: (_) => _down = null,
        child: !big
            ? dot
            : SizedBox.expand(
                child: Padding(
                  padding: EdgeInsets.only(bottom: widget.below),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(
                      width: slot,
                      child: Center(child: dot),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}

/// What a place is: its kind and country, and a link to its page on Wikipedia.
void showPlaceInfo(BuildContext context, Place place) {
  final c = Theme.of(context).colorScheme;
  showHairlineDialog<void>(
    context,
    title: place.name.toLowerCase(),
    children: [
      Text(
        [place.kind, if (place.country.isNotEmpty) place.country].join(' · '),
        key: const ValueKey('place-kind'),
        style: TextStyle(fontSize: 13, color: c.primary),
      ),
      const SizedBox(height: 8),
      Text(
        tr.gamePlaceNameNote,
        style: TextStyle(
          fontSize: captionSize,
          color: c.onSurface.withValues(alpha: dimAlpha),
        ),
      ),
      const SizedBox(height: 12),
      Align(
        alignment: Alignment.centerLeft,
        child: InkWell(
          key: const ValueKey('place-link'),
          onTap: () => launchUrl(place.link),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Text(
              tr.gameReadAbout(place.name.toLowerCase()),
              style: TextStyle(
                fontSize: captionSize,
                color: c.primary,
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ),
    ],
  );
}
