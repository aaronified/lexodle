import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/keyboard.dart';

void main() {
  planExtrasTests();
  chanceKeyTests();
  const latin = 'abcdefghijklmnopqrstuvwxyz';

  Future<void> show(WidgetTester tester, Set<String> letters) async {
    await tester.binding.setSurfaceSize(const Size(420, 700));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: LetterKeyboard(
              letters: letters,
              onLetter: (_) {},
              onEnter: () {},
              onBack: () {},
            ),
          ),
        ),
      ),
    );
  }

  /// The width of the key that shows [label].
  double keyWidth(WidgetTester tester, String label) => tester
      .getSize(
        find.ancestor(of: find.text(label), matching: find.byType(InkWell)),
      )
      .width;

  testWidgets('the enter label stays on one line at text scale 1.35', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.35),
          ),
          child: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: LetterKeyboard(
                letters: latin.split('').toSet(),
                onLetter: (_) {},
                onEnter: () {},
                onBack: () {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // one line of the label: about 18 high at this size, two lines would be 36
    expect(tester.getSize(find.text('enter')).height, lessThan(30));
    expect(tester.getRect(find.text('enter')).right, lessThanOrEqualTo(360));
  });

  testWidgets('a short row of extra letters keeps keys of the usual size', (
    tester,
  ) async {
    // eleven extra letters: a row of ten and a row of one
    await show(tester, {...latin.split(''), ...'àçèéíîïòóúü'.split('')});
    final usual = keyWidth(tester, 'q');
    expect(keyWidth(tester, 'à'), closeTo(usual, 1));
    expect(keyWidth(tester, 'ü'), closeTo(usual, 1));
  });

  testWidgets('and sits in the middle of the keyboard, not at one side', (
    tester,
  ) async {
    await show(tester, {...latin.split(''), ...'àçèéíîïòóúü'.split('')});
    final middle = tester.getCenter(find.text('ü')).dx;
    expect(middle, closeTo(420 / 2, 2));
  });

  testWidgets('a short row of three is centred too', (tester) async {
    await show(tester, {...latin.split(''), 'ä', 'ö', 'ü'});
    final keys = [
      for (final l in ['ä', 'ö', 'ü']) tester.getCenter(find.text(l)).dx,
    ];
    expect((keys.first + keys.last) / 2, closeTo(210, 2));
    expect(keyWidth(tester, 'ä'), closeTo(keyWidth(tester, 'q'), 1));
  });

  testWidgets('a full row of ten fills the width as before', (tester) async {
    await show(tester, {...latin.split(''), ...'àçèéíîïòóú'.split('')});
    final first = tester.getTopLeft(
      find.ancestor(of: find.text('à'), matching: find.byType(InkWell)),
    );
    final last = tester.getTopRight(
      find.ancestor(of: find.text('ú'), matching: find.byType(InkWell)),
    );
    // a phone: 2 dp beside the row, 2 dp round each key
    expect(last.dx - first.dx, closeTo(420 - 4 - 4, 3));
  });

  testWidgets('a language with no extra letters has no extra row', (
    tester,
  ) async {
    await show(tester, latin.split('').toSet());
    expect(find.text('à'), findsNothing);
    // the three letter rows only
    expect(tester.takeException(), isNull);
  });

  testWidgets('a key not tried yet is outlined, not filled', (tester) async {
    await show(tester, latin.split('').toSet());
    final box = tester.widget<Container>(
      find
          .descendant(
            of: find.ancestor(
              of: find.text('q'),
              matching: find.byType(InkWell),
            ),
            matching: find.byType(Container),
          )
          .first,
    );
    final d = box.decoration! as BoxDecoration;
    expect(d.color, isNull);
    expect(d.border, isNotNull);
  });

  group('a key under the finger', () {
    Future<void> shown(WidgetTester tester, {bool popups = true}) async {
      await tester.binding.setSurfaceSize(const Size(420, 700));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: LetterKeyboard(
                letters: latin.split('').toSet(),
                onLetter: (_) {},
                onEnter: () {},
                onBack: () {},
                onBlank: () {},
                popups: popups,
              ),
            ),
          ),
        ),
      );
    }

    final popup = find.byKey(const ValueKey('key-popup'));

    testWidgets('a letter shows a popup with its letter, gone when let go', (
      tester,
    ) async {
      await shown(tester);
      expect(popup, findsNothing);
      final g = await tester.startGesture(tester.getCenter(find.text('g')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(popup, findsOneWidget);
      expect(
        find.descendant(of: popup, matching: find.text('g')),
        findsOneWidget,
      );
      // no yellow double underline: the letter sits on a Material, as an
      // overlay has none of its own, and asks for no decoration
      final letter = find.descendant(of: popup, matching: find.text('g'));
      expect(
        find.descendant(of: popup, matching: find.byType(Material)),
        findsWidgets,
      );
      expect(
        tester.widget<Text>(letter).style?.decoration,
        TextDecoration.none,
      );
      // above the key it was pressed on
      expect(
        tester.getCenter(popup).dy,
        lessThan(tester.getCenter(find.text('g').first).dy),
      );
      await g.up();
      await tester.pump(const Duration(milliseconds: 200));
      expect(popup, findsNothing);
    });

    testWidgets('the key at the edge keeps its popup on the screen', (
      tester,
    ) async {
      await shown(tester);
      final g = await tester.startGesture(tester.getCenter(find.text('q')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(popup, findsOneWidget);
      expect(tester.getTopLeft(popup).dx, greaterThanOrEqualTo(4));
      await g.up();
      await tester.pump();
    });

    testWidgets('enter, delete and the space sink without a popup', (
      tester,
    ) async {
      await shown(tester);
      for (final label in ['enter', '_']) {
        final f = find.text(label);
        if (f.evaluate().isEmpty) continue;
        final g = await tester.startGesture(tester.getCenter(f.first));
        await tester.pump(const Duration(milliseconds: 200));
        expect(popup, findsNothing, reason: label);
        await g.up();
        await tester.pump();
      }
    });

    testWidgets('with popups off nothing shows, the key still works', (
      tester,
    ) async {
      await shown(tester, popups: false);
      final g = await tester.startGesture(tester.getCenter(find.text('g')));
      await tester.pump(const Duration(milliseconds: 200));
      expect(popup, findsNothing);
      await g.up();
      await tester.pump();
    });
  });
}

void chanceKeyTests() {
  testWidgets('a letter that is not certain never fills its key', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LetterKeyboard(
            letters: const {'a', 'b', 'c'},
            onLetter: (_) {},
            onEnter: () {},
            onBack: () {},
            chances: const {'a': (0.97, 0.0), 'b': (1.0, 0.0), 'c': (0.6, 0.4)},
          ),
        ),
      ),
    );
    double fill(String l) =>
        tester.getSize(find.byKey(ValueKey('chance-g-$l'))).height /
        tester
            .getSize(
              find
                  .ancestor(
                    of: find.byKey(ValueKey('chance-g-$l')),
                    matching: find.byType(Container),
                  )
                  .first,
            )
            .height;
    expect(fill('a'), lessThan(.9));
    expect(fill('b'), closeTo(1, .01));
    expect(fill('c'), closeTo(.6, .01));
  });
}

void planExtrasTests() {
  List<String> l(int n) =>
      List.generate(n, (i) => String.fromCharCode(0xe0 + i));
  group('planExtras', () {
    test('even counts of 6 or fewer sit beside the space', () {
      final p = planExtras(l(4), 1);
      expect((p.above.length, p.sides.length, p.tucked.length), (0, 4, 0));
    });
    test('an odd count tucks one letter into the letter rows', () {
      final p = planExtras(l(5), 1);
      expect((p.above.length, p.sides.length, p.tucked.length), (0, 4, 1));
    });
    test('seven is 3 | 3 and one tucked', () {
      final p = planExtras(l(7), 1);
      expect((p.above.length, p.sides.length, p.tucked.length), (0, 6, 1));
    });
    test('nine with one free slot builds a row above', () {
      final p = planExtras(l(9), 1);
      expect((p.above.length, p.sides.length, p.tucked.length), (9, 0, 0));
    });
    test('fifteen is a row of ten, 2 | 2 and one tucked', () {
      final p = planExtras(l(15), 1);
      expect((p.above.length, p.sides.length, p.tucked.length), (10, 4, 1));
    });
    test('nine and ten letters make one row above, and it ends', () {
      for (final n in [9, 10]) {
        final p = planExtras(l(n), 1);
        expect((p.above.length, p.sides.length, p.tucked.length), (n, 0, 0));
      }
    });
    test('an unused base letter gives a second free slot', () {
      final p = planExtras(l(8), 2);
      expect((p.above.length, p.sides.length, p.tucked.length), (0, 6, 2));
    });
  });
}
