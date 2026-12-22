import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'ui.dart';
import 'l10n/tr.dart';

/// How long Alt is held before the list of shortcuts shows.
const shortcutsDelay = Duration(milliseconds: 100);

/// Every shortcut and gesture of the app, by heading: the keys or the gesture,
/// and what they do.
List<(String, List<(String, String)>)> get shortcutGroups => [
  (
    tr.helpKeysGame,
    [
      ('a–z · 0–9 · + − * /', tr.helpKeyType),
      ('x', tr.helpKeyTimes),
      (tr.helpKeySpace, tr.helpKeySpaceWhat),
      (tr.helpKeyEnter, tr.helpKeySubmit),
      (tr.helpKeyDelete, tr.helpKeyClear),
      (tr.helpKeyShiftBack, tr.helpKeyEraseRow),
      ('← →', tr.helpKeyMove),
      (tr.helpKeyShift, tr.helpKeyLock),
      (tr.helpKeyCtrl, tr.helpKeyColour),
    ],
  ),
  (
    tr.helpKeysLearn,
    [('1 – 4', tr.helpKeyChoose), (tr.helpKeyEnter, tr.helpKeyNext)],
  ),
  (
    tr.helpKeysEverywhere,
    [
      ('↑ ↓', tr.helpKeyScroll),
      ('← →', tr.helpKeyStep),
      (tr.helpKeyAlt, tr.helpKeyThisList),
    ],
  ),
  (
    tr.helpGestures,
    [
      (tr.helpGestureTap, tr.helpGestureTapWhat),
      (tr.helpGestureDrag, tr.helpGestureDragWhat),
      (tr.helpGestureDouble, tr.helpGestureDoubleWhat),
      (tr.helpGestureDoubleGuesses, tr.helpGestureDoubleGuessesWhat),
      (tr.helpGestureSwipe, tr.helpGestureSwipeWhat),
      (tr.helpGestureBlindLetter, tr.helpGestureBlindLetterWhat),
      (tr.helpGestureBlindCounts, tr.helpGestureBlindCountsWhat),
      (tr.helpGestureMode, tr.helpGestureModeWhat),
      (tr.helpGesturePanel, tr.helpGesturePanelWhat),
    ],
  ),
];

/// Holds [child] (the whole app) and, while Alt is held (after
/// [shortcutsDelay]), draws over it a frosted pane listing the keyboard
/// shortcuts and the gestures. It takes no key and no touch: everything under it
/// goes on working.
class ShortcutsOverlay extends StatefulWidget {
  const ShortcutsOverlay({super.key, required this.child});
  final Widget child;

  @override
  State<ShortcutsOverlay> createState() => _ShortcutsOverlayState();
}

class _ShortcutsOverlayState extends State<ShortcutsOverlay> {
  Timer? _timer;
  bool _shown = false;

  static bool _isAlt(KeyEvent e) =>
      e.logicalKey == LogicalKeyboardKey.altLeft ||
      e.logicalKey == LogicalKeyboardKey.altRight;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _timer?.cancel();
    super.dispose();
  }

  bool _onKey(KeyEvent e) {
    if (!_isAlt(e)) return false;
    if (e is KeyDownEvent) {
      _timer ??= Timer(shortcutsDelay, () {
        _timer = null;
        if (mounted && HardwareKeyboard.instance.isAltPressed) {
          setState(() => _shown = true);
        }
      });
    } else if (e is KeyUpEvent) {
      _timer?.cancel();
      _timer = null;
      // the other Alt key may still be down
      if (_shown && !HardwareKeyboard.instance.isAltPressed) {
        setState(() => _shown = false);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_shown) const Positioned.fill(child: IgnorePointer(child: _Pane())),
    ],
  );
}

class _Pane extends StatelessWidget {
  const _Pane();

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
      child: Container(
        key: const ValueKey('shortcuts-pane'),
        color: c.surface.withValues(alpha: .55),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(16),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Material(
            type: MaterialType.transparency,
            child: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final (heading, rows) in shortcutGroups) ...[
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 6),
                      child: Text(
                        heading,
                        style: TextStyle(
                          fontSize: captionSize,
                          letterSpacing: 1.5,
                          color: c.primary,
                        ),
                      ),
                    ),
                    for (final (keys, what) in rows)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 210,
                              child: Text(
                                keys,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                            Expanded(
                              child: Text(
                                what,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
