import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/gesture_tips.dart';
import 'package:lexodle/help.dart';
import 'package:lexodle/hint_pick.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/learn_guide.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/tonal.dart';
import 'package:lexodle/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (max(x, y) + .05) / (min(x, y) + .05);
}

/// Colour vision simulated on linear sRGB (Machado et al. 2009, severity 1).
const _vision = {
  'normal': [
    [1.0, 0.0, 0.0],
    [0.0, 1.0, 0.0],
    [0.0, 0.0, 1.0],
  ],
  'deutan': [
    [0.367322, 0.860646, -0.227968],
    [0.280085, 0.672501, 0.047413],
    [-0.011820, 0.042940, 0.968881],
  ],
  'protan': [
    [0.152286, 1.052583, -0.204868],
    [0.114503, 0.786281, 0.099216],
    [-0.003882, -0.048116, 1.051998],
  ],
  'tritan': [
    [1.255528, -0.076749, -0.178779],
    [-0.078411, 0.930809, 0.147602],
    [0.004733, 0.691367, 0.303900],
  ],
};

List<double> _oklab(Color c, List<List<double>> m) {
  double lin(double v) =>
      v <= .04045 ? v / 12.92 : pow((v + .055) / 1.055, 2.4).toDouble();
  final rgb = [lin(c.r), lin(c.g), lin(c.b)];
  final [r, g, b] = [
    for (final k in m)
      (k[0] * rgb[0] + k[1] * rgb[1] + k[2] * rgb[2]).clamp(0.0, 1.0),
  ];
  double root(double v) => pow(v, 1 / 3).toDouble();
  final l = root(.4122214708 * r + .5363325363 * g + .0514459929 * b);
  final n = root(.2119034982 * r + .6806995451 * g + .1073969566 * b);
  final s = root(.0883024619 * r + .2817188376 * g + .6299787005 * b);
  return [
    .2104542553 * l + .7936177850 * n - .0040720468 * s,
    1.9779984951 * l - 2.4285922050 * n + .4505937099 * s,
    .0259040371 * l + .7827717662 * n - .8086757660 * s,
  ];
}

/// How far apart two colours are: the OKLab distance, times 100.
double _distance(Color a, Color b, List<List<double>> m) {
  final p = _oklab(a, m), q = _oklab(b, m);
  return 100 *
      sqrt(
        [for (var i = 0; i < 3; i++) pow(p[i] - q[i], 2)]
            .reduce((x, y) => x + y),
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    appState.colourVision = ColourVision.off;
  });
  tearDown(() => appState.colourVision = ColourVision.off);

  final bar = find.byKey(const ValueKey('mark-bar'));
  final ring = find.byKey(const ValueKey('mark-ring'));

  group('the colours', () {
    for (final g in Ground.values) {
      for (final contrast in [false, true]) {
        final off = schemeOf(g, contrast: contrast);
        final on = schemeOf(
          g,
          contrast: contrast,
          vision: ColourVision.deuteranopia,
        );
        final name = '${g.name}${contrast ? ', high contrast' : ''}';

        test('$name: only the two coloured places change', () {
          expect(isColourBlind(off), isFalse);
          expect(isColourBlind(on), isTrue);
          final cream = g == Ground.cream;
          expect(
            markColors(on, Mark.correct).$1,
            Color(cream ? 0xFF4C7FD3 : 0xFF3AC7FF),
          );
          expect(
            markColors(on, Mark.present).$1,
            Color(cream ? 0xFF894C06 : 0xFFFCCA20),
          );
          expect(markColors(off, Mark.correct), (
            off.secondary,
            off.onSecondary,
          ));
          expect(markColors(on, Mark.absent), markColors(off, Mark.absent));
          // the greens that are not tiles stay
          expect(on.secondary, off.secondary);
          expect(on.secondaryContainer, off.secondaryContainer);
        });

        test('$name: every vision\'s tiles read', () {
          for (final v in ColourVision.values) {
            if (v == ColourVision.off) continue;
            final c = schemeOf(g, contrast: contrast, vision: v);
            for (final m in [Mark.correct, Mark.present]) {
              final (fill, ink) = markColors(c, m);
              expect(_contrast(fill, c.surface), greaterThanOrEqualTo(3));
              expect(_contrast(ink, fill), greaterThanOrEqualTo(4.5));
            }
          }
        });

        test('$name: the tiles read against the page and under a letter', () {
          final (right, onRight) = markColors(on, Mark.correct);
          final (wrong, onWrong) = markColors(on, Mark.present);
          expect(_contrast(right, on.surface), greaterThanOrEqualTo(3));
          expect(_contrast(wrong, on.surface), greaterThanOrEqualTo(3));
          expect(_contrast(onRight, right), greaterThanOrEqualTo(4.5));
          expect(_contrast(onWrong, wrong), greaterThanOrEqualTo(4.5));
        });

        test('$name: right and wrong place are apart in every vision', () {
          final right = markColors(on, Mark.correct).$1;
          final wrong = markColors(on, Mark.present).$1;
          for (final e in _vision.entries) {
            expect(
              _distance(right, wrong, e.value),
              greaterThanOrEqualTo(20),
              reason: e.key,
            );
          }
        });
      }
    }

    test(
      'the yellow of the cream ground is dark enough, the others as ever',
      () {
        for (final contrast in [false, true]) {
          final c = schemeOf(Ground.cream, contrast: contrast);
          final (wrong, letter) = markColors(c, Mark.present);
          expect(wrong, contrast ? strongYellow.$2 : Tonal.yellow(60));
          if (!contrast) {
            expect(c.tertiary, wrong);
            expect(letter, c.onSurface);
          }
          expect(_contrast(letter, wrong), greaterThanOrEqualTo(4.5));
          // the green it stands beside when the setting is off
          final right = markColors(c, Mark.correct).$1;
          expect(_distance(right, wrong, _vision['normal']!), greaterThan(20));
          for (final e in _vision.entries) {
            expect(
              _distance(right, wrong, e.value),
              greaterThan(17),
              reason: e.key,
            );
          }
          for (final g in [Ground.black, Ground.night]) {
            final d = schemeOf(g, contrast: contrast);
            final (fill, ink) = markColors(d, Mark.present);
            expect(fill, contrast ? strongYellow.$1 : Tonal.yellow(85));
            if (!contrast) expect(ink, d.surface);
            expect(_contrast(ink, fill), greaterThanOrEqualTo(4.5));
          }
        }
      },
    );

    test('the change of theme keeps the setting on every frame', () {
      final dark = schemeOf(Ground.night, vision: ColourVision.deuteranopia);
      final light = schemeOf(Ground.cream, vision: ColourVision.deuteranopia);
      expect(isColourBlind(ColorScheme.lerp(dark, light, .4)), isTrue);
      final d = schemeOf(Ground.night), l = schemeOf(Ground.cream);
      expect(isColourBlind(ColorScheme.lerp(d, l, .4)), isFalse);
    });

    test('a scheme that is not the app\'s own never has it on', () {
      expect(isColourBlind(ThemeData().colorScheme), isFalse);
      expect(
        isColourBlind(ColorScheme.fromSeed(seedColor: Tonal.pink(40))),
        isFalse,
      );
    });
  });

  test('the help and the tips name what a colour means, not the colour', () {
    final colour = RegExp(r'\b(greens?|yellows?)\b');
    for (final m in GameMode.standard) {
      expect(m.sub, isNot(contains(colour)));
      for (final s in [...modeHelp(m, daily: true), ...modeGuide(m)]) {
        for (final line in [s.heading, ...s.lines]) {
          expect(line, isNot(contains(colour)));
        }
      }
    }
    for (final g in Gesture.values) {
      for (final blind in [false, true]) {
        expect(tipText(g, blind: blind), isNot(contains(colour)));
      }
    }
  });

  group('the setting', () {
    test('is off at first, kept, and comes back', () async {
      await appState.load();
      expect(appState.colourBlind, isFalse);
      appState.setColourVision(ColourVision.deuteranopia);
      final p = await SharedPreferences.getInstance();
      expect(p.getBool('colourBlind'), isTrue);
      appState.colourVision = ColourVision.off;
      await appState.load();
      expect(appState.colourBlind, isTrue);
    });

    test('is in a backup, checked, and restored', () async {
      await appState.load();
      appState.setColourVision(ColourVision.deuteranopia);
      final b = parseBackup(backupToText(appState));
      expect(b.settings['colourBlind'], isTrue);
      appState.setColourVision(ColourVision.off);
      appState.restore(
        settings: b.settings,
        stats: b.stats,
        ach: b.achievements,
      );
      expect(appState.colourBlind, isTrue);
      final p = await SharedPreferences.getInstance();
      expect(p.getBool('colourBlind'), isTrue);
      // a file from before the setting leaves it as it is
      appState.restore(settings: const {}, stats: b.stats, ach: b.achievements);
      expect(appState.colourBlind, isTrue);
    });

    testWidgets('its swiper turns the theme and has a preview', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 2600));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await appState.load();
      await tester.pumpWidget(const LexodleApp(initialRoute: Routes.settings));
      await tester.pumpAndSettle();
      final title = find.text('colour-blind tiles');
      expect(title, findsOneWidget);
      expect(
        tester.getTopLeft(title).dy,
        greaterThan(tester.getTopLeft(find.text('high contrast')).dy),
      );
      final row = find.byKey(const ValueKey('vision-preview'));
      Finder within(Finder f) => find.descendant(of: row, matching: f);
      expect(within(bar), findsNothing);
      expect(within(ring), findsNothing);
      await tester.tap(find.byKey(const ValueKey('vision-next')));
      await tester.pumpAndSettle();
      expect(appState.colourVision, ColourVision.deuteranopia);
      final c = Theme.of(tester.element(title)).colorScheme;
      expect(isColourBlind(c), isTrue);
      expect(within(bar), findsOneWidget);
      expect(within(ring), findsOneWidget);
      // and the preview of the squished boards, two of two rows, has them now
      await tester.tap(find.byKey(const ValueKey('settings-row-squish')));
      await tester.pumpAndSettle();
      // (the tiles row's tile has one too)
      expect(bar, findsNWidgets(1 + 4 + 1));
      expect(ring, findsNWidgets(1 + 4));
      expect(tester.takeException(), isNull);
    });
  });

  group('the marks', () {
    Future<void> show(WidgetTester tester, Widget w, {bool on = true}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(
              Brightness.dark,
              vision: on ? ColourVision.deuteranopia : ColourVision.off,
            ),
            home: Scaffold(body: Center(child: w)),
          ),
        );

    /// Where the ink of the letter [ch] can be: from the top of a capital to the
    /// foot of a g, and as wide as the letter. (JetBrains Mono sits .36 of its
    /// size under the middle of its line and goes .21 further down.)
    Rect ink(WidgetTester tester, String ch, {double line = 1.32}) {
      final f = find.text(ch);
      final size = tester.widget<Text>(f).style!.fontSize!;
      final at = tester.getCenter(f);
      final base = at.dy + size * .36 * line / 1.32;
      return Rect.fromLTRB(
        at.dx - size * .3,
        base - size * .73,
        at.dx + size * .3,
        base + size * .21,
      );
    }

    testWidgets('a bar for the right place, a ring for the wrong one', (
      tester,
    ) async {
      for (final size in [13.0, 16.0, 22.0, 26.0, 36.0, 44.0, 56.0]) {
        for (final (mark, own, other) in [
          (Mark.correct, bar, ring),
          (Mark.present, ring, bar),
        ]) {
          await show(tester, MarkTile('g', mark: mark, size: size));
          expect(own, findsOneWidget);
          expect(other, findsNothing);
          final tile = tester.getRect(find.byType(MarkTile));
          final m = tester.getRect(own), letter = ink(tester, 'g');
          expect(m.center.dx, moreOrLessEquals(tile.center.dx, epsilon: .01));
          expect(m.top, greaterThan(letter.bottom), reason: '$size $mark');
          expect(m.bottom, lessThan(tile.bottom), reason: '$size $mark');
          expect(letter.top, greaterThan(tile.top), reason: '$size $mark');
          expect(m.shortestSide, greaterThanOrEqualTo(1.5));
        }
      }
      // a large tile's letter does not move
      await show(tester, const MarkTile('g', mark: Mark.present, size: 56));
      expect(
        tester.getCenter(find.text('g')),
        tester.getCenter(find.byType(MarkTile)),
      );
    });

    testWidgets('the letters of a row stay on one line', (tester) async {
      await show(
        tester,
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            MarkTile('a', mark: Mark.correct, size: 16),
            MarkTile('b', mark: Mark.present, size: 16),
            MarkTile('c', mark: Mark.absent, size: 16),
            MarkTile('d', mark: Mark.present, size: 16, missed: true),
          ],
        ),
      );
      expect({
        for (final l in 'abcd'.split('')) tester.getCenter(find.text(l)).dy,
      }, hasLength(1));
    });

    testWidgets('the squished strips carry them, clear of the letter', (
      tester,
    ) async {
      for (final width in [10.0, 13.0, 17.0, 19.0, 22.0, 29.0, 40.0]) {
        for (final (mark, own) in [(Mark.correct, bar), (Mark.present, ring)]) {
          await show(
            tester,
            MarkTile('g', mark: mark, size: width, squished: true),
          );
          expect(own, findsOneWidget);
          final strip = tester.getRect(find.byType(MarkTile));
          expect(strip.height, MarkTile.squishedHeight);
          final m = tester.getRect(own), letter = ink(tester, 'g', line: 1);
          expect(m.overlaps(letter), isFalse, reason: '$width $mark');
          expect(strip.expandToInclude(m), strip, reason: '$width $mark');
          expect(strip.top, lessThanOrEqualTo(letter.top));
        }
      }
    });

    testWidgets('the counts of a blind game carry them', (tester) async {
      for (final size in [20.0, 26.0, 44.0]) {
        await show(tester, CountSquare(2, Mark.correct, size: size));
        expect(bar, findsOneWidget);
        expect(ring, findsNothing);
        expect(tester.getRect(bar).top, greaterThan(ink(tester, '2').bottom));
        await show(tester, CountSquare(0, Mark.present, size: size));
        expect(bar, findsNothing);
        expect(ring, findsOneWidget);
        expect(tester.getRect(ring).top, greaterThan(ink(tester, '0').bottom));
      }
    });

    testWidgets('the small squares and the chips of a legend carry them', (
      tester,
    ) async {
      for (final size in [12.0, 18.0]) {
        for (final (mark, own) in [(Mark.correct, bar), (Mark.present, ring)]) {
          await show(tester, MarkSquare(mark, size: size, radius: 2));
          expect(own, findsOneWidget);
          final square = tester.getRect(find.byType(MarkSquare));
          expect(square.size, Size(size, size));
          expect(tester.getCenter(own), square.center);
          expect(tester.getSize(own).longestSide, lessThan(size));
        }
      }
    });

    testWidgets('the square of a hint carries the one of what it gave', (
      tester,
    ) async {
      for (final (kind, own) in [
        (HintKind.green, bar),
        (HintKind.yellow, ring),
      ]) {
        final line = HintEndLine(HintGroup(0, kind, [HintPick(kind, 'b')]));
        await show(tester, line);
        await tester.pumpAndSettle();
        expect(own, findsOneWidget);
        await show(tester, line, on: false);
        await tester.pumpAndSettle();
        expect(own, findsNothing);
      }
    });

    testWidgets('none on a grey or empty tile, or anywhere when off', (
      tester,
    ) async {
      for (final (w, on) in const [
        (MarkTile('a', mark: Mark.absent, size: 56), true),
        (MarkTile('a', mark: Mark.absent, size: 29, squished: true), true),
        (MarkTile('a', size: 56), true),
        (MarkTile('', size: 29, squished: true), true),
        (MarkSquare(Mark.absent, size: 12, radius: 2), true),
        (MarkTile('a', mark: Mark.correct, size: 56), false),
        (MarkTile('a', mark: Mark.present, size: 56), false),
        (MarkTile('a', mark: Mark.present, size: 16), false),
        (MarkTile('a', mark: Mark.correct, size: 29, squished: true), false),
        (MarkTile('a', mark: Mark.present, size: 12, squished: true), false),
        (CountSquare(2, Mark.correct, size: 26), false),
        (CountSquare(2, Mark.present, size: 26), false),
        (MarkSquare(Mark.correct, size: 12, radius: 2), false),
        (MarkSquare(Mark.present, size: 18, radius: 4), false),
      ]) {
        await show(tester, w, on: on);
        await tester.pumpAndSettle();
        expect(bar, findsNothing);
        expect(ring, findsNothing);
        // and with it off a letter is where it was, at the size it was
        final letter = find.byType(Text);
        if (on || letter.evaluate().isEmpty) continue;
        expect(tester.getCenter(letter), tester.getCenter(find.byWidget(w)));
        if (w is MarkTile && w.squished == true) {
          expect(tester.widget<Text>(letter).style!.fontSize, captionSize);
        }
      }
    });

    testWidgets('the parts of a quartet key and the fills of a chance key', (
      tester,
    ) async {
      Widget keys() => LetterKeyboard(
        letters: 'abcdefghijklmnopqrstuvwxyz'.split('').toSet(),
        quadMarks: const {
          'q': [Mark.correct, Mark.present, Mark.absent, null],
          'm': [Mark.present, Mark.correct, Mark.correct, Mark.present],
        },
        chances: const {
          'a': (.4, .4),
          'd': (.02, .02),
          'f': (0, .6),
          'k': (.7, 0),
        },
        onLetter: (_) {},
        onEnter: () {},
        onBack: () {},
      );
      await tester.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await show(tester, keys());
      Finder on(String l, Finder mark) => find.descendant(
        of: find
            .ancestor(of: find.text(l), matching: find.byType(InkWell))
            .first,
        matching: mark,
      );
      for (final (l, bars, rings) in const [
        ('q', 1, 1),
        ('m', 2, 2),
        ('a', 1, 1),
        // a sliver has no room for a mark
        ('d', 0, 0),
        ('f', 0, 1),
        ('k', 1, 0),
      ]) {
        expect(on(l, bar), findsNWidgets(bars), reason: l);
        expect(on(l, ring), findsNWidgets(rings), reason: l);
        final letter = ink(tester, l);
        for (final e in [...on(l, bar).evaluate(), ...on(l, ring).evaluate()]) {
          final m = tester.getRect(find.byWidget(e.widget));
          expect(m.overlaps(letter), isFalse, reason: l);
        }
      }
      // each in its own quarter, and each in its own fill
      final q = tester.getCenter(find.byKey(const ValueKey('quad-q')));
      expect(tester.getCenter(on('q', bar)).dx, lessThan(q.dx));
      expect(tester.getCenter(on('q', ring)).dx, greaterThan(q.dx));
      expect(tester.getCenter(on('q', ring)).dy, lessThan(q.dy));
      for (final (mark, fill) in [(bar, 'g'), (ring, 'y')]) {
        final box = tester.getRect(find.byKey(ValueKey('chance-$fill-a')));
        final m = tester.getRect(on('a', mark));
        expect(box.expandToInclude(m), box);
      }
      await show(tester, keys(), on: false);
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(ring, findsNothing);
    });

    testWidgets('the keys carry them too', (tester) async {
      Widget keys() => LetterKeyboard(
        letters: 'abcdefghijklmnopqrstuvwxyz'.split('').toSet(),
        marks: const {
          'a': Mark.correct,
          'u': Mark.correct,
          't': Mark.present,
          'e': Mark.absent,
        },
        onLetter: (_) {},
        onEnter: () {},
        onBack: () {},
      );
      await show(tester, keys());
      expect(bar, findsNWidgets(2));
      expect(ring, findsOneWidget);
      expect(tester.getSize(bar.first), const Size(14, 3));
      expect(tester.getSize(ring), const Size(6, 6));
      expect(
        tester.getCenter(ring).dx,
        moreOrLessEquals(tester.getCenter(find.text('t')).dx, epsilon: .6),
      );
      await show(tester, keys(), on: false);
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
      expect(ring, findsNothing);
    });
  });
}
