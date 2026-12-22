import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;
  const locked = ValueKey('locked');

  Future<void> guess(WidgetTester tester, String w) async {
    for (final ch in w.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
  }

  /// A practice game of `crane` with lex unlocked and one green hint bought.
  Future<void> open(
    WidgetTester tester, {
    List<String> first = const [],
  }) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    await appState.load();
    appState.setup(lang: 'en', length: 5, mode: GameMode.classic);
    appState.lex.veteran = true;
    appState.lex.balance = 100;
    appState.lex.freeHints = 1;
    bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          bank: bank,
          mode: GameMode.classic,
          practice: true,
          daily: const Daily('', 'crane', length: 5, tries: 6),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    for (final w in first) {
      await guess(tester, w);
    }
    await tester.tap(find.byType(HintBar));
    await tester.pump();
    final g = await tester.startGesture(
      tester.getCenter(find.byKey(const ValueKey('hint-green'))),
    );
    await tester.pump();
    await tester.pump(holdDuration + const Duration(milliseconds: 100));
    await g.up();
    await tester.pump();
    await tester.pump();
    // the toast of the hint goes
    await tester.pump(const Duration(seconds: 5));
  }

  /// The green hint bought: its place and its letter.
  (int, String) pick(WidgetTester tester) {
    final row = tester.widget<HintMiniRow>(find.byType(HintMiniRow));
    expect(row.kind, HintKind.green);
    final (ch, pos) = row.letters.single;
    return (pos, ch);
  }

  Finder tile(int r, int i) => find.byKey(ValueKey('tile-$r-$i'));

  bool lockedAt(int r, int i) => find
      .descendant(of: tile(r, i), matching: find.byKey(locked))
      .evaluate()
      .isNotEmpty;

  testWidgets('a double tap on the green hint puts its letter in its place '
      'and locks it', (tester) async {
    await open(tester);
    final (pos, ch) = pick(tester);
    expect(find.byKey(locked), findsNothing);
    final strip = find.byType(HintMiniRow);
    await tester.tap(strip);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(strip);
    await tester.pump(const Duration(milliseconds: 400));
    expect(
      find.descendant(of: tile(0, pos), matching: find.text(ch)),
      findsOneWidget,
    );
    expect(lockedAt(0, pos), isTrue);
    // only the hint's cell: no other is locked
    expect(find.byKey(locked), findsOneWidget);
  });

  testWidgets('a single tap on the green hint does nothing', (tester) async {
    await open(tester);
    final (pos, ch) = pick(tester);
    await tester.tap(find.byType(HintMiniRow));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(locked), findsNothing);
    expect(
      find.descendant(of: tile(0, pos), matching: find.text(ch)),
      findsNothing,
    );
  });

  testWidgets('the greens on the board are locked with the hint', (
    tester,
  ) async {
    // stare: a in place 2 (c r a n e)
    await open(tester, first: ['stare']);
    final (pos, ch) = pick(tester);
    expect(pos, isNot(2));
    final strip = find.byType(HintMiniRow);
    await tester.tap(strip);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(strip);
    await tester.pump(const Duration(milliseconds: 400));
    expect(lockedAt(1, pos), isTrue);
    expect(lockedAt(1, 2), isTrue);
    expect(
      find.descendant(of: tile(1, pos), matching: find.text(ch)),
      findsOneWidget,
    );
  });

  testWidgets(
    'a screen reader has the double tap as "lock the letters in place"',
    (tester) async {
      await open(tester);
      final (pos, _) = pick(tester);
      final semantics = tester.widget<Semantics>(
        find
            .descendant(
              of: find.byType(HintMiniRow),
              matching: find.byType(Semantics),
            )
            .first,
      );
      final actions = semantics.properties.customSemanticsActions!;
      expect(actions.keys.single.label, 'lock the letters in place');
      actions.values.single();
      await tester.pump(const Duration(milliseconds: 400));
      expect(lockedAt(0, pos), isTrue);
      // the strip still reads as before
      expect(semantics.properties.label, startsWith('hint: '));
    },
  );
}
