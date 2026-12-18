import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/hint_pick.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

LogicalKeyboardKey _key(String ch) => LogicalKeyboardKey(ch.codeUnitAt(0));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('where the bulbs go', () {
    test('a green hint marks its own place only', () {
      final b = hintBulbs('birth', [const HintPick(HintKind.green, 'b', 0)]);
      expect(b, {0: HintKind.green});
    });

    test('a yellow hint marks every tile of its letter', () {
      final b = hintBulbs('geese', [const HintPick(HintKind.yellow, 'e')]);
      expect(b, {1: HintKind.yellow, 2: HintKind.yellow, 4: HintKind.yellow});
    });

    test('a grey hint marks nothing, and a green outranks a yellow', () {
      final b = hintBulbs('birth', [
        const HintPick(HintKind.grey, 'q'),
        const HintPick(HintKind.yellow, 'h'),
        const HintPick(HintKind.green, 'h', 4),
      ]);
      expect(b, {4: HintKind.green});
    });

    test('a green hint that does not fit the word marks nothing', () {
      expect(hintBulbs('birth', [const HintPick(HintKind.green, 'x', 2)]), {});
      expect(hintBulbs('bir', [const HintPick(HintKind.green, 'h', 4)]), {});
    });
  });

  group('the lines of the summary', () {
    test('one line a hint, the greys of a board together', () {
      final lines = hintLines([
        const HintPick(HintKind.green, 'b', 0),
        const HintPick(HintKind.grey, 'q'),
        const HintPick(HintKind.yellow, 'h'),
        const HintPick(HintKind.grey, 'z'),
        const HintPick(HintKind.green, 'r', 2),
        const HintPick(HintKind.grey, 'j', 0, 1),
      ]);
      expect(
        [
          for (final g in lines)
            (g.board, g.kind, g.picks.map((p) => p.letter).join()),
        ],
        [
          (0, HintKind.green, 'b'),
          (0, HintKind.grey, 'qz'),
          (0, HintKind.yellow, 'h'),
          (0, HintKind.green, 'r'),
          (1, HintKind.grey, 'j'),
        ],
      );
    });
  });

  group('widgets', () {
    Future<void> show(WidgetTester tester, Widget w) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: w)),
      ),
    );

    testWidgets('a tile with a hint carries its bulb, in its colours', (
      tester,
    ) async {
      await show(
        tester,
        const MarkTile('b', mark: Mark.correct, size: 50, hint: HintKind.green),
      );
      final bulb = find.byKey(const ValueKey('hint-bulb-green'));
      expect(bulb, findsOneWidget);
      expect(tester.getSize(bulb), const Size(15, 15));
      // in the top right corner, 3 in
      final tile = tester.getTopRight(find.byType(MarkTile));
      expect(tester.getTopRight(bulb), tile + const Offset(-3, 3));
      final icon = tester.widget<Icon>(
        find.descendant(of: bulb, matching: find.byType(Icon)),
      );
      expect(icon.icon, Icons.lightbulb);
      expect(icon.color, hintBulbGreen);

      await show(
        tester,
        const MarkTile(
          'h',
          mark: Mark.correct,
          size: 26,
          hint: HintKind.yellow,
        ),
      );
      final small = find.byKey(const ValueKey('hint-bulb-yellow'));
      expect(tester.getSize(small), const Size(10, 10));
      expect(
        tester
            .widget<Icon>(
              find.descendant(of: small, matching: find.byType(Icon)),
            )
            .color,
        hintBulbYellow,
      );
    });

    testWidgets('no hint, or a grey one, puts no bulb on a tile', (
      tester,
    ) async {
      await show(tester, const MarkTile('b', mark: Mark.correct, size: 50));
      expect(find.byType(HintBulb), findsNothing);
      await show(
        tester,
        const MarkTile('b', mark: Mark.correct, size: 50, hint: HintKind.grey),
      );
      expect(find.byType(HintBulb), findsNothing);
    });

    testWidgets('the lines say what each hint gave', (tester) async {
      await show(
        tester,
        Column(
          children: [
            for (final g in hintLines([
              const HintPick(HintKind.green, 'b', 0),
              const HintPick(HintKind.yellow, 'h'),
              const HintPick(HintKind.grey, 'q'),
              const HintPick(HintKind.grey, 'z'),
            ]))
              HintEndLine(g),
            HintEndLine(
              HintGroup(1, HintKind.green, [
                const HintPick(HintKind.green, 'm', 0, 1),
              ]),
              prefix: 'board 2 · ',
            ),
          ],
        ),
      );
      expect(find.byType(HintEndLine), findsNWidgets(4));
      expect(find.text('b in place 1'), findsOneWidget);
      expect(find.text('h is in'), findsOneWidget);
      expect(find.text('board 2 · m in place 1'), findsOneWidget);
      // the greys are small grey tiles of their letters
      for (final l in ['q', 'z']) {
        expect(
          find.byWidgetPredicate(
            (w) => w is MarkTile && w.ch == l && w.mark == Mark.absent,
          ),
          findsOneWidget,
        );
      }
      expect(find.byIcon(Icons.lightbulb), findsNWidgets(4));
    });
  });

  group('a finished game', () {
    late WordBank bank;

    Future<void> load(WidgetTester tester, {String lang = 'en'}) async {
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: lang, length: 5, tries: 6);
      appState.lex.veteran = true;
      appState.lex.balance = 400;
      appState.lex.freeHints = 0;
      bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == lang),
        ),
      ))!;
    }

    Future<void> buy(WidgetTester tester, HintKind k) async {
      await tester.tap(find.byType(HintBar));
      await tester.pump();
      final g = await tester.startGesture(
        tester.getCenter(find.byKey(ValueKey('hint-${k.name}'))),
      );
      await tester.pump();
      await tester.pump(holdDuration + const Duration(milliseconds: 100));
      await g.up();
      await tester.pumpAndSettle(const Duration(seconds: 5));
    }

    Future<void> type(WidgetTester tester, String w) async {
      for (final ch in w.split('')) {
        await tester.sendKeyEvent(_key(ch), character: ch);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    testWidgets('won: the bulbs sit on the winning row, the lines in the '
        'summary', (tester) async {
      await load(tester);
      hintRandom = Random(3);
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            practice: true,
            chosen: true,
            daily: const Daily('', 'crane', length: 5, tries: 6),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      for (final k in [HintKind.green, HintKind.yellow, HintKind.grey]) {
        await buy(tester, k);
      }
      // nothing on the board while the game is on
      expect(find.byType(HintBulb), findsNothing);
      await type(tester, 'stare');
      await type(tester, 'crane');
      expect(find.textContaining('solved in 2'), findsOneWidget);

      final lines = tester
          .widgetList<HintEndLine>(find.byType(HintEndLine))
          .toList();
      expect(lines, hasLength(3));
      final all = [for (final l in lines) ...l.group.picks];
      final green = all.firstWhere((p) => p.kind == HintKind.green);
      final yellow = all.firstWhere((p) => p.kind == HintKind.yellow);
      expect(find.text('${green.letter} in place ${green.pos + 1}'), findsOne);
      expect(find.text('${yellow.letter} is in'), findsOne);
      // the bulbs are on the last row only, where the hints gave a letter
      final want = hintBulbs('crane', all);
      expect(find.byType(HintBulb), findsNWidgets(want.length));
      for (final MapEntry(key: i, value: k) in want.entries) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('tile-1-$i')),
            matching: find.byKey(ValueKey('hint-bulb-${k.name}')),
          ),
          findsOneWidget,
        );
      }
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('tile-0-0')),
          matching: find.byType(HintBulb),
        ),
        findsNothing,
      );
    });

    testWidgets('no hint bought: no bulb and no line', (tester) async {
      await load(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            practice: true,
            chosen: true,
            daily: const Daily('', 'crane', length: 5, tries: 6),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      await type(tester, 'crane');
      expect(find.textContaining('solved in 1'), findsOneWidget);
      expect(find.byType(HintBulb), findsNothing);
      expect(find.byType(HintEndLine), findsNothing);
    });

    testWidgets('lost: no answer row, so no bulb; the lines stay', (
      tester,
    ) async {
      await load(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(
            bank: bank,
            practice: true,
            chosen: true,
            daily: const Daily('', 'crane', length: 5, tries: 2),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      await buy(tester, HintKind.green);
      await type(tester, 'stare');
      await type(tester, 'stale');
      expect(find.textContaining('was'), findsWidgets);
      expect(find.byType(HintBulb), findsNothing);
      expect(find.byType(HintEndLine), findsOneWidget);
    });

    testWidgets('a daily opened again shows its hints', (tester) async {
      await load(tester);
      dailyClock = () => DateTime(2026, 10, 24, 12);
      final daily = Daily.of(bank, null, GameMode.classic)!;
      Future<void> open() async {
        await tester.pumpWidget(
          MaterialApp(
            home: GamePage(key: UniqueKey(), bank: bank, daily: daily),
            onGenerateRoute: onGenerateRoute,
          ),
        );
        await tester.pump();
      }

      await open();
      await buy(tester, HintKind.green);
      await type(tester, daily.answer);
      expect(find.byType(HintBulb), findsOneWidget);
      expect(find.byType(HintEndLine), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await open();
      await tester.pumpAndSettle();
      expect(find.textContaining('solved in 1'), findsOneWidget);
      expect(find.byType(HintBulb), findsOneWidget);
      expect(find.byType(HintEndLine), findsOneWidget);
    });

    testWidgets('a quartet: each board its bulbs, each line its board', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'seenHowTo': true});
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 8, mode: GameMode.quartet);
      appState.lex.veteran = true;
      appState.lex.balance = 400;
      appState.lex.freeHints = 0;
      bank = (await tester.runAsync(
        () async => WordBank.load(
          (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
        ),
      ))!;
      await tester.pumpWidget(
        MaterialApp(
          home: MultiGamePage(bank: bank, random: Random(7)),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('board-caption-1')));
      await tester.pump();
      await buy(tester, HintKind.green);
      expect(find.byType(HintBulb), findsNothing);
      final answers = [
        for (final b in (tester.state(
          find.byType(MultiGamePage),
        ) as dynamic).game.boards)
          b.answer as String,
      ];
      for (final a in answers) {
        await type(tester, a);
      }
      expect(find.textContaining('solved all 4'), findsOneWidget);
      final line = tester.widget<HintEndLine>(find.byType(HintEndLine));
      final h = line.group.picks.single;
      expect(h.board, 1);
      expect(
        find.text('board 2 · ${h.letter} in place ${h.pos + 1}'),
        findsOneWidget,
      );
      expect(find.byType(HintBulb), findsOneWidget);
      expect(
        tester
            .widget<MarkTile>(
              find.ancestor(
                of: find.byType(HintBulb),
                matching: find.byType(MarkTile),
              ),
            )
            .ch,
        h.letter,
      );
    });
  });
}
