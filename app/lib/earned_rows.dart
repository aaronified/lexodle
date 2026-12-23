import 'package:flutter/material.dart';

import 'lex.dart' show lexValue;
import 'lex_widgets.dart' show LexChip;
import 'main.dart' show appState;
import 'store.dart';
import 'ui.dart';
import 'l10n/tr.dart';

/// The achievements a game or a piece of learning has just earned, one row each:
/// the icon, what it is called and what it asked. [chips] is the lex to show on
/// the right of a row, by achievement id (a past chip, for a game opened again).
class EarnedRows extends StatelessWidget {
  const EarnedRows(this.earned, {super.key, this.chips});
  final List<Achievement> earned;
  final Map<String, int>? chips;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('earned-rows'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final a in earned)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                TablerIcon(a.icon, size: 30, color: c.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${a.title}  —  ${a.description}',
                    style: TextStyle(color: c.primary, fontSize: 13),
                  ),
                ),
                if (chips?[a.id] case final n?) ...[
                  const SizedBox(width: 8),
                  LexChip(n, plus: true, past: true),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

/// What a game from the history earned, under its own heading; nothing when it
/// earned nothing (or is from before that was kept). With lex unlocked and no
/// hint used, each row shows the lex it paid ([paid]), or the lex it would have
/// paid, as a past chip; not for those in [full] (their balance was full).
class EarnedInGame extends StatelessWidget {
  const EarnedInGame(
    this.earned, {
    super.key,
    this.paid = const {},
    this.full = const {},
    this.hinted = false,
  });
  final List<Achievement> earned;
  final Map<String, int> paid;
  final Set<String> full;
  final bool hinted;

  @override
  Widget build(BuildContext context) {
    if (earned.isEmpty) return const SizedBox.shrink();
    Map<String, int>? chips;
    if (appState.lexUnlocked && !hinted) {
      chips = {
        for (final a in earned)
          if (!full.contains(a.id))
            a.id: (paid[a.id] ?? 0) > 0 ? paid[a.id]! : lexValue(a),
      };
    }
    return Padding(
      key: const ValueKey('earned-in-game'),
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Caption(tr.homeEarnedCount(earned.length)),
          const SizedBox(height: 8),
          EarnedRows(earned, chips: chips),
        ],
      ),
    );
  }
}

/// The medals of a game on its row of the history: an icon for each of the first
/// few, and how many more.
class EarnedStrip extends StatelessWidget {
  const EarnedStrip(this.earned, {super.key, this.shown = 4});
  final List<Achievement> earned;
  final int shown;

  @override
  Widget build(BuildContext context) {
    if (earned.isEmpty) return const SizedBox.shrink();
    final c = Theme.of(context).colorScheme;
    return Row(
      key: const ValueKey('earned-strip'),
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final a in earned.take(shown))
          Padding(
            padding: const EdgeInsets.only(right: 3),
            child: TablerIcon(a.icon, size: 14, color: c.primary),
          ),
        if (earned.length > shown)
          Text(
            '+${earned.length - shown}',
            style: TextStyle(fontSize: captionSize, color: c.primary),
          ),
      ],
    );
  }
}
