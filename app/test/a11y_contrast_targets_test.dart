import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart' show buildTheme;
import 'package:lexodle/place_info.dart';
import 'package:lexodle/settings_button.dart';
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/ui_kit.dart';

import 'support/fonts.dart';

double _lum(Color c) {
  double f(double v) =>
      v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
  return .2126 * f(c.r) + .7152 * f(c.g) + .0722 * f(c.b);
}

double _contrast(Color a, Color b) {
  final x = _lum(a), y = _lum(b);
  return (max(x, y) + .05) / (min(x, y) + .05);
}

Widget _app(Widget child, {bool dark = true}) => MaterialApp(
  theme: buildTheme(dark ? Brightness.dark : Brightness.light),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  setUpAll(loadAppFonts);

  group('contrast (#302, #307)', () {
    test('a grey tile letter reads at 4.5:1 on every ground', () {
      for (final g in Ground.values) {
        final (fill, fg) = markColors(schemeOf(g), Mark.absent);
        expect(_contrast(fg, fill), greaterThanOrEqualTo(4.5), reason: '$g');
      }
      // the tones of the mockup: n70 on n25 (5.36) and n40 on n85 (4.82)
      expect(
        markColors(schemeOf(Ground.night), Mark.absent).$2,
        Tonal.neutral(70),
      );
      expect(
        markColors(schemeOf(Ground.cream), Mark.absent).$2,
        Tonal.neutral(40),
      );
    });

    test('high contrast lifts the grey letter one tone more', () {
      for (final g in Ground.values) {
        final (fill, normal) = markColors(schemeOf(g), Mark.absent);
        final (hcFill, hc) = markColors(
          schemeOf(g, contrast: true),
          Mark.absent,
        );
        expect(hc, isNot(normal), reason: '$g');
        expect(
          _contrast(hc, hcFill),
          greaterThan(_contrast(normal, fill)),
          reason: '$g',
        );
      }
      expect(isHighContrast(schemeOf(Ground.night)), isFalse);
      expect(isHighContrast(schemeOf(Ground.cream, contrast: true)), isTrue);
    });

    test('a stepper arrow at an end reads at 3:1 on its box', () {
      for (final contrast in [false, true]) {
        for (final g in Ground.values) {
          final c = schemeOf(g, contrast: contrast);
          final t = AppTones.of(g, contrast: contrast);
          for (final ground in [c.surface, t.s1]) {
            expect(
              _contrast(disabledArrowColor(c), ground),
              greaterThanOrEqualTo(3),
              reason: '$g contrast $contrast',
            );
          }
        }
      }
    });
  });

  group('caption size (#342)', () {
    testWidgets('a caption is 13', (tester) async {
      await tester.pumpWidget(_app(const Caption('a caption')));
      final text = tester.widget<Text>(find.text('a caption'));
      expect(text.style!.fontSize, 13);
    });
  });

  group('touch targets (#319, #341)', () {
    const items = [
      ChoiceItem(value: 0, label: 'english'),
      // with a flag as wide as the pill's (14 high, 3:2)
      ChoiceItem(
        value: 1,
        label: 'nederlands',
        leading: SizedBox(width: 21, height: 14),
      ),
    ];

    testWidgets('the language pill: 48 high, 48 by 48 arrows', (tester) async {
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: pillWidth,
            child: ChoiceSlider<int>(
              id: 'lang',
              items: items,
              selected: 1,
              onChanged: (_) {},
              pill: true,
              dots: false,
            ),
          ),
        ),
      );
      expect(pillWidth, 228);
      expect(tester.getSize(find.byKey(const ValueKey('lang'))).height, 48);
      for (final k in ['lang-prev', 'lang-next']) {
        expect(
          tester.getSize(
            find
                .ancestor(
                  of: find.byKey(ValueKey(k)),
                  matching: find.byType(SizedBox),
                )
                .first,
          ),
          const Size(48, 48),
        );
      }
      // the longest name stays whole
      final name = tester.renderObject<RenderParagraph>(
        find.text('nederlands'),
      );
      expect(name.didExceedMaxLines, isFalse);
    });

    testWidgets('slider arrows are 48 by 48, the dots hidden from a reader', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        _app(
          SizedBox(
            width: 328,
            child: ChoiceSlider<int>(
              id: 'mode',
              items: items,
              selected: 0,
              onChanged: (_) {},
            ),
          ),
        ),
      );
      expect(
        tester.getSize(
          find
              .ancestor(
                of: find.byKey(const ValueKey('mode-prev')),
                matching: find.byType(SizedBox),
              )
              .first,
        ),
        const Size(48, 48),
      );
      expect(
        find.ancestor(
          of: find.byKey(const ValueKey('mode-dots')),
          matching: find.byType(ExcludeSemantics),
        ),
        findsOneWidget,
      );
      handle.dispose();
    });

    testWidgets('the settings cog is 48 round', (tester) async {
      await tester.pumpWidget(_app(const SettingsButton(floating: true)));
      expect(
        tester.getSize(
          find
              .ancestor(
                of: find.byKey(const ValueKey('settings-button')),
                matching: find.byType(Container),
              )
              .first,
        ),
        const Size(48, 48),
      );
    });

    testWidgets('the geography dot: 24, in a 48 wide area', (tester) async {
      const place = Place('egypt', 'Egypt', 'country', 'Egypt', 'Egypt');
      await tester.pumpWidget(
        _app(
          const SizedBox(
            width: placeArea,
            height: 62,
            child: PlaceDot(
              place,
              key: ValueKey('dot'),
              slot: placeSlot,
              below: 6,
            ),
          ),
        ),
      );
      expect(placeArea, 48);
      final area = tester.getRect(find.byKey(const ValueKey('dot')));
      expect(area.size, const Size(48, 62));
      final dot = tester.getRect(
        find
            .descendant(
              of: find.byKey(const ValueKey('dot')),
              matching: find.byType(Container),
            )
            .first,
      );
      expect(dot.size, const Size(24, 24));
      // centred in the 32 dp slot, on the tile above the gap
      expect(dot.center.dx - area.left, 16);
      expect(dot.center.dy - area.top, 28);
      // a touch in the page edge, far from the dot, opens the place
      await tester.tapAt(area.bottomRight - const Offset(2, 2));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('place-kind')), findsOneWidget);
    });
  });
}
