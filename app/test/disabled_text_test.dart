import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/diy_controls.dart';
import 'package:lexodle/stepper_choice.dart';
import 'package:lexodle/main.dart' show buildTheme;
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui_kit.dart';

/// The words of a control that is off read at 3:1 at least (#307).
double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

/// The ink of the text [s] as painted: its colour over [ground], faded by
/// every [Opacity] above it.
Color _ink(WidgetTester t, String s, Color ground) {
  final text = find.text(s);
  var color = t
      .widget<RichText>(
        find.descendant(of: text, matching: find.byType(RichText)),
      )
      .text
      .style!
      .color!;
  for (final o in t.widgetList<Opacity>(
    find.ancestor(of: text, matching: find.byType(Opacity)),
  )) {
    color = color.withValues(alpha: color.a * o.opacity);
  }
  return Color.alphaBlend(color, ground);
}

void main() {
  for (final b in Brightness.values) {
    Future<ColorScheme> show(WidgetTester t, Widget child) async {
      await t.pumpWidget(
        MaterialApp(
          theme: buildTheme(b),
          home: Scaffold(
            body: Center(child: SizedBox(width: 320, child: child)),
          ),
        ),
      );
      return buildTheme(b).colorScheme;
    }

    void reads(WidgetTester t, List<String> words, Color ground) {
      for (final w in words) {
        expect(
          _contrast(_ink(t, w, ground), ground),
          greaterThanOrEqualTo(3),
          reason: w,
        );
      }
    }

    const items = [(1, 'one', 'first'), (2, 'two', '')];

    testWidgets('sliders that are off, ${b.name}', (t) async {
      for (final slider in [
        LineSlider<int>(
          title: 'hearts',
          items: items,
          selected: 1,
          enabled: false,
          onChanged: (_) {},
        ),
        DotSlider<int>(
          title: 'hearts',
          items: items,
          selected: 1,
          enabled: false,
          onChanged: (_) {},
        ),
      ]) {
        final c = await show(t, slider);
        reads(t, ['hearts', 'one', 'first'], c.surface);
      }
    });

    testWidgets('a stepper that is off, ${b.name}', (t) async {
      for (final inside in [false, true]) {
        final c = await show(
          t,
          StepperChoice<int>(
            compact: !inside,
            inside: inside,
            caption: 'helper',
            off: true,
            items: inside ? const [(1, 'one', null)] : items,
            selected: 1,
            onChanged: (_) {},
          ),
        );
        final tones = buildTheme(b).extension<AppTones>()!;
        for (final ground in [c.surface, tones.s1]) {
          reads(t, ['helper', 'one', if (!inside) 'first'], ground);
        }
      }
    });
  }
}
