import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/language_sheet.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<Language> langs;
  List<String> codes() => [for (final l in langs) l.code];

  setUpAll(() async {
    langs = await WordBank.languages();
  });

  group('which flags the "choose languages" tile shows', () {
    test('the first four not ticked, in the switcher order, one per '
        'language', () {
      expect(langs, hasLength(19));
      expect(collageFlags(langs, ['en']), [
        'svg:es',
        'svg:fr',
        'svg:de',
        'svg:it',
      ]);
      // a merged pair shows its first flag
      expect(collageFlags(langs, ['es']), [
        'svg:gb',
        'svg:fr',
        'svg:de',
        'svg:it',
      ]);
      expect(collageFlags(langs, ['en', 'es', 'fr', 'de', 'it']), [
        'svg:br',
        'svg:nl',
        'svg:pl',
        'svg:se',
      ]);
      expect(collageFlags(langs, codes().take(16)), [
        'svg:ca',
        'svg:ru',
        'svg:ua',
      ]);
      expect(collageFlags(langs, codes().take(17)), ['svg:ru', 'svg:ua']);
      expect(collageFlags(langs, codes().take(18)), ['svg:ua']);
      expect(collageFlags(langs, codes()), isEmpty);
    });
  });

  group('the tile', () {
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await appState.load();
    });

    Future<void> show(WidgetTester tester, Iterable<String> ticked) async {
      for (final c in ticked) {
        appState.setPlayLang(c, true);
      }
      for (final c in codes()) {
        if (!ticked.contains(c)) appState.setPlayLang(c, false);
      }
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: Center(child: LanguagesCollage())),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    List<Size> flagSizes(WidgetTester tester) => [
      for (final e in find.byType(FlagBadge).evaluate())
        tester.getSize(find.byWidget(e.widget)),
    ];

    testWidgets('four flags 12.5 high in two rows, inside the 40 dp tile', (
      tester,
    ) async {
      await show(tester, [appState.lang]);
      expect(find.byType(FlagBadge), findsNWidgets(4));
      for (final s in flagSizes(tester)) {
        expect(s.height, 12.5);
      }
      final tile = tester.getRect(find.byType(LanguagesCollage));
      expect(tile.size, const Size(40, 40));
      final ys = {
        for (final e in find.byType(FlagBadge).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(ys, hasLength(2));
      for (final e in find.byType(FlagBadge).evaluate()) {
        final r = tester.getRect(find.byWidget(e.widget));
        expect(tile.contains(r.topLeft) && tile.contains(r.bottomRight), true);
      }
    });

    testWidgets('three: two over one; two: side by side; one: full size', (
      tester,
    ) async {
      await show(tester, codes().take(16));
      expect(find.byType(FlagBadge), findsNWidgets(3));
      expect({
        for (final e in find.byType(FlagBadge).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      }, hasLength(2));
      await show(tester, codes().take(17));
      expect(find.byType(FlagBadge), findsNWidgets(2));
      final ys = {
        for (final e in find.byType(FlagBadge).evaluate())
          tester.getTopLeft(find.byWidget(e.widget)).dy,
      };
      expect(ys, hasLength(1));
      await show(tester, codes().take(18));
      expect(find.byType(FlagBadge), findsOneWidget);
      // the ukrainian flag is 36:26
      expect(flagSizes(tester).single.height, 22);
      expect(flagSizes(tester).single.width, closeTo(30.5, .1));
    });

    testWidgets('every language ticked: the world icon', (tester) async {
      await show(tester, codes());
      expect(find.byType(FlagBadge), findsNothing);
      expect(
        find.byWidgetPredicate((w) => w is TablerIcon && w.name == 'world'),
        findsOneWidget,
      );
    });

    testWidgets('ticking a language changes the tile', (tester) async {
      await show(tester, codes().take(17));
      expect(find.byType(FlagBadge), findsNWidgets(2));
      appState.setPlayLang('ru', true);
      await tester.pump();
      expect(find.byType(FlagBadge), findsOneWidget);
    });
  });

  group('a flag is an icon: its size is its height', () {
    testWidgets('one flag, a merged pair and the catalan', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FlagBadge('svg:fr', size: 22),
                FlagBadge('svg:gb+us', size: 22),
                FlagBadge('svg:ca', size: 22),
                FlagBadge('', size: 22),
              ],
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      final sizes = [
        for (final e in find.byType(FlagBadge).evaluate())
          tester.getSize(find.byWidget(e.widget)),
      ];
      expect(sizes[0].height, 22);
      expect(sizes[0].width, closeTo(30.5, .1));
      expect(sizes[1], sizes[0]);
      expect(sizes[2], const Size(33, 22));
      // no flag: an empty box of the same size, no emoji or text
      expect(sizes[3], sizes[0]);
      expect(find.byType(Text), findsNothing);
      expect(find.byType(SvgPicture), findsNWidgets(4));
      expect(find.byType(ClipRRect), findsNWidgets(3));
      expect(tester.takeException(), isNull);
    });
  });
}
