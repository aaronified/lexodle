import 'package:flutter/material.dart';

import 'app_log.dart';
import 'l10n/tr.dart';
import 'main.dart';
import 'ui.dart';

/// The line of praise under an end panel's header (#471). [used] guesses of
/// [tries] ([tries] null: no limit). [promise]: the lost game was today's
/// daily word, so a new one comes tomorrow ([words]: the daily has several).
///
/// The lines that name the count ("two tries.") are true of a game of six
/// tries, or one with no limit. Any other limit takes the same step by the
/// share of the tries used, in words that name no count.
String praiseLine({
  required bool won,
  required int used,
  required int? tries,
  bool promise = false,
  bool words = false,
}) {
  if (!won) {
    if (!promise) return tr.endPraiseLost;
    return words ? tr.endPraiseLostWords : tr.endPraiseLostWord;
  }
  if (used <= 1) return tr.endPraiseOne;
  if (tries == null || tries == 6) {
    return switch (used) {
      2 => tr.endPraiseTwo,
      3 => tr.endPraiseThree,
      4 => tr.endPraiseFour,
      5 => tr.endPraiseFive,
      // the sixth of six is the last; with no limit there is no last
      _ => tries == null ? tr.endPraiseNice : tr.endPraiseLast,
    };
  }
  if (used >= tries) return tr.endPraiseLast;
  return switch ((used * 6 / tries).ceil().clamp(2, 5)) {
    2 => tr.endPraiseBrilliant,
    3 => tr.endPraiseLovely,
    4 => tr.endPraiseWell,
    _ => tr.endPraiseNice,
  };
}

/// The one plain line for a game's mean skill, luck and risk (#470): the first
/// rule that fits. The numbers are judged as they are shown, rounded. [luck]
/// and [risk] are null when the game has none. 90 and 70, 20 and 40 follow the
/// levels of the average achievements.
String plainLine({required double skill, double? luck, double? risk}) {
  final s = skill.round();
  final l = luck?.round();
  if (s >= 90) return tr.endLineSharp;
  if (l != null && l >= 20) return tr.endLineLucky;
  if (l != null && l <= -20) return tr.endLineStingy;
  if (risk != null && risk.round() >= 40) return tr.endLineBold;
  if (s >= 70) return tr.endLineNarrowed;
  return tr.endLineLooser;
}

class PraiseLine extends StatelessWidget {
  const PraiseLine(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      key: const ValueKey('end-praise'),
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.bold,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );
}

/// The plain line of an end panel, which a tap opens to [numbers] (skill, luck
/// and risk). Whether it is open is remembered. [line] is null while the
/// numbers are still being worked out.
class EndNumbers extends StatefulWidget {
  const EndNumbers({super.key, required this.line, required this.numbers});
  final String? line;
  final Widget numbers;

  @override
  State<EndNumbers> createState() => _EndNumbersState();
}

class _EndNumbersState extends State<EndNumbers> {
  void _toggle() {
    try {
      appState.setEndNumbersOpen(!appState.endNumbersOpen);
      setState(() {});
    } catch (e) {
      appLog.w('endpanel', 'could not open the numbers: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    final open = appState.endNumbersOpen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          key: const ValueKey('end-numbers'),
          onTap: _toggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 44),
            child: Row(
              children: [
                Expanded(
                  flex: 3,
                  child: Text(
                    widget.line ?? '…',
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    open ? tr.endHide : tr.endNumbers,
                    textAlign: TextAlign.end,
                    style: TextStyle(fontSize: captionSize, color: dim),
                  ),
                ),
                const SizedBox(width: 4),
                TablerIcon(
                  open ? 'chevron-up' : 'chevron-down',
                  size: 22,
                  color: dim,
                ),
              ],
            ),
          ),
        ),
        if (open) widget.numbers,
        const SizedBox(height: 4),
      ],
    );
  }
}
