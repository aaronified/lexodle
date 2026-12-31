import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../app_log.dart';
import '../l10n/tr.dart';
import '../lex.dart';
import '../main.dart' show appState;
import '../modes.dart';
import '../review_maths.dart';
import '../tonal.dart';
import '../ui.dart';

/// Lex, hints and the three scores in plain words (issue #260): one short step
/// of the first run, after "continue" on the first win and before the gateway.
/// The formulas fold under "the maths". Every number is the code's own.
class LexStepPage extends StatefulWidget {
  const LexStepPage({super.key, required this.onOkay});

  final VoidCallback onOkay;

  @override
  State<LexStepPage> createState() => _LexStepPageState();
}

/// The hint line: each hint's price, and the free ones.
String hintPricesLine() {
  return tr.firstrunHintPrices(
    HintKind.grey.price,
    HintKind.yellow.price,
    HintKind.green.price,
    appState.freeHints,
  );
}

/// What a medal pays, and the modes that pay more.
List<String> medalPayLines() {
  final byValue = <double, List<String>>{};
  for (final m in GameMode.standard) {
    final x = lexMultiplier(m);
    if (x != 1) (byValue[x] ??= []).add(m.label);
  }
  final keys = byValue.keys.toList()..sort((a, b) => b.compareTo(a));
  // with the language's decimal mark
  String num(double x) => NumberFormat.decimalPattern(tr.localeName).format(x);
  return [
    tr.firstrunMedalValues(
      medalValue(Medal.bronze),
      medalValue(Medal.silver),
      medalValue(Medal.gold),
      medalValue(Medal.platinum),
    ),
    if (keys.isNotEmpty)
      [for (final x in keys) '${byValue[x]!.join(', ')} × ${num(x)}']
          .join(' · '),
  ];
}

class _LexStepPageState extends State<LexStepPage> {
  bool _maths = false;

  void _okay() {
    try {
      widget.onOkay();
    } catch (e) {
      appLog.w('lex-step', 'could not go on: ${e.runtimeType}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final tones = tonesOf(context);
    final dim = c.onSurface.withValues(alpha: dimAlpha);
    const bold = TextStyle(fontWeight: FontWeight.bold);

    Widget line(Widget lead, List<InlineSpan> spans) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          lead,
          const SizedBox(width: 10),
          Expanded(
            child: Text.rich(
              TextSpan(children: spans),
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
    Widget icon(String name, Color colour) => Padding(
      padding: const EdgeInsets.fromLTRB(3, 1, 3, 0),
      child: TablerIcon(name, size: 18, color: colour),
    );
    final rule = Divider(height: 0.75, thickness: 0.75, color: tones.s2);

    // the scores' ids, as shown
    String name(String which) => switch (which) {
      'skill' => tr.firstrunSkill,
      'luck' => tr.firstrunLuck,
      _ => tr.firstrunRisk,
    };
    // a table, so a longer name widens its column in every row
    TableRow score(String which) => TableRow(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 3, 8, 3),
          child: Text(
            name(which),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: metricColor(c, which),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 3),
          child: Text(
            measureLines[which]!,
            style: TextStyle(fontSize: captionSize, color: c.onSurfaceVariant),
          ),
        ),
      ],
    );

    final mono = TextStyle(
      fontSize: captionSize,
      height: 1.5,
      color: c.onSurface,
    );
    Widget code(List<String> lines) => Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text.rich(
        TextSpan(
          children: [
            for (var i = 0; i < lines.length; i++) ...[
              if (i > 0) const TextSpan(text: '\n'),
              ...measureSpans(c, lines[i]),
            ],
          ],
        ),
        style: mono,
      ),
    );

    final maths = Container(
      key: const ValueKey('lex-step-maths'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: tones.s1,
        borderRadius: BorderRadius.circular(radiusInner),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Caption(tr.firstrunMedalPays),
          const SizedBox(height: 4),
          code(medalPayLines()),
          for (final which in const ['skill', 'luck', 'risk']) ...[
            Caption(name(which)),
            const SizedBox(height: 4),
            code(measureHelp[which]!.formulas),
          ],
          Text(
            tr.firstrunReviewNames,
            style: TextStyle(fontSize: captionSize, color: dim),
          ),
        ],
      ),
    );

    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: box.maxHeight),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  Text(
                    tr.firstrunLexTitle,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    tr.firstrunLexIntro,
                    style: TextStyle(
                      fontSize: 14,
                      height: 1.7,
                      color: c.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    key: const ValueKey('lex-step-card'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: tones.s1,
                      border: Border.all(color: tones.s2, width: 0.75),
                      borderRadius: BorderRadius.circular(radiusInner),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        line(
                          Container(
                            width: 24,
                            height: 22,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: c.secondaryContainer,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: TablerIcon(
                              'diamond',
                              size: 14,
                              color: c.onSecondaryContainer,
                            ),
                          ),
                          [
                            const TextSpan(text: 'lex', style: bold),
                            TextSpan(text: tr.firstrunLexIsWhat),
                          ],
                        ),
                        rule,
                        line(icon('bulb', yellowOf(c)), [
                          TextSpan(text: tr.firstrunAHint, style: bold),
                          TextSpan(text: hintPricesLine()),
                        ]),
                        rule,
                        line(icon('flame', dim), [
                          TextSpan(text: tr.firstrunHintPaysZero),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Caption(tr.firstrunAfterEachGame),
                  const SizedBox(height: 6),
                  Table(
                    columnWidths: const {
                      0: MaxColumnWidth(
                        FixedColumnWidth(62),
                        IntrinsicColumnWidth(),
                      ),
                      1: FlexColumnWidth(),
                    },
                    defaultVerticalAlignment:
                        TableCellVerticalAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      for (final which in const ['skill', 'luck', 'risk'])
                        score(which),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: InkWell(
                      key: const ValueKey('lex-step-maths-toggle'),
                      onTap: () => setState(() => _maths = !_maths),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                tr.firstrunTheMaths,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 1,
                                  color: c.primary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            AnimatedRotation(
                              turns: _maths ? .5 : 0,
                              duration: const Duration(milliseconds: 150),
                              child: TablerIcon(
                                'chevron-down',
                                size: 20,
                                color: c.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_maths) maths,
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: const ValueKey('lex-step-okay'),
                      onPressed: _okay,
                      child: Text(tr.firstrunOkay),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
