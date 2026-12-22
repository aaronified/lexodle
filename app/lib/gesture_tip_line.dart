import 'package:flutter/material.dart';

import 'app_log.dart';
import 'gesture_tips.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'ui.dart';

/// The one tip under the tries left of a game (issue #281): a gesture not used
/// of late, of the ones [available] now, in the accent, with "got it" to put it
/// away. Nothing when no tip is due (see gesture_tips.dart).
class GestureTipLine extends StatefulWidget {
  const GestureTipLine({
    super.key,
    required this.available,
    this.blind = false,
  });
  final Set<Gesture> available;
  final bool blind;

  @override
  State<GestureTipLine> createState() => _GestureTipLineState();
}

class _GestureTipLineState extends State<GestureTipLine> {
  @override
  Widget build(BuildContext context) {
    try {
      final c = Theme.of(context).colorScheme;
      final g = appState.gestureTip(widget.available);
      if (g == null) return const SizedBox.shrink();
      return Row(
        key: const ValueKey('gesture-tip'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              tipText(g, blind: widget.blind),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: c.primary),
            ),
          ),
          Semantics(
            button: true,
            label: tr.gameHideTip,
            excludeSemantics: true,
            child: GestureDetector(
              key: const ValueKey('gesture-tip-dismiss'),
              behavior: HitTestBehavior.opaque,
              onTap: () {
                appState.gestureTipDismissed(g);
                if (mounted) setState(() {});
              },
              // the padding widens the target; the 6 above the words is the
              // gap under the tries left
              child: Padding(
                padding: const EdgeInsets.all(6),
                child: Text(
                  tr.gameGotIt,
                  style: TextStyle(
                    fontSize: 13,
                    color: c.onSurface.withValues(alpha: dimAlpha),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    } catch (e) {
      appLog.w('tips', 'could not show the tip: ${e.runtimeType}');
      return const SizedBox.shrink();
    }
  }
}
