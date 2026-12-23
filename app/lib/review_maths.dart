import 'package:flutter/material.dart';

import 'l10n/tr.dart';
import 'review_text.dart';
import 'ui.dart';
import 'wiki_links.dart';

/// What a pill (skill, luck, risk, bits) of the review explains: the idea, a
/// worked example with real numbers, and the formulas. Copied from the review
/// mockup.
class MeasureHelp {
  const MeasureHelp(this.intro, this.example, this.formulas, this.where);
  final String intro;
  final String example;
  final List<String> formulas;
  final String where;
}

Map<String, MeasureHelp> get measureHelp => measureHelpFor(null);

/// The same, for the review of a friend's game [theirName]: only the lines that
/// speak of the game's guesses name them; the definitions stay the same.
Map<String, MeasureHelp> measureHelpFor(String? theirName) => {
  'skill': MeasureHelp(tr.reviewSkillIntro, tr.reviewSkillExample, [
    tr.reviewSkillFormula,
    'H = Σ q(o) · log₂(N ÷ s(o)),   q(o) = s(o) ÷ N',
  ], tr.reviewSkillWhere),
  'luck': MeasureHelp(
    tr.reviewLuckIntro,
    tr.reviewLuckExample,
    [
      tr.reviewLuckF1,
      '−100 ≤ luck ≤ 100'.replaceFirst('luck', tr.gameLuck),
      tr.reviewLuckF3,
    ],
    theirName == null
        ? tr.reviewLuckWhere
        : tr.reviewLuckWhereTheirs(theirName),
  ),
  'risk': MeasureHelp(tr.reviewRiskIntro, tr.reviewRiskExample, [
    'D = max{ 0, P(G < H) − P(G > H) }',
    tr.reviewRiskF2,
  ], tr.reviewRiskWhere),
  'bits': MeasureHelp(tr.reviewBitsIntro, tr.reviewBitsExample, const [
    'g(t) = log₂( N(t−1) ÷ N(t) )',
    'Σ g(t) = log₂ N(0)',
    'H ≤ log₂ 3⁵ = 7.92',
  ], tr.reviewBitsWhere),
};

/// What each score stands for, in one plain line: the game over panel and the
/// first run's lex and hints step say it the same way.
Map<String, String> get measureLines => measureLinesFor(null);

/// The same lines for a friend's game [theirName] (see [measureHelpFor]).
Map<String, String> measureLinesFor(String? theirName) => theirName == null
    ? {
        'skill': tr.reviewLineSkill,
        'luck': tr.reviewLineLuck,
        'risk': tr.reviewLineRisk,
      }
    : {
        'skill': tr.reviewLineSkillTheirs(theirName),
        'luck': tr.reviewLineLuckTheirs(theirName),
        'risk': tr.reviewLineRiskTheirs(theirName),
      };

/// The dialog a pill opens: the idea, a worked example and the maths.
void showMeasureHelp(BuildContext context, String which, {String? theirName}) {
  final c = Theme.of(context).colorScheme;
  final h = measureHelpFor(theirName)[which]!;
  const body = TextStyle(fontSize: 13, height: 1.5);
  final mono = TextStyle(
    fontSize: captionSize,
    height: 1.5,
    color: c.onSurface.withValues(alpha: .85),
  );
  Widget sub(String t) => Padding(
    padding: const EdgeInsets.only(top: 14, bottom: 4),
    child: Caption(t),
  );
  showHairlineDialog<void>(
    context,
    title: measureName(which),
    titleColor: metricColor(c, which),
    children: [
      Text.rich(TextSpan(children: measureSpans(c, h.intro)), style: body),
      sub(tr.reviewExample),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Text.rich(
          TextSpan(children: measureSpans(c, h.example)),
          style: mono,
          softWrap: false,
        ),
      ),
      sub(tr.reviewTheMaths),
      for (final f in h.formulas)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Text.rich(
            TextSpan(children: measureSpans(c, f)),
            style: mono.copyWith(fontSize: 13),
          ),
        ),
      const SizedBox(height: 4),
      Text(
        h.where,
        style: TextStyle(
          fontSize: captionSize,
          height: 1.5,
          color: c.onSurface.withValues(alpha: dimAlpha),
        ),
      ),
      reviewLink(WikiPage.skillLuckRisk, label: tr.reviewHowWorks(which)),
    ],
  );
}

/// The basic form of skill, luck and risk on a game over panel: each number
/// with one line saying what it stands for. [luck] and [risk] are null when the
/// game has none (a largest-pool mastermind has no luck, a quartet or a relay
/// race no risk), and the row is left out. With
/// [explain] a row opens the maths of its measure.
class MeasureBasics extends StatelessWidget {
  const MeasureBasics({
    super.key,
    required this.skill,
    this.luck,
    this.risk,
    this.explain = false,
    this.theirName,
  });
  final String skill;
  final String? luck;
  final String? risk;
  final bool explain;

  /// The friend whose game this is, when it is not the player's own.
  final String? theirName;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    Widget row(String which, String value, String line) => InkWell(
      key: ValueKey('measure-$which'),
      onTap: explain
          ? () => showMeasureHelp(context, which, theirName: theirName)
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 96),
              child: Text(
                tr.reviewMeasureValue(which, value),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: metricColor(c, which),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                line,
                style: TextStyle(fontSize: captionSize, color: dim),
              ),
            ),
          ],
        ),
      ),
    );
    final lines = measureLinesFor(theirName);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        row('skill', skill, lines['skill']!),
        if (luck != null) row('luck', luck!, lines['luck']!),
        if (risk != null) row('risk', risk!, lines['risk']!),
      ],
    );
  }
}

/// One labelled line of a measure: its name on the left, its value on the
/// right, both wrapping in the space they have.
Widget measureLine(
  ColorScheme c,
  String a,
  String b, {
  Color? color,
  bool bold = false,
}) => Padding(
  padding: const EdgeInsets.only(bottom: 3),
  child: Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Text(
          a,
          style: TextStyle(
            fontSize: captionSize,
            height: 1.4,
            fontWeight: bold ? FontWeight.bold : FontWeight.normal,
            color: color ?? c.onSurface.withValues(alpha: .8),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Text(
        b,
        style: TextStyle(
          fontSize: captionSize,
          height: 1.4,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
          color: color ?? c.onSurface,
        ),
      ),
    ],
  ),
);

/// One calculation on the step page: a heading with its info dot, the lines
/// that go into the number, a rule, and the result in the measure's colour.
class MeasureBlock extends StatelessWidget {
  const MeasureBlock({
    super.key,
    required this.title,
    required this.which,
    required this.tip,
    required this.rows,
    this.result,
    this.note,
    this.lead,
    this.after,
  });
  final String title;
  final String which;
  final String tip;
  final List<(String, String)> rows;

  /// The formula as worked out and its value.
  final (String, String)? result;
  final String? note;

  /// Widgets above the rows, under the heading.
  final List<Widget>? lead;

  /// Widgets below the result and the note.
  final List<Widget>? after;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final colour = metricColor(c, which);
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    return Container(
      padding: const EdgeInsets.only(top: 14, bottom: 4),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: c.outlineVariant)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: colour,
                ),
              ),
              const SizedBox(width: 6),
              InfoDot(tip, title: title),
            ],
          ),
          const SizedBox(height: 8),
          ...?lead,
          for (final (a, b) in rows) measureLine(c, a, b),
          if (result != null) ...[
            Divider(height: 10, color: c.outlineVariant),
            measureLine(c, result!.$1, result!.$2, color: colour, bold: true),
          ],
          if (note != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                note!,
                style: TextStyle(
                  fontSize: captionSize,
                  height: 1.5,
                  color: dim,
                ),
              ),
            ),
          ...?after,
        ],
      ),
    );
  }
}

/// The info-dot texts of the blocks, from the mockup.
Map<String, String> get blockTips => blockTipsFor(null);

/// The same texts for a friend's game [theirName] (see [measureHelpFor]).
Map<String, String> blockTipsFor(String? theirName) => theirName == null
    ? {
        'plot': tr.reviewTipPlot,
        'skill': tr.reviewTipSkill,
        'risk': tr.reviewTipRisk,
        'luck': tr.reviewTipLuck,
        'bits': tr.reviewTipBits,
      }
    : {
        'plot': tr.reviewTipPlotTheirs(theirName),
        'skill': tr.reviewTipSkill,
        'risk': tr.reviewTipRisk,
        'luck': tr.reviewTipLuckTheirs(theirName),
        'bits': tr.reviewTipBitsTheirs(theirName),
      };
