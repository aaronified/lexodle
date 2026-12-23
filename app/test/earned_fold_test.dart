import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The medals of a game, folded into one row on the end sheet (#272).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.lex.veteran = true;
  });

  final five = achievements.take(5).toList();
  final fold = find.byKey(const ValueKey('earned-fold'));

  Future<void> show(
    WidgetTester tester,
    List<Achievement> earned, {
    Map<String, int>? paid,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: EarnedFold(earned, paid: paid, hinted: false)),
    ),
  );

  testWidgets('starts folded: the lex, how many, and no list', (tester) async {
    await show(
      tester,
      five,
      paid: {for (var i = 0; i < 5; i++) five[i].id: i == 3 ? 3 : 1},
    );
    expect(fold, findsOneWidget);
    expect(find.text('+7'), findsOneWidget);
    expect(find.text('lex · 5 medals'), findsOneWidget);
    expect(find.byType(EarnedRow), findsNothing);
  });

  testWidgets('a tap opens the list, and a tap again folds it', (tester) async {
    await show(tester, five, paid: {for (final a in five) a.id: 1});
    await tester.tap(fold);
    await tester.pump();
    expect(find.byType(EarnedRow), findsNWidgets(5));
    for (final a in five) {
      expect(find.text(a.title), findsOneWidget);
    }
    await tester.tap(fold);
    await tester.pump();
    expect(find.byType(EarnedRow), findsNothing);
  });

  testWidgets('nine medals fit the row of a phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(374, 200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final nine = achievements.take(9).toList();
    await show(tester, nine, paid: {for (final a in nine) a.id: 3});
    expect(tester.takeException(), isNull);
    expect(find.text('lex · 9 medals'), findsOneWidget);
  });

  testWidgets('with no lex paid, just how many', (tester) async {
    appState.lex.lastPaid.clear();
    await show(tester, five.take(1).toList());
    expect(find.text('1 medal'), findsOneWidget);
    expect(find.textContaining('+'), findsNothing);
  });

  testWidgets('a game opened again shows its total as a past chip', (
    tester,
  ) async {
    // the three medals' lex: 3, 0 (the level's own) and 1
    final paid = {five[0].id: 3, five[1].id: 0, five[2].id: 1};
    await show(tester, five.take(3).toList(), paid: paid);
    final total = 3 + lexValue(five[1]) + 1;
    expect(find.text('+$total'), findsOneWidget);
    expect(tester.widget<LexChip>(find.byType(LexChip).first).past, isTrue);
  });

  testWidgets('a medal with a hint adds nothing to the past total', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: EarnedFold(
            five.take(2).toList(),
            paid: {for (final a in five.take(2)) a.id: 0},
            hinted: true,
          ),
        ),
      ),
    );
    // hinted: the rows add no lex, so the past total is 0
    expect(find.text('+0'), findsNothing);
    expect(tester.widget<LexChip>(find.byType(LexChip).first).past, isTrue);
    expect(find.text('lex · 2 medals'), findsOneWidget);
  });

  testWidgets('nothing earned, nothing shown', (tester) async {
    await show(tester, const []);
    expect(fold, findsNothing);
  });
}
