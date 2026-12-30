import 'dart:math' show max, min;

import 'package:flutter/material.dart';

import 'analysis.dart';
import 'app_log.dart';
import 'tonal.dart';
import 'ui.dart';
import 'tiles/ids.dart' show cyrillicFallback, monoFont;

/// The colour of each line: skill, luck and risk, from the scheme.
Map<PeriodSeries, Color> seriesColors(ColorScheme c) => {
  PeriodSeries.skill: skillColor(c),
  PeriodSeries.luck: luckColor(c),
  PeriodSeries.risk: riskColor(c),
};

/// How a line is told apart from the others with the colour-blind setting on:
/// by its stroke, and by the shape of its lone and picked points.
enum LineStyle { solid, dashed, dotted }

/// The style of each series with the colour-blind setting on.
LineStyle lineStyleOf(PeriodSeries s) => switch (s) {
  PeriodSeries.skill => LineStyle.solid,
  PeriodSeries.luck => LineStyle.dashed,
  PeriodSeries.risk => LineStyle.dotted,
};

/// Draws [path] in [style]. A style that cannot be worked out falls back to a
/// solid line, so the chart is still there.
void _strokeStyled(Canvas canvas, Path path, Paint line, LineStyle style) {
  if (style == LineStyle.solid) {
    canvas.drawPath(path, line);
    return;
  }
  try {
    final dot = Paint()..color = line.color;
    for (final m in path.computeMetrics()) {
      if (style == LineStyle.dashed) {
        for (var at = 0.0; at < m.length; at += 10) {
          canvas.drawPath(m.extractPath(at, min(at + 6, m.length)), line);
        }
      } else {
        for (var at = 0.0; at <= m.length; at += 4.5) {
          final t = m.getTangentForOffset(at);
          if (t != null) canvas.drawCircle(t.position, 1.2, dot);
        }
      }
    }
  } catch (e) {
    appLog.w('chart', 'could not style a line ${e.runtimeType}');
    canvas.drawPath(path, line);
  }
}

/// A point of the series drawn in [style]: a circle, a square or a diamond.
void _drawPoint(Canvas canvas, Offset at, double r, Paint paint, LineStyle s) {
  switch (s) {
    case LineStyle.solid:
      canvas.drawCircle(at, r, paint);
    case LineStyle.dashed:
      canvas.drawRect(Rect.fromCircle(center: at, radius: r * .9), paint);
    case LineStyle.dotted:
      final d = r * 1.3;
      canvas.drawPath(
        Path()
          ..moveTo(at.dx, at.dy - d)
          ..lineTo(at.dx + d, at.dy)
          ..lineTo(at.dx, at.dy + d)
          ..lineTo(at.dx - d, at.dy)
          ..close(),
        paint,
      );
  }
}

/// A short piece of a line with its point, for the legend.
class LineSample extends StatelessWidget {
  const LineSample({super.key, required this.style, required this.color});

  final LineStyle style;
  final Color color;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: const Size(22, 10), painter: _SamplePainter(this));
}

class _SamplePainter extends CustomPainter {
  _SamplePainter(this.sample);
  final LineSample sample;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final line = Paint()
      ..color = sample.color
      ..strokeWidth = 1.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    _strokeStyled(
      canvas,
      Path()
        ..moveTo(0, y)
        ..lineTo(max(0, size.width - 8), y),
      line,
      sample.style,
    );
    _drawPoint(
      canvas,
      Offset(size.width - 3, y),
      3,
      Paint()..color = sample.color,
      sample.style,
    );
  }

  @override
  bool shouldRepaint(_SamplePainter old) =>
      old.sample.style != sample.style || old.sample.color != sample.color;
}

/// How skill, luck and risk changed over the periods (50 weeks or months,
/// oldest first), a line for each of the [shown], on one axis from 0 to 100.
/// Luck is drawn about the middle (a faint line marks a luck of 0%). A period
/// with nothing to show breaks the line, and a period alone is a dot, so a
/// quiet stretch is seen as one. The [selected] period is picked out, and
/// tapping or dragging along the chart picks another. With the colour-blind
/// setting on the lines also differ in style ([lineStyleOf]), and only a lone
/// period and the selected one have a point, so the style stays visible.
class PeriodChart extends StatelessWidget {
  const PeriodChart({
    super.key,
    required this.periods,
    required this.shown,
    required this.selected,
    required this.onSelect,
    this.height = 120,
  });

  final List<Period> periods;
  final Set<PeriodSeries> shown;
  final int selected;
  final ValueChanged<int> onSelect;
  final double height;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    final colors = seriesColors(c);
    return LayoutBuilder(
      builder: (context, box) {
        void pick(Offset at) {
          if (periods.isEmpty || box.maxWidth <= _ChartPainter.axis) return;
          final plotW = box.maxWidth - _ChartPainter.axis;
          final i = ((at.dx - _ChartPainter.axis) / plotW * periods.length)
              .floor();
          onSelect(i.clamp(0, periods.length - 1));
        }

        return GestureDetector(
          key: const ValueKey('period-chart'),
          behavior: HitTestBehavior.opaque,
          onTapDown: (d) => pick(d.localPosition),
          onHorizontalDragUpdate: (d) => pick(d.localPosition),
          child: CustomPaint(
            size: Size(box.maxWidth, height),
            painter: _ChartPainter(
              lines: {
                for (final s in PeriodSeries.values)
                  if (shown.contains(s))
                    s: [for (final p in periods) s.plot(p.stats)],
              },
              colors: colors,
              styled: isColourBlind(c),
              selected: selected,
              grid: c.outlineVariant,
              base: c.outline,
              label: c.onSurface.withValues(alpha: .6),
              font: DefaultTextStyle.of(context).style.fontFamily,
            ),
          ),
        );
      },
    );
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.lines,
    required this.colors,
    required this.styled,
    required this.selected,
    required this.grid,
    required this.base,
    required this.label,
    required this.font,
  });

  /// Room at the left for the numbers of the axis.
  static const axis = 28.0;

  /// Per line, its value at each period (0 to 100, null for none).
  final Map<PeriodSeries, List<double?>> lines;
  final Map<PeriodSeries, Color> colors;

  /// Whether the lines differ in style as well as colour.
  final bool styled;
  final int selected;
  final Color grid, base, label;
  final String? font;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 8.0, bottom = 6.0;
    final plotW = size.width - axis;
    final plotH = size.height - top - bottom;
    double y(double v) => top + plotH * (1 - v / 100);

    // the axis: 0, 50 (also a luck of 0%) and 100
    for (final v in const [0.0, 50.0, 100.0]) {
      canvas.drawLine(
        Offset(axis, y(v)),
        Offset(size.width, y(v)),
        Paint()
          ..color = v == 0 ? base : grid
          ..strokeWidth = 1,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: v.round().toString(),
          style: TextStyle(
            fontSize: captionSize,
            color: label,
            fontFamily: font,
            fontFamilyFallback: const [cyrillicFallback, monoFont],
            fontFeatures: tabularFigures,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(axis - tp.width - 4, y(v) - tp.height / 2));
    }

    final n = lines.values.isEmpty ? 0 : lines.values.first.length;
    if (n == 0) return;
    final slot = plotW / n;
    double x(int i) => axis + slot * (i + .5);

    // the picked period: a line down through every series
    canvas.drawLine(
      Offset(x(selected), top),
      Offset(x(selected), top + plotH),
      Paint()
        ..color = base
        ..strokeWidth = 1,
    );

    for (final e in lines.entries) {
      final color = colors[e.key]!;
      final values = e.value;
      final style = styled ? lineStyleOf(e.key) : LineStyle.solid;
      final line = Paint()
        ..color = color
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round
        ..style = PaintingStyle.stroke;
      // a run of consecutive periods with something to show is one stroke; a
      // gap breaks it
      Path? run;
      for (var i = 0; i < n; i++) {
        final v = values[i];
        if (v == null) {
          if (run != null) _strokeStyled(canvas, run, line, style);
          run = null;
          continue;
        }
        if (run == null) {
          run = Path()..moveTo(x(i), y(v));
        } else {
          run.lineTo(x(i), y(v));
        }
      }
      if (run != null) _strokeStyled(canvas, run, line, style);
      // a dot at each, so a period on its own is not lost, a bigger one at the
      // picked period. Styled lines keep only the lone and picked ones: a dot
      // at every period would hide the dashes
      for (var i = 0; i < n; i++) {
        final v = values[i];
        if (v == null) continue;
        final lone =
            (i == 0 || values[i - 1] == null) &&
            (i == n - 1 || values[i + 1] == null);
        if (styled && !lone && i != selected) continue;
        _drawPoint(
          canvas,
          Offset(x(i), y(v)),
          i == selected ? 3.5 : (styled ? 2.5 : 1.8),
          Paint()..color = color,
          style,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.lines.toString() != lines.toString() ||
      old.selected != selected ||
      old.styled != styled ||
      old.colors.toString() != colors.toString();
}
