import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/hint_pick.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/logic.dart' show Mark;
import 'package:lexodle/main.dart';
import 'package:lexodle/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.lex = Lex();
  });

  Future<void> show(WidgetTester tester, Widget w) async {
    await tester.binding.setSurfaceSize(const Size(420, 900));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: w)),
      ),
    );
  }

  group('chip and bar', () {
    testWidgets('LexChip is 28px high and shows the number', (tester) async {
      await show(tester, const LexChip(38));
      expect(find.text('38'), findsOneWidget);
      expect(tester.getSize(find.byType(LexChip)).height, 28);
    });

    testWidgets('a past LexChip is outlined, not filled, and says so', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await show(tester, const LexChip(7, plus: true, past: true));
      expect(find.text('+7'), findsOneWidget);
      expect(tester.getSize(find.byType(LexChip)).height, 28);
      final box = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(LexChip),
              matching: find.byType(Container),
            ),
          )
          .first;
      final deco = box.decoration! as BoxDecoration;
      expect(deco.color, isNull);
      expect(deco.border, isNotNull);
      expect(find.bySemanticsLabel('7 lex, not paid here'), findsOneWidget);
      semantics.dispose();
    });

    testWidgets('a LexChip paid now is filled and has no past label', (
      tester,
    ) async {
      await show(tester, const LexChip(7, plus: true));
      final box = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(LexChip),
              matching: find.byType(Container),
            ),
          )
          .first;
      expect((box.decoration! as BoxDecoration).color, isNotNull);
    });

    testWidgets('HintBar looks 40px, taps 44px, and calls back', (
      tester,
    ) async {
      var taps = 0;
      await show(
        tester,
        HintBar(free: 1, lex: 12, onTap: () => taps++, expanded: true),
      );
      expect(find.text('hint'), findsOneWidget);
      expect(find.text('1 free'), findsOneWidget);
      expect(find.text('12'), findsOneWidget);
      expect(tester.getSize(find.byType(HintBar)).height, 44);
      expect(tester.getSize(find.byType(LexChip)).height, 40);
      await tester.tapAt(
        tester.getTopRight(find.byType(HintBar)) + const Offset(-4, 40),
      );
      expect(taps, 1);
    });

    testWidgets('HintBar hides the free count and the chip', (tester) async {
      await show(tester, HintBar(free: 0, lex: null, onTap: () {}));
      expect(find.text('hint'), findsOneWidget);
      expect(find.textContaining('free'), findsNothing);
      expect(find.byType(LexChip), findsNothing);
    });
  });

  group('hold row', () {
    Widget row({
      int free = 0,
      int lex = 30,
      HintKind kind = HintKind.yellow,
      required VoidCallback onBuy,
    }) => HintHoldRow(
      kind: kind,
      price: kind.price,
      free: free,
      lex: lex,
      onBuy: onBuy,
    );

    testWidgets('holding to the end buys once', (tester) async {
      var bought = 0;
      await show(tester, row(onBuy: () => bought++));
      final g = await tester.startGesture(
        tester.getCenter(find.byType(HintHoldRow)),
      );
      await tester.pump(const Duration(milliseconds: 350));
      expect(bought, 0);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(bought, 1);
      await g.up();
      await tester.pump(const Duration(seconds: 1));
      expect(bought, 1);
    });

    testWidgets('an early release buys nothing and resets the bar', (
      tester,
    ) async {
      var bought = 0;
      await show(tester, row(onBuy: () => bought++));
      final g = await tester.startGesture(
        tester.getCenter(find.byType(HintHoldRow)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await g.up();
      await tester.pump(const Duration(seconds: 1));
      expect(bought, 0);
      final fill = tester.widget<FractionallySizedBox>(
        find.byKey(const ValueKey('hold-fill')),
      );
      expect(fill.widthFactor, 0);
    });

    testWidgets('dragging away cancels', (tester) async {
      var bought = 0;
      await show(tester, row(onBuy: () => bought++));
      final g = await tester.startGesture(
        tester.getCenter(find.byType(HintHoldRow)),
      );
      await tester.pump(const Duration(milliseconds: 300));
      await g.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(seconds: 2));
      expect(bought, 0);
      await g.up();
    });

    testWidgets('a plain tap buys nothing and says so in the row', (
      tester,
    ) async {
      var bought = 0;
      await show(tester, row(onBuy: () => bought++));
      await tester.tap(find.byType(HintHoldRow));
      await tester.pump();
      expect(bought, 0);
      // in the row's line, in the accent; no toast over the board
      final line = tester.widget<Text>(find.text(tooShortText));
      final ctx = tester.element(find.byType(HintHoldRow));
      expect(line.style?.color, Theme.of(ctx).colorScheme.primary);
      expect(find.byType(SnackBar), findsNothing);
      // the next press puts it away
      final g = await tester.startGesture(
        tester.getCenter(find.byType(HintHoldRow)),
      );
      await tester.pump();
      expect(find.text(tooShortText), findsNothing);
      await g.up();
      await tester.pump(const Duration(seconds: 5));
      // and it goes by itself
      expect(find.text(tooShortText), findsNothing);
      expect(find.textContaining('hold to buy'), findsOneWidget);
    });

    testWidgets('the ring around the price fills with the row', (tester) async {
      await show(tester, row(free: 2, onBuy: () {}));
      final ring = find.byKey(const ValueKey('hold-ring'));
      expect(ring, findsOneWidget);
      // the ring is around the price pill, 4 out from it all round
      final pill = find.ancestor(
        of: find.text('free · 2'),
        matching: find.byType(Container),
      );
      expect(
        tester.getSize(ring),
        tester.getSize(pill.first) + const Offset(8, 8),
      );
      final g = await tester.startGesture(
        tester.getCenter(find.byType(HintHoldRow)),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      final fill = tester.widget<FractionallySizedBox>(
        find.byKey(const ValueKey('hold-fill')),
      );
      expect(fill.widthFactor, closeTo(.5, .05));
      await g.moveBy(const Offset(0, 60));
      await tester.pump(const Duration(seconds: 1));
      await g.up();
    });

    testWidgets('the keyboard path arms, then buys', (tester) async {
      final handle = tester.ensureSemantics();
      var bought = 0;
      await show(tester, row(onBuy: () => bought++));
      tester.semantics.tap(find.semantics.byAction(SemanticsAction.tap).first);
      await tester.pump();
      expect(bought, 0);
      expect(find.text('press again to buy for 25 lex'), findsOneWidget);
      tester.semantics.tap(find.semantics.byAction(SemanticsAction.tap).first);
      await tester.pump();
      expect(bought, 1);
      expect(find.textContaining('hold to buy'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('an armed row relaxes after four seconds', (tester) async {
      final handle = tester.ensureSemantics();
      var bought = 0;
      await show(tester, row(onBuy: () => bought++));
      tester.semantics.tap(find.semantics.byAction(SemanticsAction.tap).first);
      await tester.pump(const Duration(seconds: 5));
      expect(find.textContaining('hold to buy'), findsOneWidget);
      expect(bought, 0);
      handle.dispose();
    });

    testWidgets('a free hint shows the free chip', (tester) async {
      await show(tester, row(free: 2, lex: 0, onBuy: () {}));
      expect(find.text('free · 2'), findsOneWidget);
      expect(find.byType(LexChip), findsNothing);
    });

    testWidgets('one that cannot be afforded is disabled', (tester) async {
      var bought = 0;
      await show(tester, row(lex: 20, onBuy: () => bought++));
      expect(
        find.text('you need 5 more lex · earn it from achievement medals'),
        findsOneWidget,
      );
      final g = await tester.startGesture(
        tester.getCenter(find.byType(HintHoldRow)),
      );
      await tester.pump(const Duration(seconds: 1));
      await g.up();
      expect(bought, 0);
    });

    testWidgets('reduced motion: no sweep, a tap arms and a second buys', (
      tester,
    ) async {
      var bought = 0;
      await tester.binding.setSurfaceSize(const Size(420, 900));
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Scaffold(body: row(onBuy: () => bought++)),
          ),
        ),
      );
      await tester.tap(find.byType(HintHoldRow));
      await tester.pump();
      expect(bought, 0);
      expect(find.text('press again to buy for 25 lex'), findsOneWidget);
      await tester.tap(find.byType(HintHoldRow));
      await tester.pump();
      expect(bought, 1);
    });
  });

  group('mini rows', () {
    testWidgets('green: five tiles, one solid', (tester) async {
      await show(
        tester,
        const HintMiniRow(kind: HintKind.green, letter: 'r', pos: 1),
      );
      expect(find.byType(MarkTile), findsNWidgets(5));
      expect(find.text('in its place'), findsOneWidget);
      expect(tester.getSize(find.byType(MarkTile).first), const Size(22, 22));
      expect(
        tester
            .widgetList<MarkTile>(find.byType(MarkTile))
            .where((t) => t.mark == Mark.correct)
            .length,
        1,
      );
    });

    testWidgets('the greens of a board are one row, letters in place', (
      tester,
    ) async {
      await show(
        tester,
        HintMiniRow.group(
          kind: HintKind.green,
          picks: const [
            HintPick(HintKind.green, 'i', 1),
            HintPick(HintKind.green, 'h', 4),
          ],
        ),
      );
      expect(find.byType(MarkTile), findsNWidgets(5));
      expect(
        tester
            .widgetList<MarkTile>(find.byType(MarkTile))
            .where((t) => t.mark == Mark.correct)
            .map((t) => t.ch)
            .toList(),
        ['i', 'h'],
      );
      expect(find.text('in their places'), findsOneWidget);
    });

    testWidgets('yellows or greys of a board are one row of tiles', (
      tester,
    ) async {
      await show(
        tester,
        HintMiniRow.group(
          kind: HintKind.yellow,
          picks: const [
            HintPick(HintKind.yellow, 'a'),
            HintPick(HintKind.yellow, 'e'),
          ],
        ),
      );
      expect(find.byType(MarkTile), findsNWidgets(2));
      expect(find.text('are in the word, somewhere'), findsOneWidget);
      await show(
        tester,
        HintMiniRow.group(
          kind: HintKind.grey,
          picks: const [
            HintPick(HintKind.grey, 'z'),
            HintPick(HintKind.grey, 'q'),
            HintPick(HintKind.grey, 'x'),
          ],
        ),
      );
      expect(find.byType(MarkTile), findsNWidgets(3));
      expect(find.text('are not in the word'), findsOneWidget);
    });

    testWidgets('yellow and grey: one tile and a caption', (tester) async {
      await show(tester, const HintMiniRow(kind: HintKind.yellow, letter: 'a'));
      expect(find.byType(MarkTile), findsOneWidget);
      expect(find.text('is in the word, somewhere'), findsOneWidget);
      await show(tester, const HintMiniRow(kind: HintKind.grey, letter: 'z'));
      expect(find.byType(MarkTile), findsOneWidget);
      expect(find.text('is not in the word'), findsOneWidget);
    });
  });
}
