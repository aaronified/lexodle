import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/licences_page.dart';
import 'package:lexodle/words.dart';

Future<List<PackageLicence>> _fake() async => [
  for (final n in [
    'archive',
    'async',
    'bloc',
    'characters',
    'clock',
    'collection',
    'crypto',
    'dio',
    'flutter',
    'flutter_svg',
    'http',
    'html',
    'JetBrains Mono (font)',
    'meta',
    'ota_update',
    'path',
    'shared_preferences',
    'Tabler Icons',
    'url_launcher',
    'vector_math',
    'xml',
    '_private',
    '7zip',
  ])
    PackageLicence(n, ['the licence text of $n']),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => WordBank.languages());

  final scroller = find.byKey(const ValueKey('about-scroll'));
  final search = find.byKey(const ValueKey('licences-search'));

  ScrollController controller(WidgetTester tester) =>
      tester.widget<CustomScrollView>(scroller).controller!;

  double top(WidgetTester tester, Finder f) => tester.getTopLeft(f).dy;

  Finder scrollable() =>
      find.descendant(of: scroller, matching: find.byType(Scrollable)).first;

  /// Scrolls so that the search box has just reached the top, the list right
  /// under it: a step at a time until it moves no further.
  Future<void> toLicences(WidgetTester tester) async {
    final box = find.byKey(
      const ValueKey('licences-search'),
      skipOffstage: false,
    );
    final c = controller(tester);
    for (var i = 0; i < 20; i++) {
      // (the box has 4 of its own above it)
      final left = top(tester, box) - top(tester, scroller) - 4;
      if (left < .5) break;
      c.jumpTo(min(c.offset + min(left, 300), c.position.maxScrollExtent));
      await tester.pumpAndSettle();
    }
  }

  Future<void> open(
    WidgetTester tester, {
    bool licences = true,
    Size size = const Size(420, 800),
  }) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const MaterialApp(home: LicencesPage(load: _fake)));
    await tester.pumpAndSettle();
    if (licences) await toLicences(tester);
  }

  group('the licences page', () {
    testWidgets('the story comes first, and all of it scrolls as one', (
      tester,
    ) async {
      await open(tester, licences: false);
      final why = find.byKey(const ValueKey('about-why'));
      expect(why, findsOneWidget);
      expect(find.byKey(const ValueKey('about-languages')), findsOneWidget);
      expect(find.text('17 languages'), findsOneWidget);
      final title = find.text('about and licences');
      final titleAt = top(tester, title);
      final whyAt = top(tester, why);
      await tester.drag(scroller, const Offset(0, -100));
      await tester.pumpAndSettle();
      expect(top(tester, why), lessThan(whyAt));
      expect(top(tester, title), titleAt, reason: 'the title bar stays');
    });

    testWidgets('the search box stays at the top once it is reached', (
      tester,
    ) async {
      await open(tester);
      expect(
        find.byKey(const ValueKey('about-why')).hitTestable(),
        findsNothing,
      );
      final at = top(tester, search);
      expect(at - top(tester, scroller), lessThan(16));
      await tester.drag(scroller, const Offset(0, -400));
      await tester.pumpAndSettle();
      expect(top(tester, search), at);
      expect(find.text('23 of 23'), findsOneWidget);
    });

    testWidgets('lists the packages A to Z with a heading for each letter', (
      tester,
    ) async {
      await open(tester, size: const Size(420, 1000));
      final a = find.byKey(const ValueKey('licence-tile-archive'));
      final b = find.byKey(const ValueKey('licence-tile-async'));
      expect(top(tester, b), greaterThan(top(tester, a)));
      // case does not matter in the order: JetBrains is filed under J
      // (checked through the strip below); numbers and underscores under #
    });

    testWidgets('typing in the search filters by name, ignoring case', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('licences-search')),
        'FLUTTER',
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('licence-tile-flutter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('licence-tile-flutter_svg')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('licence-tile-archive')), findsNothing);
      expect(find.text('2 of 23'), findsOneWidget);
      // the results are under the search box, still at the top
      expect(top(tester, search) - top(tester, scroller), lessThan(16));
      // the strip follows the results: only F is left
      expect(find.byKey(const ValueKey('licences-index-F')), findsOneWidget);
      expect(find.byKey(const ValueKey('licences-index-A')), findsNothing);
    });

    testWidgets('a search with no match says so, and the cross clears it', (
      tester,
    ) async {
      await open(tester);
      await tester.enterText(
        find.byKey(const ValueKey('licences-search')),
        'zzzz',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('licences-empty')), findsOneWidget);
      expect(find.byKey(const ValueKey('licences-index')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('licences-search-clear')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('licences-empty')), findsNothing);
      expect(find.text('23 of 23'), findsOneWidget);
    });

    testWidgets('the strip has a letter for each heading, # for the rest', (
      tester,
    ) async {
      await open(tester);
      for (final l in [
        'A',
        'B',
        'C',
        'D',
        'F',
        'H',
        'J',
        'M',
        'O',
        'P',
        'S',
        'T',
        'U',
        'V',
        'X',
        '#',
      ]) {
        expect(
          find.byKey(ValueKey('licences-index-$l')),
          findsOneWidget,
          reason: l,
        );
      }
      expect(find.byKey(const ValueKey('licences-index-E')), findsNothing);
    });

    testWidgets('touching a letter jumps the list there and shows a bubble', (
      tester,
    ) async {
      await open(tester);
      expect(find.byKey(const ValueKey('licence-tile-xml')), findsNothing);
      // a letter with plenty under it lands right under the count
      final c = tester.getCenter(
        find.byKey(const ValueKey('licences-index-C')),
      );
      await (await tester.startGesture(c)).up();
      await tester.pumpAndSettle();
      final count = find.byKey(const ValueKey('licences-count'));
      expect(
        top(tester, find.byKey(const ValueKey('licence-header-C'))),
        closeTo(tester.getBottomLeft(count).dy + 4, 1),
      );
      // one near the end goes as far as the page can (press and hold: the
      // bubble shows while touched)
      final x = tester.getCenter(
        find.byKey(const ValueKey('licences-index-X')),
      );
      final g = await tester.startGesture(x);
      await tester.pump();
      expect(find.byKey(const ValueKey('licences-bubble')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('licences-bubble')),
          matching: find.text('X'),
        ),
        findsOneWidget,
      );
      await g.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('licences-bubble')), findsNothing);
      expect(find.byKey(const ValueKey('licence-tile-xml')), findsOneWidget);
    });

    testWidgets('a letter jumps right with the story showing another mode', (
      tester,
    ) async {
      await open(tester, licences: false);
      // a mode with more lessons makes what is above the list taller
      final next = find.byKey(const ValueKey('about-modes-next'));
      await tester.scrollUntilVisible(next, 200, scrollable: scrollable());
      await tester.tap(next);
      await tester.pumpAndSettle();
      await toLicences(tester);
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(const ValueKey('licences-index-C'))),
      );
      await g.up();
      await tester.pumpAndSettle();
      final count = find.byKey(const ValueKey('licences-count'));
      expect(
        top(tester, find.byKey(const ValueKey('licence-header-C'))),
        closeTo(tester.getBottomLeft(count).dy + 4, 1),
      );
    });

    testWidgets('sliding along the strip moves through the letters', (
      tester,
    ) async {
      await open(tester);
      final top = tester.getCenter(
        find.byKey(const ValueKey('licences-index-A')),
      );
      final bottom = tester.getCenter(
        find.byKey(const ValueKey('licences-index-X')),
      );
      final g = await tester.startGesture(top);
      await tester.pump();
      await g.moveTo(Offset(top.dx, (top.dy + bottom.dy) / 2));
      await tester.pump();
      final mid = find.descendant(
        of: find.byKey(const ValueKey('licences-bubble')),
        matching: find.byType(Text),
      );
      final midLetter = tester.widget<Text>(mid).data!;
      expect(midLetter, isNot('A'));
      expect(midLetter, isNot('X'));
      await g.moveTo(bottom);
      await tester.pump();
      expect(tester.widget<Text>(mid).data, anyOf('X', '#', 'V', 'U'));
      await g.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('licences-bubble')), findsNothing);
    });

    testWidgets('a package opens its licence text', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const ValueKey('licence-tile-bloc')));
      await tester.pumpAndSettle();
      expect(find.text('the licence text of bloc'), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(search, findsOneWidget);
    });

    testWidgets('while the licences are read it says so', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 800));
      final never = Future<List<PackageLicence>>.delayed(
        const Duration(days: 1),
        () => const [],
      );
      await tester.pumpWidget(
        MaterialApp(home: LicencesPage(load: () => never)),
      );
      await tester.pump();
      await tester.scrollUntilVisible(
        find.text('reading the licences…'),
        200,
        scrollable: scrollable(),
      );
      expect(find.text('reading the licences…'), findsOneWidget);
      await tester.pump(const Duration(days: 2));
    });
  });

  group('a package\'s initial', () {
    test('is its first letter in capitals, or # for anything else', () {
      expect(const PackageLicence('archive', []).initial, 'A');
      expect(const PackageLicence('JetBrains Mono', []).initial, 'J');
      expect(const PackageLicence('_x', []).initial, '#');
      expect(const PackageLicence('7zip', []).initial, '#');
      expect(const PackageLicence('', []).initial, '#');
    });
  });
}
