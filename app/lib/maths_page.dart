import 'dart:math';

import 'package:flutter/material.dart';

import 'app_log.dart';
import 'l10n/tr.dart';
import 'logic.dart';
import 'maths_scene.dart';
import 'page_column.dart';
import 'settings_button.dart';
import 'tonal.dart';
import 'ui.dart';
import 'ui_kit.dart' show LearnTitle;
import 'words.dart';

/// The four tabs.
enum MathsTab { bits, skill, luck, risk }

/// "the maths behind it": bits, skill, luck and risk, each worked on one real
/// clue of the words of the language. Every word left counts as equally likely
/// here, and the page says so.
class MathsPage extends StatefulWidget {
  const MathsPage({super.key, required this.bank});
  final WordBank bank;

  @override
  State<MathsPage> createState() => _MathsPageState();
}

class _MathsPageState extends State<MathsPage> {
  MathsScene? _scene;
  bool _failed = false;
  MathsTab _tab = MathsTab.bits;
  int _guess = 0;
  int _answer = 0;

  /// The slider of the bits tab; null is every word there is.
  double? _bits;

  /// Whether the words are shown sorted by the guess tapped.
  bool _sorted = false;

  @override
  void initState() {
    super.initState();
    _build();
  }

  Future<void> _build() async {
    MathsScene? scene;
    try {
      const length = 5;
      scene = await buildMathsScene(
        answers: widget.bank.answers(length),
        accepted: widget.bank.guessable(length),
        plain: widget.bank.language.code == 'en',
        cancelled: () => !mounted,
      );
    } catch (e) {
      appLog.w('learn', 'could not build the example: ${e.runtimeType}');
    }
    if (!mounted) return;
    setState(() {
      _scene = scene;
      _failed = scene == null;
    });
  }

  Color _colour(ColorScheme c, MathsTab t) => switch (t) {
    MathsTab.bits => bitsColor(c),
    MathsTab.skill => skillColor(c),
    MathsTab.luck => luckColor(c),
    MathsTab.risk => riskColor(c),
  };

  String _name(MathsTab t) => switch (t) {
    MathsTab.bits => tr.reviewBits,
    MathsTab.skill => tr.gameSkill,
    MathsTab.luck => tr.gameLuck,
    MathsTab.risk => tr.gameRisk,
  };

  @override
  Widget build(BuildContext context) {
    final scene = _scene;
    return Scaffold(
      appBar: AppBar(
        title: LearnTitle(
          tr.learnMathsTitle,
          flag: widget.bank.language.flag,
          icon: 'microscope',
        ),
        actions: const [SettingsButton()],
      ),
      body: SafeArea(
        child: PageColumn(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _tabs(context),
              Expanded(
                child: ListView(
                  key: ValueKey('maths-${_tab.name}'),
                  padding: const EdgeInsets.fromLTRB(
                    pageMargin,
                    8,
                    pageMargin,
                    24,
                  ),
                  children: [
                    if (_failed)
                      Caption(tr.gameNoPosition)
                    else if (scene == null)
                      Caption(tr.gameFindingPosition)
                    else
                      ...switch (_tab) {
                        MathsTab.bits => _bitsTab(context, scene),
                        MathsTab.skill => _skillTab(context, scene),
                        MathsTab.luck => _luckTab(context, scene),
                        MathsTab.risk => _riskTab(context, scene),
                      }.expand((w) => [w, const SizedBox(height: 12)]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabs(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 4, 13, 4),
      child: Row(
        children: [
          for (final t in MathsTab.values) ...[
            if (t != MathsTab.bits) const SizedBox(width: 3),
            Expanded(
              child: Semantics(
                button: true,
                selected: t == _tab,
                child: InkWell(
                  key: ValueKey('maths-tab-${t.name}'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => setState(() => _tab = t),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      color: t == _tab ? c.secondaryContainer : null,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: _colour(c, t),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _name(t),
                            style: TextStyle(
                              fontSize: 14,
                              color: t == _tab ? c.onSecondaryContainer : null,
                              fontWeight: t == _tab ? FontWeight.bold : null,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ---- the pieces ----

  Widget _para(String text) =>
      Text(text, style: const TextStyle(fontSize: 13, height: 1.55));

  Widget _small(BuildContext context, String text) => Text(
    text,
    style: TextStyle(
      fontSize: captionSize,
      height: 1.45,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    ),
  );

  Widget _card(BuildContext context, List<Widget> children) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    decoration: BoxDecoration(
      color: tonesOf(context).s1,
      borderRadius: BorderRadius.circular(radiusContainer),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, w) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          w,
        ],
      ],
    ),
  );

  Widget _tiles(String word, List<Mark> marks, double size) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < word.length; i++) ...[
        if (i > 0) SizedBox(width: size < 30 ? 3 : 5),
        MarkTile(word[i], mark: marks[i], size: size, seed: tileSeed(word, i)),
      ],
    ],
  );

  /// The clue and how many words it leaves.
  Widget _lead(BuildContext context, MathsScene s) => _card(context, [
    _small(context, tr.learnMathsAfter(s.words.length)),
    Center(child: _tiles(s.clue, s.pattern, 40)),
  ]);

  /// A chip to tap.
  Widget _chip(
    BuildContext context,
    String text, {
    required bool on,
    required VoidCallback onTap,
    required Key key,
  }) {
    final c = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: on,
      child: InkWell(
        key: key,
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? c.secondaryContainer : tonesOf(context).s1,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: Text(
              text,
              style: TextStyle(
                fontSize: 14,
                color: on ? c.onSecondaryContainer : null,
                fontWeight: on ? FontWeight.bold : null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _pick(BuildContext context, MathsScene s) => [
    _small(context, tr.learnMathsPick),
    Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final (i, g) in s.guesses.indexed)
          _chip(
            context,
            g.word,
            key: ValueKey('maths-guess-$i'),
            on: i == _guess,
            onTap: () => setState(() {
              _guess = i;
              _sorted = true;
            }),
          ),
      ],
    ),
  ];

  Widget _plot(BuildContext context, MathsScene s, {int? mark}) {
    final c = Theme.of(context).colorScheme;
    final g = s.guesses[_guess];
    return LayoutBuilder(
      builder: (context, box) => GestureDetector(
        onTapUp: _tab == MathsTab.luck
            ? (d) {
                var x = 0.0;
                for (final group in g.groups) {
                  x += group.words.length / s.words.length * box.maxWidth;
                  if (d.localPosition.dx <= x) {
                    setState(
                      () => _answer = s.words.indexOf(group.words.first),
                    );
                    return;
                  }
                }
              }
            : null,
        child: CustomPaint(
          key: const ValueKey('maths-plot'),
          size: Size(box.maxWidth, 120),
          painter: _Columns(
            font: Theme.of(context).textTheme.bodyMedium?.fontFamily,
            shares: [
              for (final group in g.groups) group.words.length / s.words.length,
            ],
            total: s.words.length,
            h: g.h,
            mark: mark,
            more: markColors(c, Mark.correct).$1,
            rest: tonesOf(context).s3,
            ink: c.onSurface,
            middle: luckColor(c),
            paper: c.surface,
          ),
        ),
      ),
    );
  }

  Widget _numbers(BuildContext context, List<(String, String, Color?)> rows) {
    final c = Theme.of(context).colorScheme;
    return _card(context, [
      for (final (i, (name, value, colour)) in rows.indexed)
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Text(
                name,
                style: TextStyle(fontSize: 13, color: c.onSurfaceVariant),
              ),
            ),
            const SizedBox(width: 12),
            Text(
              value,
              key: ValueKey('maths-number-$i'),
              style: TextStyle(
                fontSize: rows[i] == rows.last ? 22 : 13,
                fontWeight: FontWeight.bold,
                color: colour,
              ),
            ),
          ],
        ),
    ]);
  }

  String _f2(double x) => x.toStringAsFixed(2);

  // ---- the tabs ----

  List<Widget> _bitsTab(BuildContext context, MathsScene s) {
    final c = Theme.of(context).colorScheme;
    final top = log(s.all) / ln2;
    final v = _bits ?? top;
    final n = max(1, pow(2, v).round());
    final g = s.guesses[_guess];
    return [
      _para(tr.reviewBitsIntro),
      _card(context, [
        _small(context, tr.learnMathsWordsLeft),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(
              '$n',
              key: const ValueKey('maths-words'),
              style: const TextStyle(fontSize: 34, fontWeight: FontWeight.bold),
            ),
            Text(
              tr.learnBitsValue(_f2(log(n) / ln2)),
              key: const ValueKey('maths-bits'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: bitsColor(c),
              ),
            ),
          ],
        ),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Slider(
            key: const ValueKey('maths-slider'),
            value: v.clamp(0, top),
            max: top,
            activeColor: bitsColor(c),
            onChanged: (x) => setState(() => _bits = x),
          ),
        ),
        FilledButton.tonal(
          key: const ValueKey('maths-halve'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: () => setState(() => _bits = max(0, v - 1)),
          child: Text(tr.learnMathsHalve, textAlign: TextAlign.center),
        ),
      ]),
      _lead(context, s),
      ..._pick(context, s),
      if (!_sorted)
        _card(context, [
          Text(
            s.words.join('  '),
            key: const ValueKey('maths-list'),
            style: const TextStyle(fontSize: captionSize, height: 1.6),
          ),
        ])
      else
        for (final group in g.groups)
          _card(context, [
            Row(
              children: [
                _tiles(g.word, group.marks, 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    group.words.join('  '),
                    style: const TextStyle(fontSize: captionSize, height: 1.6),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  tr.learnBitsValue(
                    _f2(bitsOf(group.words.length / s.words.length)),
                  ),
                  style: TextStyle(fontSize: captionSize, color: bitsColor(c)),
                ),
              ],
            ),
          ]),
    ];
  }

  List<Widget> _skillTab(BuildContext context, MathsScene s) {
    final c = Theme.of(context).colorScheme;
    final g = s.guesses[_guess];
    return [
      _para(tr.reviewSkillIntro),
      _lead(context, s),
      ..._pick(context, s),
      _plot(context, s),
      _numbers(context, [
        (tr.reviewExpectedGain, _f2(g.h), bitsColor(c)),
        (tr.learnBestBits, _f2(s.bestH), null),
        (tr.reviewSkillFormula, '${_f2(g.h)} ÷ ${_f2(s.bestH)}', null),
        (tr.gameSkill, '${skillOf(g.h, s.bestH).round()}', skillColor(c)),
      ]),
      _small(context, tr.learnPlotCaption),
      _small(context, tr.learnMathsEqual),
    ];
  }

  List<Widget> _luckTab(BuildContext context, MathsScene s) {
    final c = Theme.of(context).colorScheme;
    final g = s.guesses[_guess];
    final at = max(0, g.groupOf(s.words[_answer]));
    final group = g.groups[at];
    final size = group.words.length;
    var less = 0, more = 0;
    for (final other in g.groups) {
      if (other.words.length > size) less += other.words.length;
      if (other.words.length < size) more += other.words.length;
    }
    String pc(int n) => '${(n / s.words.length * 100).round()}%';
    return [
      _para(tr.reviewLuckIntro),
      ..._pick(context, s),
      _small(context, tr.learnMathsTapAnswer),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final (i, w) in s.words.indexed)
            _chip(
              context,
              w,
              key: ValueKey('maths-answer-$i'),
              on: i == _answer,
              onTap: () => setState(() => _answer = i),
            ),
        ],
      ),
      Center(child: _tiles(g.word, group.marks, 40)),
      _plot(context, s, mark: at),
      _numbers(context, [
        (tr.reviewBitsGained, _f2(bitsOf(size / s.words.length)), bitsColor(c)),
        (tr.reviewLuckFormula, '${pc(less)} − ${pc(more)}', null),
        (tr.gameLuck, luckText(luckIn(g.groups, size)), luckColor(c)),
      ]),
    ];
  }

  List<Widget> _riskTab(BuildContext context, MathsScene s) {
    final c = Theme.of(context).colorScheme;
    final g = s.guesses[_guess];
    final (less, more) = lessAndMore(g.groups, g.h);
    final risk = s.bestD <= 0 ? 0 : (g.d / s.bestD * 100).round();
    return [
      _para(tr.reviewRiskIntro),
      ..._pick(context, s),
      _plot(context, s),
      _numbers(context, [
        (tr.reviewChanceLessBits(_f2(g.h)), '${less.round()}%', null),
        (tr.reviewChanceMoreBits(_f2(g.h)), '${more.round()}%', null),
        ('D', '${g.d.round()}%', null),
        (tr.reviewRiskiestD, '${s.bestD.round()}%', null),
        (
          tr.reviewRiskFormula('D', 'D*'),
          '${g.d.round()} ÷ ${s.bestD.round()}',
          null,
        ),
        (tr.gameRisk, '$risk', riskColor(c)),
      ]),
      _small(context, tr.learnMathsEqual),
    ];
  }
}

/// One column for each way a guess can colour the words left: as wide as its
/// chance, as tall as the bits it gains. The dashed line is H, the yellow one
/// splits the chance in half, and a column that gains more than H is green.
class _Columns extends CustomPainter {
  _Columns({
    required this.shares,
    required this.total,
    required this.h,
    required this.mark,
    required this.more,
    required this.rest,
    required this.ink,
    required this.middle,
    required this.paper,
    this.font,
  });

  /// The family of the app's font, which a painter does not inherit.
  final String? font;
  final List<double> shares;
  final int total;
  final double h;
  final int? mark;
  final Color more, rest, ink, middle, paper;

  @override
  void paint(Canvas canvas, Size size) {
    final top = max(1e-9, log(total) / ln2);
    var x = 0.0;
    for (final (i, q) in shares.indexed) {
      final w = q * size.width;
      final gain = bitsOf(q);
      final high = max(2.0, gain / top * (size.height - 8));
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(x + 1, size.height - high, max(w - 2, 1), high),
        const Radius.circular(2),
      );
      canvas.drawRRect(
        rect,
        Paint()..color = gain > h + riskTolerance ? more : rest,
      );
      if (i == mark) {
        canvas.drawRRect(
          rect,
          Paint()
            ..color = ink
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2,
        );
      }
      x += w;
    }
    final y = size.height - h / top * (size.height - 8);
    final dash = Paint()..color = ink;
    for (var at = 0.0; at < size.width; at += 7) {
      canvas.drawRect(Rect.fromLTWH(at, y - .5, 4, 1), dash);
    }
    canvas.drawRect(
      Rect.fromLTWH(size.width / 2 - 1, 0, 2, size.height),
      Paint()..color = middle,
    );
    final label = TextPainter(
      text: TextSpan(
        text: 'H = ${h.toStringAsFixed(2)}',
        style: TextStyle(
          fontFamily: font,
          fontSize: captionSize,
          color: ink,
          backgroundColor: paper,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    label.paint(canvas, Offset(size.width - label.width, y - label.height - 2));
    label.dispose();
  }

  @override
  bool shouldRepaint(_Columns old) =>
      old.h != h ||
      old.mark != mark ||
      old.total != total ||
      old.shares.toString() != shares.toString() ||
      old.ink != ink;
}
