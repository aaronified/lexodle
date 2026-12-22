import 'package:flutter/material.dart';

import '../app_log.dart';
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
  String kind(HintKind k) => switch (k) {
    HintKind.grey => 'grey',
    HintKind.yellow => 'wrong place',
    HintKind.green => 'right place',
  };
  final prices = [for (final k in HintKind.values) '${kind(k)} ${k.price}'];
  final n = appState.freeHints;
  final free = n == 0
      ? ''
      : n == 1
      ? ' your first is free.'
      : ' your next $n are free.';
  return ' shows one letter: ${prices.join(', ')} lex.$free';
}

/// What a medal pays, and the modes that pay more.
List<String> medalPayLines() {
  final byValue = <double, List<String>>{};
  for (final m in GameMode.values) {
    final x = lexMultiplier(m);
    if (x != 1) (byValue[x] ??= []).add(m.label);
  }
  final keys = byValue.keys.toList()..sort((a, b) => b.compareTo(a));
  String num(double x) => x == x.roundToDouble() ? '${x.round()}' : '$x';
  return [
    [for (final m in Medal.values) '${m.name} ${medalValue(m)}'].join(' · '),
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

    Widget score(String which) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          SizedBox(
            width: 62,
            child: Text(
              which,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: metricColor(c, which),
              ),
            ),
          ),
          Expanded(
            child: Text(
              measureLines[which]!,
              style: TextStyle(
                fontSize: captionSize,
                color: c.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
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
          const Caption('what a medal pays'),
          const SizedBox(height: 4),
          code(medalPayLines()),
          for (final which in const ['skill', 'luck', 'risk']) ...[
            Caption(which),
            const SizedBox(height: 4),
            code(measureHelp[which]!.formulas),
          ],
          Text(
            'the review after each game names each letter.',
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
                  const Text(
                    'lex and hints',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'you won your first game. two things you will see from '
                    'now on.',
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
                          const [
                            TextSpan(text: 'lex', style: bold),
                            TextSpan(
                              text: ' is what hints cost. medals earn it.',
                            ),
                          ],
                        ),
                        rule,
                        line(icon('bulb', yellowOf(c)), [
                          const TextSpan(text: 'a hint', style: bold),
                          TextSpan(text: hintPricesLine()),
                        ]),
                        rule,
                        line(icon('flame', dim), const [
                          TextSpan(
                            text:
                                'a game with a hint pays 0 lex. your streak '
                                'is safe.',
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Caption('after each game'),
                  const SizedBox(height: 6),
                  for (final which in const ['skill', 'luck', 'risk'])
                    score(which),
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
                            Text(
                              'the maths',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                letterSpacing: 1,
                                color: c.primary,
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
                      child: const Text('okay'),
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
