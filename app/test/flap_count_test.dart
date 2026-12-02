import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/flap_count.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => Flips.instant = true);

  const fill = Color(0xFF00AA00);
  const blank = Color(0xFF888888);

  Widget app(ValueNotifier<(int?, int)> v, {bool still = false}) => MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
      child: Center(
        child: ValueListenableBuilder<(int?, int)>(
          valueListenable: v,
          builder: (_, x, _) => FlapCount(
            key: const ValueKey('count'),
            count: x.$1,
            epoch: x.$2,
            size: 40,
            fill: fill,
            ink: Colors.white,
            blank: blank,
          ),
        ),
      ),
    ),
  );

  final box = find.byKey(const ValueKey('count'));
  Finder digits() => find.descendant(of: box, matching: find.byType(Text));

  /// The colours of the boxes drawn in the count.
  Set<Color?> colours(WidgetTester tester) => {
    for (final c in tester.widgetList<Container>(
      find.descendant(of: box, matching: find.byType(Container)),
    ))
      (c.decoration as BoxDecoration?)?.color,
  };

  test('a flap takes 100 ms, and a big count is still over in 600 ms', () {
    expect(FlapCount.total(0), const Duration(milliseconds: 100));
    expect(FlapCount.total(3), const Duration(milliseconds: 400));
    expect(FlapCount.total(5), const Duration(milliseconds: 600));
    expect(FlapCount.total(8), const Duration(milliseconds: 600));
  });

  testWidgets('the box with no count is greyed and has no number, and is the '
      'size of the count', (tester) async {
    Flips.instant = false;
    final v = ValueNotifier<(int?, int)>((null, 0));
    await tester.pumpWidget(app(v));
    expect(digits(), findsNothing);
    expect(tester.getSize(box), const Size(40, 40));
    expect(colours(tester), {blank});
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('a count flaps from blank to 0 and up to its number, then the '
      'controller ends', (tester) async {
    Flips.instant = false;
    final v = ValueNotifier<(int?, int)>((null, 0));
    await tester.pumpWidget(app(v));
    v.value = (3, 0);
    await tester.pump();
    expect(tester.hasRunningAnimations, isTrue);
    Set<String?> shown() => {
      for (final t in tester.widgetList<Text>(digits())) t.data,
    };
    // the first flap (0 to 100 ms): the blank leaf falls, 0 comes in colour
    await tester.pump(const Duration(milliseconds: 50));
    expect(shown(), {'0'});
    expect(colours(tester), containsAll([blank, fill]));
    // the third (200 to 300): 1 goes, 2 comes
    await tester.pump(const Duration(milliseconds: 200));
    expect(shown(), {'1', '2'});
    expect(colours(tester), {fill});
    // the last (300 to 400): 3
    await tester.pump(const Duration(milliseconds: 100));
    expect(shown(), {'2', '3'});
    expect(tester.hasRunningAnimations, isTrue);
    await tester.pump(const Duration(milliseconds: 60));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(digits()).data, '3');
    expect(colours(tester), {fill});
    expect(tester.getSize(box), const Size(40, 40));
  });

  testWidgets('a count of 0 is one flap', (tester) async {
    Flips.instant = false;
    final v = ValueNotifier<(int?, int)>((null, 0));
    await tester.pumpWidget(app(v));
    v.value = (0, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 110));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(digits()).data, '0');
  });

  testWidgets('instant, reduced motion, a new epoch and a first build show '
      'the count at once', (tester) async {
    // instant (a test)
    Flips.instant = true;
    var v = ValueNotifier<(int?, int)>((null, 0));
    await tester.pumpWidget(app(v));
    v.value = (4, 0);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(digits()).data, '4');
    // reduced motion
    Flips.instant = false;
    v = ValueNotifier<(int?, int)>((null, 0));
    await tester.pumpWidget(app(v, still: true));
    v.value = (2, 0);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(digits()).data, '2');
    // a new guess while it flaps
    v = ValueNotifier<(int?, int)>((null, 0));
    await tester.pumpWidget(app(v));
    v.value = (5, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.hasRunningAnimations, isTrue);
    v.value = (5, 1);
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(digits()).data, '5');
    // a game opened again: the count is there from the first build
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app(ValueNotifier<(int?, int)>((1, 0))));
    expect(tester.hasRunningAnimations, isFalse);
    expect(tester.widget<Text>(digits()).data, '1');
  });

  testWidgets('blind: every row has its two blank boxes from the start, and '
      'the counts flap with the first letter tile', (tester) async {
    Flips.instant = false;
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: GameMode.blind);
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          bank: bank,
          mode: GameMode.blind,
          practice: true,
          daily: const Daily('', 'prism', length: 5, tries: 6),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    Finder count(int r, String kind) => find.byKey(ValueKey('count-$r-$kind'));
    Finder number(int r, String kind) =>
        find.descendant(of: count(r, kind), matching: find.byType(Text));
    final tile = tester.getSize(find.byKey(const ValueKey('tile-0-0')));
    for (var r = 0; r < 6; r++) {
      for (final kind in ['g', 'y']) {
        expect(count(r, kind), findsOneWidget);
        expect(number(r, kind), findsNothing);
        expect(tester.getSize(count(r, kind)), tile);
        expect(tester.widget<FlapCount>(count(r, kind)).count, isNull);
      }
    }
    // a double tap on the blank boxes does nothing (nothing to lock)
    expect(
      tester
          .widget<GestureDetector>(find.byKey(const ValueKey('counts-0')))
          .onDoubleTap,
      isNull,
    );
    // crane against prism: the r in place (1 green), nothing else (0 yellow)
    for (final ch in 'crane'.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    // at once, with the first tile: both are flapping to 0 at 50 ms
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<FlapCount>(count(0, 'g')).count, 1);
    expect(tester.widgetList<Text>(number(0, 'g')).map((t) => t.data).toSet(), {
      '0',
    });
    expect(tester.widgetList<Text>(number(0, 'y')).map((t) => t.data).toSet(), {
      '0',
    });
    // yellow (0) is done at 100, green (1) at 200
    await tester.pump(const Duration(milliseconds: 160));
    expect(tester.widget<Text>(number(0, 'y')).data, '0');
    expect(tester.widget<Text>(number(0, 'g')).data, '1');
    // the rows to come keep their blank boxes
    expect(number(1, 'g'), findsNothing);
    expect(
      tester
          .widget<GestureDetector>(find.byKey(const ValueKey('counts-0')))
          .onDoubleTap,
      isNotNull,
    );
    // the row (and what waits for it) is over within 0.6 s
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.hasRunningAnimations, isFalse);
  });
}
