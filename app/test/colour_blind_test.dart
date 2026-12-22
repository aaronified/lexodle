import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/gesture_tips.dart';
import 'package:lexodle/help.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/learn_guide.dart';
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
    appState.colourBlind = false;
  });
  tearDown(() => appState.colourBlind = false);

  final bar = find.byKey(const ValueKey('mark-bar'));
  final ring = find.byKey(const ValueKey('mark-ring'));

  group('the colours', () {
    for (final g in Ground.values) {
      for (final contrast in [false, true]) {
        final off = schemeOf(g, contrast: contrast);
        final on = schemeOf(g, contrast: contrast, colourBlind: true);
        final name = '${g.name}${contrast ? ', high contrast' : ''}';

        test('$name: only the right place changes, and to blue', () {
          expect(isColourBlind(off), isFalse);
          expect(isColourBlind(on), isTrue);
          final (fill, _) = markColors(on, Mark.correct);
          expect(fill, Tonal.blue(g == Ground.cream ? 45 : 70));
          expect(markColors(off, Mark.correct), (
            off.secondary,
            off.onSecondary,
          ));
          for (final m in [Mark.present, Mark.absent]) {
            expect(markColors(on, m), markColors(off, m));
          }
          // the greens that are not tiles stay
          expect(on.secondary, off.secondary);
          expect(on.secondaryContainer, off.secondaryContainer);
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
          expect(wrong, Tonal.yellow(60));
          expect(c.tertiary, wrong);
          expect(letter, c.onSurface);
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
            expect(markColors(d, Mark.present), (Tonal.yellow(85), d.surface));
          }
        }
      },
    );

    test('the change of theme keeps the setting on every frame', () {
      final dark = schemeOf(Ground.night, colourBlind: true);
      final light = schemeOf(Ground.cream, colourBlind: true);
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
    for (final m in GameMode.values) {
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
      appState.setColourBlind(true);
      final p = await SharedPreferences.getInstance();
      expect(p.getBool('colourBlind'), isTrue);
      appState.colourBlind = false;
      await appState.load();
      expect(appState.colourBlind, isTrue);
    });

    test('is in a backup, checked, and restored', () async {
      await appState.load();
      appState.setColourBlind(true);
      final b = parseBackup(backupToText(appState));
      expect(b.settings['colourBlind'], isTrue);
      appState.setColourBlind(false);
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

    testWidgets('its switch, under look, turns the theme and has a preview', (
      tester,
    ) async {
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
      final off = find.byKey(const ValueKey('colourblind-preview-off'));
      final on = find.byKey(const ValueKey('colourblind-preview-on'));
      Finder within(Finder row, Finder f) =>
          find.descendant(of: row, matching: f);
      void previews() {
        expect(within(off, bar), findsNothing);
        expect(within(off, ring), findsNothing);
        expect(within(on, bar), findsOneWidget);
        expect(within(on, ring), findsOneWidget);
      }

      previews();
      await tester.tap(find.byKey(const ValueKey('colourblind-switch')));
      await tester.pumpAndSettle();
      expect(appState.colourBlind, isTrue);
      final c = Theme.of(tester.element(title)).colorScheme;
      expect(isColourBlind(c), isTrue);
      // the preview still shows both, whatever the setting
      previews();
      expect(tester.takeException(), isNull);
    });
  });

  group('the marks', () {
    Future<void> show(WidgetTester tester, Widget w, {bool on = true}) =>
        tester.pumpWidget(
          MaterialApp(
            theme: buildTheme(Brightness.dark, colourBlind: on),
            home: Scaffold(body: Center(child: w)),
          ),
        );

    testWidgets('a bar for the right place, a ring for the wrong one', (
      tester,
    ) async {
      for (final size in [16.0, 26.0, 56.0]) {
        await show(tester, MarkTile('a', mark: Mark.correct, size: size));
        expect(bar, findsOneWidget);
        expect(ring, findsNothing);
        final tile = tester.getRect(find.byType(MarkTile));
        final b = tester.getRect(bar);
        expect(b.width, moreOrLessEquals(size * .42, epsilon: .01));
        expect(b.center.dx, moreOrLessEquals(tile.center.dx, epsilon: .01));
        expect(tile.bottom - b.bottom, moreOrLessEquals(size * .11));
        await show(tester, MarkTile('a', mark: Mark.present, size: size));
        expect(bar, findsNothing);
        expect(ring, findsOneWidget);
        expect(
          tester.getRect(ring).center.dx,
          moreOrLessEquals(tile.center.dx, epsilon: .01),
        );
      }
    });

    testWidgets('none on a grey or empty tile, a strip, a count, or when off', (
      tester,
    ) async {
      for (final (w, on) in const [
        (MarkTile('a', mark: Mark.absent, size: 56), true),
        (MarkTile('a', size: 56), true),
        (MarkTile('a', mark: Mark.correct, size: 40, squished: true), true),
        (MarkTile('2', mark: Mark.correct, size: 40, isCount: true), true),
        (MarkTile('a', mark: Mark.correct, size: 56), false),
        (MarkTile('a', mark: Mark.present, size: 56), false),
      ]) {
        await show(tester, w, on: on);
        await tester.pumpAndSettle();
        expect(bar, findsNothing);
        expect(ring, findsNothing);
      }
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
