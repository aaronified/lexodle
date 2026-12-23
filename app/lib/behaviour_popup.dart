import 'package:flutter/material.dart';

import 'history.dart';
import 'l10n/tr.dart';
import 'playstyle.dart';
import 'ui.dart';

/// The popup of a guess's type in the review table: what the guess was counted
/// as (a gambler, a maximiser, an eliminator in the early game, a closer or a
/// prober at the end), in a line, and the calculation on this guess's own
/// numbers. A guess counted as nothing says why not. [theirName] is the friend
/// whose guess it is, when it is not the player's own.
void showBehaviourPopup(
  BuildContext context,
  GuessRow row, {
  bool mastermind = false,
  String? theirName,
}) {
  final c = Theme.of(context).colorScheme;
  final b = behaviourOf(row, mastermind: mastermind);
  final phase = phaseOf(row.before, row.greens);
  const body = TextStyle(fontSize: 13, height: 1.5);
  final dim = TextStyle(
    fontSize: captionSize,
    height: 1.5,
    color: c.onSurface.withValues(alpha: dimAlpha),
  );
  Widget sub(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 4),
    child: Caption(t),
  );
  showHairlineDialog<void>(
    context,
    title: b?.title ?? tr.reviewNotCounted,
    titleColor: b == null ? null : behaviourColor(c, b.label),
    leading: b == null
        ? null
        : TablerIcon(
            b.icon,
            size: chooserIconSize,
            color: behaviourColor(c, b.label),
          ),
    children: [
      Text(
        b == null ? _whyNot(row, phase) : b.whatOf(theirName),
        key: const ValueKey('behaviour-what'),
        style: body,
      ),
      if (phase != null && phase != Phase.middle) ...[
        const SizedBox(height: 6),
        Text(
          tr.reviewPhaseLine(
            phase.name,
            _phaseRule(phase),
            row.before,
            row.greens,
          ),
          style: dim,
        ),
      ],
      if (b != null) ...[
        sub(tr.reviewTheCalculation),
        Text(
          _calculation(b, row),
          key: const ValueKey('behaviour-calc'),
          style: body,
        ),
        const SizedBox(height: 4),
        Text(tr.reviewCountedWhen(b.rule), style: dim),
      ],
    ],
  );
}

String _pct(double v) => v < 10 ? '${v.toStringAsFixed(1)}%' : '${v.round()}%';

String _phaseRule(Phase p) => p == Phase.early
    ? tr.reviewPhaseEarly(earlyFrom)
    : tr.reviewPhaseEnd(endUpTo, endGreens);

/// The numbers of [row] against the rule of [b].
String _calculation(Behaviour b, GuessRow row) => switch (b) {
  Behaviour.gambler => tr.reviewCalcGambler(
    '${row.risk?.round() ?? '–'}',
    gamblerRisk,
  ),
  Behaviour.maximiser => tr.reviewCalcMaximiser(
    row.rank == null ? '–' : _pct(row.rank!),
    topRank,
  ),
  Behaviour.eliminator => tr.reviewCalcEliminator(row.fresh, freshLetters),
  Behaviour.closer => tr.reviewCalcCloser(row.fits ? 'yes' : 'no', row.before),
  Behaviour.prober => tr.reviewCalcProber(
    row.before,
    row.rank == null ? '–' : _pct(row.rank!),
    topRank,
  ),
};

/// Why a guess was counted as no type.
String _whyNot(GuessRow row, Phase? phase) => switch (phase) {
  null => tr.reviewWhyOneWord,
  Phase.middle => tr.reviewWhyMiddle(endUpTo, earlyFrom, endGreens),
  Phase.early => tr.reviewWhyEarly,
  Phase.end => tr.reviewWhyEnd,
};
