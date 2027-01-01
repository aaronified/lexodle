import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/colour_vision.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  Widget board(Map<String, List<Mark?>> quad, Brightness b) => MaterialApp(
    theme: buildTheme(b),
    home: Scaffold(
      body: LetterKeyboard(
        letters: {'a', 'b', 'c', 'd'},
        quadMarks: quad,
        onLetter: (_) {},
        onEnter: () {},
        onBack: () {},
      ),
    ),
  );

  QuadPainter painter(WidgetTester tester, String letter) {
    final paint = tester.widget<CustomPaint>(
      find.byKey(ValueKey('quad-$letter')),
    );
    return paint.painter! as QuadPainter;
  }

  for (final b in Brightness.values) {
    testWidgets('a key is cut in four, one colour per board (${b.name})', (
      tester,
    ) async {
      await tester.pumpWidget(
        board({
          'a': [Mark.correct, Mark.present, Mark.absent, null],
          'b': [null, null, null, null],
        }, b),
      );
      final c = buildTheme(b).colorScheme;
      final p = painter(tester, 'a');
      expect(p.colors, [
        markColors(c, Mark.correct).$1,
        markColors(c, Mark.present).$1,
        markColors(c, Mark.absent).$1,
        null,
      ]);
      // a letter nothing has said anything about is an ordinary key
      expect(find.byKey(const ValueKey('quad-b')), findsNothing);
      expect(find.byKey(const ValueKey('quad-c')), findsNothing);
      // the letters are still all there
      for (final l in ['a', 'b', 'c', 'd']) {
        expect(find.text(l), findsOneWidget);
      }
    });
  }

  testWidgets('the four parts fill the key with no gap between them', (
    tester,
  ) async {
    await tester.pumpWidget(
      board({
        'a': [Mark.correct, Mark.correct, Mark.correct, Mark.correct],
      }, Brightness.dark),
    );
    final key = tester.getRect(find.byKey(const ValueKey('quad-a')));
    expect(key.width, greaterThan(20));
    expect(key.height, 46);
    // one painter covering the whole key, quarters of equal size
    final p = painter(tester, 'a');
    expect(p.colors.length, 4);
    expect(p.colors.toSet().length, 1);
  });

  testWidgets('a tap on a split key still types its letter', (tester) async {
    final typed = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(Brightness.dark),
        home: Scaffold(
          body: LetterKeyboard(
            letters: {'a', 'b'},
            quadMarks: {
              'a': [Mark.absent, null, null, null],
            },
            onLetter: typed.add,
            onEnter: () {},
            onBack: () {},
          ),
        ),
      ),
    );
    await tester.tap(find.text('a'));
    expect(typed, ['a']);
  });

  for (final b in Brightness.values) {
    testWidgets('the letter on a split key is ringed by shadow of the opposite '
        'colour, to read on any colour (${b.name})', (tester) async {
      await tester.pumpWidget(
        board({
          'a': [Mark.correct, Mark.present, Mark.present, Mark.correct],
        }, b),
      );
      final letter = tester.widget<Text>(find.text('a'));
      final style = letter.style!;
      expect(style.shadows!.length, greaterThanOrEqualTo(8));
      // all round the letter, not to one side
      final offsets = {for (final s in style.shadows!) s.offset};
      expect(offsets.any((o) => o.dx < 0), isTrue);
      expect(offsets.any((o) => o.dx > 0), isTrue);
      expect(offsets.any((o) => o.dy < 0), isTrue);
      expect(offsets.any((o) => o.dy > 0), isTrue);
      final halo = style.shadows!.first.color;
      expect(
        halo.computeLuminance() > .5,
        isNot(style.color!.computeLuminance() > .5),
        reason: 'the opposite of the letter',
      );
    });
  }

  group('duo', () {
    Widget duo(Map<String, List<Mark?>> marks, ThemeData theme) => MaterialApp(
      theme: theme,
      home: Scaffold(
        body: LetterKeyboard(
          letters: 'йцукенгшщзхъфывапролджэячсмитьбю'.split('').toSet(),
          quadMarks: marks,
          halves: true,
          onLetter: (_) {},
          onEnter: () {},
          onBack: () {},
          onBlank: () {},
        ),
      ),
    );
    const marks = {
      'й': [Mark.correct, Mark.absent],
      'щ': [Mark.present, Mark.correct],
      'у': [Mark.absent, Mark.absent],
      'к': [null, Mark.absent],
    };
    BoxDecoration half(WidgetTester t, String l, int i) =>
        t.widget<Container>(find.byKey(ValueKey('half-$l-$i'))).decoration!
            as BoxDecoration;

    for (final b in Brightness.values) {
      testWidgets('a half for each board on a tried letter (${b.name})', (
        t,
      ) async {
        final theme = buildTheme(b);
        final c = theme.colorScheme;
        await t.pumpWidget(duo(marks, theme));
        Color fill(Mark m) => markColors(c, m).$1;
        expect(half(t, 'й', 0).color, fill(Mark.correct));
        expect(half(t, 'й', 1).color, fill(Mark.absent));
        expect(half(t, 'щ', 0).color, fill(Mark.present));
        // a board that has said nothing leaves its half outlined
        expect(half(t, 'к', 0).color, isNull);
        expect(half(t, 'к', 0).border, isNotNull);
        // a tried letter is split, one not tried yet is the ordinary key
        expect(find.byKey(const ValueKey('half-й-0')), findsOneWidget);
        expect(find.byKey(const ValueKey('half-ц-0')), findsNothing);
        expect(find.byKey(const ValueKey('out-ц')), findsNothing);
        expect(find.text('ц'), findsOneWidget);
        expect(find.bySemanticsLabel('ц'), findsOneWidget);
        // the halves are as wide as each other, with a gap
        final left = t.getRect(find.byKey(const ValueKey('half-й-0')));
        final right = t.getRect(find.byKey(const ValueKey('half-й-1')));
        expect(left.width, closeTo(right.width, .01));
        expect(right.left - left.right, closeTo(2, .01));
        // out on both boards: one grey key
        expect(find.byKey(const ValueKey('half-у-0')), findsNothing);
        final out = t.widget<Container>(find.byKey(const ValueKey('out-у')));
        expect((out.decoration! as BoxDecoration).color, fill(Mark.absent));
        expect(
          t.widget<Text>(find.text('у')).style!.color,
          markColors(c, Mark.absent).$2,
        );
        // enter, delete and the space are not split
        expect(find.byKey(const ValueKey('half-_-0')), findsNothing);
      });
    }

    testWidgets('the letters fit the keys of a small phone, with the colour '
        'vision marks clear of them', (t) async {
      await t.binding.setSurfaceSize(const Size(360, 640));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(
        duo(
          marks,
          buildTheme(Brightness.dark, vision: ColourVision.deuteranopia),
        ),
      );
      expect(t.takeException(), isNull);
      final letter = t.getRect(find.text('щ'));
      final left = t.getRect(find.byKey(const ValueKey('half-щ-0')));
      final right = t.getRect(find.byKey(const ValueKey('half-щ-1')));
      expect(
        left.expandToInclude(right).expandToInclude(letter).width,
        closeTo(right.right - left.left, .01),
      );
      for (final (l, i, mark) in [
        ('щ', 0, 'mark-ring'),
        ('щ', 1, 'mark-bar'),
        ('й', 0, 'mark-bar'),
      ]) {
        final at = find.byKey(ValueKey('half-$l-$i'));
        final sign = find.descendant(
          of: at,
          matching: find.byKey(ValueKey(mark)),
        );
        expect(sign, findsOneWidget, reason: '$l $i');
        // (a text box is taller than its letter: from the middle down)
        expect(
          t.getRect(sign).top,
          greaterThan(t.getRect(find.text(l)).center.dy + 12),
        );
      }
    });
  });
}
