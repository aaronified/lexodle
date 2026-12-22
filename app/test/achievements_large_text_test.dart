import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/achievements_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sheet_language.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

String _day(int ago) => DateTime.now()
    .subtract(Duration(days: ago))
    .toIso8601String()
    .substring(0, 10);

/// How many lines the paragraph of [finder] takes: one box per line.
int _lines(WidgetTester tester, Finder finder) {
  final p = tester.renderObject<RenderParagraph>(finder);
  final text = p.text.toPlainText();
  final tops = {
    for (final b in p.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: text.length),
    ))
      b.top.round(),
  };
  return tops.length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    sheetLanguage.reset();
    appState.lang = 'en';
    appState.stats = Stats();
    appState.ach = {
      for (final (i, a) in achievements.indexed)
        a.id: AchState(times: 1, dates: [_day(i)], value: 1),
    };
  });

  /// The page at a phone's width and [scale] text, one screen tall.
  Future<void> pumpAt(WidgetTester tester, double scale) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: const AchievementsPage(),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    // SVG assets are read with real file IO, which fake-async cannot await
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
    await tester.pump();
    sheetLanguage.select(appState.lang);
    await tester.pump();
  }

  /// Scrolls the page down a screen at a time, [visit] for each one.
  Future<void> scrollDown(WidgetTester tester, void Function() visit) async {
    final list = find.byType(ListView).first;
    for (var i = 0; i < 80; i++) {
      visit();
      await tester.drag(list, const Offset(0, -300));
      await tester.pump();
    }
  }

  testWidgets('at 1.35 text no achievement title breaks mid-word, no overflow', (
    tester,
  ) async {
    await pumpAt(tester, 1.35);
    final seen = <String>{};
    await scrollDown(tester, () {
      for (final a in achievements) {
        final name = find.byKey(ValueKey('name-${a.id}'));
        if (seen.contains(a.id) || name.evaluate().isEmpty) continue;
        seen.add(a.id);
        final words = tester
            .widget<Text>(name)
            .data!
            .split(' ')
            .where((w) => w.isNotEmpty)
            .length;
        expect(
          _lines(tester, name),
          lessThanOrEqualTo(words),
          reason:
              "title of ${a.id} \"${tester.widget<Text>(name).data}\" is broken mid-word",
        );
      }
    });
    expect(seen.length, greaterThan(5));
    expect(tester.takeException(), isNull);
  });

  testWidgets('at 1.35 text the count and date sit under the title', (
    tester,
  ) async {
    await pumpAt(tester, 1.35);
    const id = 'wins';
    final list = find.byType(ListView).first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('$id-row')),
      100,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    final count = find.byKey(const ValueKey('count-$id'));
    expect(count, findsOneWidget);
    expect(
      tester.getTopLeft(count).dy,
      greaterThan(tester.getTopLeft(find.byKey(const ValueKey('name-$id'))).dy),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('at normal text the count and date stay beside the title', (
    tester,
  ) async {
    await pumpAt(tester, 1.0);
    const id = 'wins';
    final list = find.byType(ListView).first;
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('$id-row')),
      100,
      scrollable: find.descendant(of: list, matching: find.byType(Scrollable)),
    );
    // to the right of the card's words, not under them
    expect(
      tester.getTopLeft(find.byKey(const ValueKey('count-$id'))).dx,
      greaterThan(
        tester.getTopRight(find.byKey(const ValueKey('payout-$id'))).dx,
      ),
    );
    expect(tester.takeException(), isNull);
  });
}
