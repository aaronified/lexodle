import 'dart:math';

import 'package:flutter/material.dart';

import 'l10n/tr.dart';
import 'logic.dart';
import 'review_text.dart';
import 'ui.dart';
import 'wiki_links.dart';
import 'tiles/ids.dart' show cyrillicFallback, monoFont;

String _n(int v) => v.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]},',
);

/// One way a guess could have come out: the chance of it and the bits it would
/// gain (-log2 of the chance).
class Outcome {
  const Outcome(this.chance, this.gain);
  final double chance;
  final double gain;
}

/// Every outcome of [guess] against [eligible] under [weights], the one that
/// gains least first (the biggest group), and the index of the outcome that
/// [answer] gave. In a [blind] game an outcome is the two counts, as the scores
/// group them, not the colours.
({List<Outcome> outcomes, int landed}) outcomesOf(
  List<String> eligible,
  String guess,
  String answer,
  Map<String, int>? weights, {
  bool blind = false,
}) {
  int codeOf(String target) =>
      blind ? blindCode(target, guess) : patternCode(target, guess);
  final mass = <int, double>{};
  var total = 0.0;
  for (final w in eligible) {
    final x = weights == null ? 1.0 : max(weights[w] ?? 1, 1).toDouble();
    final code = codeOf(w);
    mass[code] = (mass[code] ?? 0) + x;
    total += x;
  }
  final key = codeOf(answer);
  final keys = mass.keys.toList()
    ..sort((a, b) {
      final c = mass[b]!.compareTo(mass[a]!);
      return c != 0 ? c : a.compareTo(b);
    });
  return (
    outcomes: [
      for (final k in keys) Outcome(mass[k]! / total, bitsOf(mass[k]! / total)),
    ],
    landed: max(0, keys.indexOf(key)),
  );
}

/// Skill, risk and luck on one plot of a guess: a column for every way it could
/// have come out, as wide as its chance and as tall as the bits it would gain,
/// the one that gains least on the left. The area under the columns is the
/// expected gain, H (the dashed line is its mean height), and H* (dotted) is
/// the best guess's. The columns that gain more than expected are green, the
/// tail a risky guess gambles on. The yellow line splits the chance in half, the
/// middle outcome, where luck is 0, and the column you landed in is outlined,
/// named by the guess.
class GainPlot extends StatelessWidget {
  const GainPlot({
    super.key,
    required this.outcomes,
    required this.landed,
    required this.expected,
    required this.best,
    required this.word,
    this.showLuck = true,
  });

  /// False where the replies had no chance in them: no luck-0 line.
  final bool showLuck;
  final List<Outcome> outcomes;
  final int landed;
  final double expected;
  final double? best;
  final String word;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: 182,
      width: double.infinity,
      child: CustomPaint(
        key: const ValueKey('gain-plot'),
        painter: GainPainter(
          outcomes,
          landed,
          expected,
          best,
          word,
          less: c.outline,
          more: riskColor(c).withValues(alpha: .6),
          even: c.onSurface.withValues(alpha: dimAlpha),
          skill: skillColor(c),
          luck: luckColor(c),
          ink: c.onSurface,
          axis: c.outline,
          label: c.onSurface.withValues(alpha: dimAlpha),
          font: DefaultTextStyle.of(context).style.fontFamily,
          showLuck: showLuck,
        ),
      ),
    );
  }
}

class GainPainter extends CustomPainter {
  GainPainter(
    this.outcomes,
    this.landed,
    this.expected,
    this.best,
    this.word, {
    required this.less,
    required this.more,
    required this.even,
    required this.skill,
    required this.luck,
    required this.ink,
    required this.axis,
    required this.label,
    required this.font,
    this.showLuck = true,
  });
  final bool showLuck;
  final List<Outcome> outcomes;
  final int landed;
  final double expected;
  final double? best;
  final String word;
  final Color less, more, even, skill, luck, ink, axis, label;
  final String? font;

  void _text(
    Canvas canvas,
    String t,
    Offset at, {
    Color? color,
    TextAlign align = TextAlign.left,
    double fontSize = captionSize,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontSize: fontSize,
          color: color ?? label,
          fontFamily: font,
          fontFamilyFallback: const [cyrillicFallback, monoFont],
          fontFeatures: tabularFigures,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = switch (align) {
      TextAlign.right => -tp.width,
      TextAlign.center => -tp.width / 2,
      _ => 0.0,
    };
    tp.paint(canvas, at + Offset(dx, 0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (outcomes.isEmpty) return;
    const left = 30.0, right = 4.0, top = 8.0, bottom = 50.0;
    final w = size.width - left - right, h = size.height - top - bottom;
    final topGain = max(outcomes.last.gain, best ?? 0);
    final max_ = max(topGain, 1e-9) * 1.08;
    double y(double g) => top + h - g / max_ * h;

    var x = left;
    Rect? yours;
    for (var i = 0; i < outcomes.length; i++) {
      final o = outcomes[i];
      final cw = o.chance * w;
      final r = Rect.fromLTRB(x, y(o.gain), x + max(cw - .4, .3), top + h);
      final color = o.gain > expected + riskTolerance
          ? more
          : o.gain < expected - riskTolerance
          ? less
          : even;
      canvas.drawRect(r, Paint()..color = color);
      if (i == landed) {
        yours = Rect.fromLTRB(
          r.left,
          min(r.top, top + h - 1.5),
          max(r.right, r.left + 1.5),
          top + h,
        );
      }
      x += cw;
    }
    canvas.drawLine(
      Offset(left, top + h),
      Offset(size.width - right, top + h),
      Paint()..color = axis,
    );
    // the expected gain (dashed), the best guess's (dotted)
    void dashed(double v, double on, double off, Color color) {
      final p = Paint()
        ..color = color
        ..strokeWidth = 1.5;
      var dx = left;
      while (dx < size.width - right) {
        canvas.drawLine(
          Offset(dx, y(v)),
          Offset(min(dx + on, size.width - right), y(v)),
          p,
        );
        dx += on + off;
      }
    }

    dashed(expected, 5, 3, skill);
    if (best != null) dashed(best!, 1.5, 2.5, skill);
    // luck 0: the middle of the chance
    if (showLuck) {
      final mid = left + w / 2;
      canvas.drawLine(
        Offset(mid, top),
        Offset(mid, top + h),
        Paint()
          ..color = luck
          ..strokeWidth = 1.5,
      );
      _text(
        canvas,
        tr.reviewPlotLuckZero,
        Offset(mid - 4, top),
        color: luck,
        align: TextAlign.right,
      );
    }
    final hLabel =
        'H ${expected.toStringAsFixed(2)}'
        '${best == null ? '' : ' · H* ${best!.toStringAsFixed(2)}'}';
    _text(
      canvas,
      hLabel,
      Offset(size.width - right, y(max(expected, best ?? expected)) - 16),
      color: skill,
      align: TextAlign.right,
    );
    if (yours != null) {
      canvas.drawRect(
        yours,
        Paint()
          ..color = ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      final cx = yours.center.dx;
      final tri = Path()
        ..moveTo(cx - 5, top + h + 12)
        ..lineTo(cx + 5, top + h + 12)
        ..lineTo(cx, top + h + 4)
        ..close();
      canvas.drawPath(tri, Paint()..color = ink);
      _text(
        canvas,
        word,
        Offset(cx.clamp(left + 26, size.width - right - 26), top + h + 15),
        color: ink,
        align: TextAlign.center,
      );
    }
    _text(canvas, tr.reviewPlotLeastGain, Offset(left, size.height - 17));
    _text(
      canvas,
      tr.reviewPlotMostGain,
      Offset(size.width - right, size.height - 17),
      align: TextAlign.right,
    );
    _text(
      canvas,
      topGain.toStringAsFixed(0),
      Offset(left - 4, top),
      align: TextAlign.right,
    );
    _text(canvas, '0', Offset(left - 4, top + h - 15), align: TextAlign.right);
  }

  @override
  bool shouldRepaint(GainPainter old) =>
      old.outcomes != outcomes ||
      old.landed != landed ||
      old.expected != expected ||
      old.best != best;
}

/// The stroke of the waterfall's marks and of their legend swatches.
const bitsMarkStroke = 1.5;

/// The dashed outline of a bar that luck took away: dashes of 3 along the top
/// and bottom every 5, solid at the two ends.
void paintDashedOutline(Canvas canvas, Rect r, Paint p) {
  for (var dx = r.left; dx < r.right; dx += 5) {
    canvas.drawLine(Offset(dx, r.top), Offset(min(dx + 3, r.right), r.top), p);
    canvas.drawLine(
      Offset(dx, r.bottom),
      Offset(min(dx + 3, r.right), r.bottom),
      p,
    );
  }
  canvas.drawLine(r.topLeft, r.bottomLeft, p);
  canvas.drawLine(r.topRight, r.bottomRight, p);
}

/// The thin line of where the best guess was expected to land: from [x0] to
/// [x1] at [y], with a tick at [x1].
void paintBestLine(Canvas canvas, double x0, double x1, double y, Paint p) {
  canvas.drawLine(Offset(x0, y), Offset(x1, y), p);
  canvas.drawLine(Offset(x1, y - 3), Offset(x1, y + 3), p);
}

/// The marks of the bits waterfall, as the legend names them.
enum BitsMark { got, lucky, unlucky, best, needed }

/// One mark of the bits waterfall at a small size, for the legend: a solid bar
/// in skill's colour (got), a solid bar in luck's (lucky), a dashed outline in
/// luck's (unlucky), the thin skill line with its tick (best), and the ink line
/// of the bits needed.
class BitsKeyPainter extends CustomPainter {
  BitsKeyPainter(
    this.mark, {
    required this.skill,
    required this.luck,
    required this.ink,
  });
  final BitsMark mark;
  final Color skill, luck, ink;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    switch (mark) {
      case BitsMark.got:
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = skill);
      case BitsMark.lucky:
        canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = luck);
      case BitsMark.unlucky:
        paintDashedOutline(
          canvas,
          Rect.fromLTWH(
            bitsMarkStroke / 2,
            bitsMarkStroke / 2,
            w - bitsMarkStroke,
            h - bitsMarkStroke,
          ),
          Paint()
            ..color = luck
            ..style = PaintingStyle.stroke
            ..strokeWidth = bitsMarkStroke,
        );
      case BitsMark.best:
        paintBestLine(
          canvas,
          0,
          w - bitsMarkStroke,
          h / 2,
          Paint()
            ..color = skill
            ..strokeWidth = bitsMarkStroke,
        );
      case BitsMark.needed:
        canvas.drawLine(
          Offset(w / 2, 0),
          Offset(w / 2, h),
          Paint()
            ..color = ink
            ..strokeWidth = bitsMarkStroke,
        );
    }
  }

  @override
  bool shouldRepaint(BitsKeyPainter old) =>
      old.mark != mark ||
      old.skill != skill ||
      old.luck != luck ||
      old.ink != ink;
}

/// The swatch of one [BitsMark], 22 by 12, left out of the semantics: the
/// legend's words say what it is.
class BitsKeySwatch extends StatelessWidget {
  const BitsKeySwatch(this.mark, {super.key});
  final BitsMark mark;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: SizedBox(
        width: 22,
        height: 12,
        child: CustomPaint(
          painter: BitsKeyPainter(
            mark,
            skill: skillColor(c),
            luck: luckColor(c),
            ink: c.onSurface,
          ),
        ),
      ),
    );
  }
}

/// What each mark of the bits waterfall means, one to a row, each with its
/// swatch first and its words wrapping after it.
class BitsLegend extends StatelessWidget {
  const BitsLegend({super.key, this.theirName, this.showLuck = true});

  /// False where the replies had no chance in them: no lucky or unlucky keys.
  final bool showLuck;

  /// The friend whose game this is, when it is not the player's own.
  final String? theirName;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final dim = TextStyle(
      fontSize: captionSize,
      height: 1.4,
      color: c.onSurface.withValues(alpha: dimAlpha),
    );
    final items = [
      (
        BitsMark.got,
        theirName == null ? tr.reviewKeyGot : tr.reviewKeyGotTheirs(theirName!),
      ),
      if (showLuck) (BitsMark.lucky, tr.reviewKeyLucky),
      if (showLuck) (BitsMark.unlucky, tr.reviewKeyUnlucky),
      (BitsMark.best, tr.reviewKeyBest),
      (BitsMark.needed, tr.reviewKeyNeeded),
    ];
    return Column(
      key: const ValueKey('bits-legend'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (mark, label) in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // the swatch sits level with the first line of its words
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: BitsKeySwatch(mark),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: dim)),
              ],
            ),
          ),
      ],
    );
  }
}

/// One guess of the waterfall: where it starts (the bits gained so far), what it
/// was expected to add (H, in skill's colour), what luck added or took away, and
/// where the best guess would have been expected to land (H*, a thin line).
class WaterfallStep {
  const WaterfallStep(this.word, this.expected, this.gain, this.best);
  final String word;
  final double expected;
  final double gain;
  final double? best;
}

/// The bits gained guess by guess, racing to the bits needed to find the word
/// (the line at the right). Only the guesses up to the one on show are drawn.
class BitsWaterfall extends StatelessWidget {
  const BitsWaterfall({
    super.key,
    required this.steps,
    required this.needed,
    required this.current,
  });
  final List<WaterfallStep> steps;
  final double needed;

  /// The index of the guess on show, drawn bold.
  final int current;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return SizedBox(
      height: steps.length * 34.0 + 44,
      width: double.infinity,
      child: CustomPaint(
        key: const ValueKey('bits-waterfall'),
        painter: WaterfallPainter(
          steps,
          needed,
          current,
          skill: skillColor(c),
          luck: luckColor(c),
          ink: c.onSurface,
          grid: c.outlineVariant,
          label: c.onSurface.withValues(alpha: dimAlpha),
          font: DefaultTextStyle.of(context).style.fontFamily,
        ),
      ),
    );
  }
}

class WaterfallPainter extends CustomPainter {
  WaterfallPainter(
    this.steps,
    this.needed,
    this.current, {
    required this.skill,
    required this.luck,
    required this.ink,
    required this.grid,
    required this.label,
    required this.font,
  });
  final List<WaterfallStep> steps;
  final double needed;
  final int current;
  final Color skill, luck, ink, grid, label;
  final String? font;

  void _text(
    Canvas canvas,
    String t,
    Offset at, {
    Color? color,
    bool bold = false,
    bool right = false,
  }) {
    final tp = TextPainter(
      text: TextSpan(
        text: t,
        style: TextStyle(
          fontSize: captionSize,
          color: color ?? label,
          fontFamily: font,
          fontFamilyFallback: const [cyrillicFallback, monoFont],
          fontFeatures: tabularFigures,
          fontWeight: bold ? FontWeight.bold : FontWeight.normal,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, at - Offset(right ? tp.width : 0, 0));
  }

  @override
  void paint(Canvas canvas, Size size) {
    const right = 45.0, rowH = 34.0;
    // room for the number and the word of a guess (a letter is .6 of the size)
    final longest = steps.fold<int>(5, (n, s) => max(n, s.word.length));
    final left = (longest + 2) * captionSize * .6 + 8;
    final top = max(12.0, (needed / 2).ceilToDouble() * 2);
    double x(double v) => left + v / top * (size.width - left - right);
    final bottom = size.height - 20;
    for (var t = 0.0; t <= top; t += 2) {
      canvas.drawLine(
        Offset(x(t), 18),
        Offset(x(t), bottom),
        Paint()..color = grid,
      );
      _text(canvas, t.round().toString(), Offset(x(t) - 4, size.height - 18));
    }
    var cum = 0.0;
    for (var i = 0; i < steps.length; i++) {
      final s = steps[i];
      final y = i * rowH + 26, h = 14.0;
      final start = cum, end = cum + s.gain, exp = start + s.expected;
      _text(
        canvas,
        '${i + 1} ${s.word}',
        Offset(0, y - 1),
        color: i == current ? ink : label,
        bold: i == current,
      );
      if (i > 0) {
        canvas.drawLine(
          Offset(x(start), y - (rowH - h)),
          Offset(x(start), y),
          Paint()..color = label,
        );
      }
      final got = min(exp, end);
      canvas.drawRect(
        Rect.fromLTRB(x(start), y, max(x(got), x(start) + .5), y + h),
        Paint()..color = skill,
      );
      if (end > exp + .005) {
        canvas.drawRect(
          Rect.fromLTRB(x(exp), y, x(end), y + h),
          Paint()..color = luck,
        );
      } else if (end < exp - .005) {
        paintDashedOutline(
          canvas,
          Rect.fromLTRB(x(end), y, x(exp), y + h),
          Paint()
            ..color = luck
            ..style = PaintingStyle.stroke
            ..strokeWidth = bitsMarkStroke,
        );
      }
      if (s.best != null) {
        final b = start + s.best!;
        final ly = y + h + 5;
        paintBestLine(
          canvas,
          x(start),
          x(b),
          ly,
          Paint()
            ..color = skill
            ..strokeWidth = bitsMarkStroke,
        );
      }
      _text(
        canvas,
        end.toStringAsFixed(2),
        Offset(x(max(end, exp)) + 5, y - 1),
        color: ink,
      );
      cum = end;
    }
    canvas.drawLine(
      Offset(x(needed), 16),
      Offset(x(needed), bottom),
      Paint()
        ..color = ink
        ..strokeWidth = bitsMarkStroke,
    );
    _text(
      canvas,
      tr.reviewPlotNeeded(needed.toStringAsFixed(2)),
      Offset(x(needed) - 4, 2),
      color: ink,
      right: true,
    );
  }

  @override
  bool shouldRepaint(WaterfallPainter old) =>
      old.steps != steps || old.needed != needed || old.current != current;
}

/// The last try: nothing is left to learn, so the words that fit the clues are
/// all equally likely and the plot says so: one column each, all as tall as
/// the chance, 1 in N.
class EqualChancePlot extends StatelessWidget {
  const EqualChancePlot({
    super.key,
    required this.fitting,
    required this.guessAt,
    required this.luck,
    required this.winChance,
    this.chances,
    this.theirName,
    this.showLuck = true,
  });

  /// False where the replies had no chance in them: no luck line.
  final bool showLuck;

  /// The friend whose guess this is, when it is not the player's own.
  final String? theirName;

  /// How many words fit the clues, and where the guess is among them (-1 if
  /// it does not fit).
  final int fitting;
  final int guessAt;

  /// The chance of each word that fits, in the order of the list, when they
  /// are not equal (null: every word is as likely as the next).
  final List<double>? chances;

  /// The luck of the last try: its chance, not a pool.
  final double luck;

  /// The chance the guess had of winning, which the luck is worked out from (an
  /// equation's reorderings count with it).
  final double winChance;

  static const _listed = 40;

  String _wasOne(String luck, String n, String chance) => theirName == null
      ? tr.reviewLuckWasOne(luck, n, chance)
      : tr.reviewLuckWasOneTheirs(luck, n, chance, theirName!);

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final ch = chances;
    final chance = winChance * 100;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Caption(ch == null ? tr.reviewFitAsLikely : tr.reviewFitByLikely),
        const SizedBox(height: 8),
        SizedBox(
          height: 56,
          width: double.infinity,
          child: CustomPaint(
            key: const ValueKey('chance-plot'),
            painter: EqualChancePainter(
              fitting,
              guessAt,
              chances: ch,
              base: c.onSurface.withValues(alpha: .3),
              yours: c.primary,
              axis: c.outlineVariant,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          lastTryLine,
          key: const ValueKey('chance-caption'),
          style: const TextStyle(fontSize: 13, height: 1.4),
        ),
        const SizedBox(height: 6),
        if (showLuck)
          metricLine(
            context,
            guessAt >= 0
                ? _wasOne(
                    signedLuck(luck),
                    _n(fitting),
                    chance < 10
                        ? chance.toStringAsFixed(1)
                        : '${chance.round()}',
                  )
                : theirName == null
                ? tr.reviewLuckNoFit
                : tr.reviewLuckNoFitTheirs(theirName!),
            'luck',
            key: const ValueKey('chance-luck'),
            style: const TextStyle(fontSize: 13, height: 1.4),
          ),
        reviewLink(WikiPage.skillLuckRisk, label: tr.reviewHowSkillLuckRisk),
      ],
    );
  }
}

class EqualChancePainter extends CustomPainter {
  EqualChancePainter(
    this.count,
    this.guessAt, {
    this.chances,
    required this.base,
    required this.yours,
    required this.axis,
  });
  final int count, guessAt;
  final List<double>? chances;
  final Color base, yours, axis;

  @override
  void paint(Canvas canvas, Size size) {
    if (count == 0) return;
    final h = size.height * .75;
    canvas.drawLine(
      Offset(0, size.height),
      Offset(size.width, size.height),
      Paint()..color = axis,
    );
    final shown = min(count, EqualChancePlot._listed);
    final slot = size.width / shown;
    if (slot >= 3) {
      for (var i = 0; i < shown; i++) {
        final ch = chances;
        final hi = ch == null || ch.isEmpty
            ? h
            : max(2.0, ch[i] / ch.first * h);
        canvas.drawRect(
          Rect.fromLTWH(slot * i + slot * .1, size.height - hi, slot * .8, hi),
          Paint()..color = i == guessAt ? yours : base,
        );
      }
    } else {
      canvas.drawRect(
        Rect.fromLTWH(0, size.height - h, size.width, h),
        Paint()..color = base,
      );
    }
  }

  @override
  bool shouldRepaint(EqualChancePainter old) =>
      old.count != count || old.guessAt != guessAt;
}
