import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/lex_widgets.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
  });

  Future<void> show(WidgetTester tester, Achievement a) =>
      tester.pumpWidget(MaterialApp(home: Scaffold(body: EarnedRow(a))));

  testWidgets('with lex the row is the name and the lex it paid', (
    tester,
  ) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    appState.lex.lastPaid
      ..clear()
      ..[a.id] = 5;
    await show(tester, a);
    expect(find.text(a.title), findsOneWidget);
    expect(find.text('+5'), findsOneWidget);
    expect(find.textContaining(a.description), findsNothing);
  });

  testWidgets(
    'an achievement paid earlier today shows its lex as a past chip',
    (tester) async {
      appState.lex.veteran = true;
      final a = achievements.first;
      appState.lex.lastPaid.clear();
      appState.lex.lastToday[a.id] = 4;
      addTearDown(appState.lex.lastToday.clear);
      await show(tester, a);
      expect(find.text(a.title), findsOneWidget);
      // not paid now: the day's sum, outlined, not filled
      expect(find.text('+4'), findsOneWidget);
      expect(find.textContaining('paid today'), findsNothing);
      final past = tester.widget<LexChip>(
        find.byKey(const ValueKey('earned-unpaid')),
      );
      expect(past.past, isTrue);
    },
  );

  testWidgets('a game just played shows the lex it paid as a filled chip', (
    tester,
  ) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    appState.lex.lastPaid
      ..clear()
      ..[a.id] = 5;
    await show(tester, a);
    expect(find.text('+5'), findsOneWidget);
    expect(find.byKey(const ValueKey('earned-unpaid')), findsNothing);
    expect(tester.widget<LexChip>(find.byType(LexChip)).past, isFalse);
  });

  testWidgets('a game opened again shows its lex as past chips', (
    tester,
  ) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    appState.lex.lastPaid
      ..clear()
      ..[a.id] = 9;
    // paid nothing that game: the lex the level would have paid, outlined
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: EarnedRow(a, paid: 0, hinted: false))),
    );
    expect(find.text('+${lexValue(a)}'), findsOneWidget);
    expect(find.text('+9'), findsNothing);
    expect(
      tester.widget<LexChip>(find.byKey(const ValueKey('earned-unpaid'))).past,
      isTrue,
    );
    // paid that game: its own lex, still outlined, not the game just played
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: EarnedRow(a, paid: 2, hinted: false))),
    );
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('+9'), findsNothing);
    expect(tester.widget<LexChip>(find.byType(LexChip)).past, isTrue);
  });

  testWidgets('a full balance is named as the reason', (tester) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    appState.lex.lastPaid.clear();
    appState.lex.lastFull.add(a.id);
    addTearDown(appState.lex.lastFull.clear);
    await show(tester, a);
    expect(find.text('${lexValue(a)} lex · balance full'), findsOneWidget);
  });

  testWidgets('a game with a hint says so where the lex would be', (
    tester,
  ) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    appState.lex.lastPaid.clear();
    appState.lex.lastHinted = true;
    addTearDown(() => appState.lex.lastHinted = false);
    await show(tester, a);
    expect(find.text('hint used'), findsOneWidget);
    expect(find.textContaining('paid today'), findsNothing);
  });

  testWidgets('a tap opens the achievement with its levels', (tester) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    await show(tester, a);
    await tester.tap(find.byKey(ValueKey('earned-${a.id}')));
    await tester.pumpAndSettle();
    expect(find.text(a.family), findsOneWidget);
    for (var i = 0; i < a.count; i++) {
      expect(find.byKey(ValueKey('detail-${a.id}-$i')), findsOneWidget);
    }
  });

  testWidgets('a game opened again shows what it paid, not the last game', (
    tester,
  ) async {
    appState.lex.veteran = true;
    final a = achievements.first;
    appState.lex.lastPaid
      ..clear()
      ..[a.id] = 9;
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: EarnedRow(a, paid: 2, hinted: false))),
    );
    expect(find.text('+2'), findsOneWidget);
    expect(find.text('+9'), findsNothing);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: EarnedRow(a, paid: 0, hinted: true))),
    );
    expect(find.text('hint used'), findsOneWidget);
  });

  test('what a game earned is kept with the lex it paid', () {
    final a = achievements.first;
    final kept = ['${a.id}:0:3', '${achievements[1].id}:0'];
    expect(earnedFrom(kept).map((e) => e.id), contains(a.id));
    expect(paidFrom(kept), {a.id: 3});
  });

  testWidgets('before lex the row says what the achievement asks', (
    tester,
  ) async {
    appState.lex.veteran = false;
    final a = achievements.first;
    await show(tester, a);
    expect(find.textContaining(a.description), findsOneWidget);
  });

  test('a game pays each achievement once, and says how much', () {
    final lex = Lex();
    final a = achievements.first;
    final paid = lex.earn([a], lang: 'en', today: '2026-11-28', hinted: false);
    expect(paid, greaterThan(0));
    expect(lex.lastPaid[a.id], paid);
    // the same day again: paid already, so nothing
    lex.earn([a], lang: 'en', today: '2026-11-28', hinted: false);
    expect(lex.lastPaid, isEmpty);
    // a hinted game pays nothing
    lex.earn([a], lang: 'en', today: '2026-11-29', hinted: true);
    expect(lex.lastPaid, isEmpty);
  });
}
