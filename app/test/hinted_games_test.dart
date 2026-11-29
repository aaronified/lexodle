import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/history_page.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

GameRow add(History h, {bool hinted = false, bool unscored = false}) => h.add(
  at: DateTime.now().millisecondsSinceEpoch,
  lang: 'en',
  mode: GameMode.classic,
  length: 5,
  tries: 6,
  pool: 3000,
  answers: const ['slate'],
  won: true,
  guesses: [
    for (var i = 0; i < 2; i++)
      GuessRow(
        game: 0,
        n: i,
        word: ['crane', 'slate'][i],
        skill: 70,
        luck: 5,
        risk: 30,
        gain: .4,
        before: 100 - i * 10,
        after: 90 - i * 10,
      ),
  ],
  hinted: hinted,
  unscored: unscored,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  test('a game row keeps that a hint was used, as a row and as a map', () {
    final g = add(History(), hinted: true);
    expect(GameRow.fromAny(g.toRow()).hinted, isTrue);
    expect(GameRow.fromAny(g.toJson()).hinted, isTrue);
    final plain = add(History());
    expect(plain.toRow().length, lessThan(g.toRow().length));
    expect(GameRow.fromAny(plain.toRow()).hinted, isFalse);
    // with the unscored flag too
    final both = add(History(), hinted: true, unscored: true);
    final back = GameRow.fromAny(both.toRow());
    expect(back.hinted, isTrue);
    expect(back.unscored, isTrue);
  });

  testWidgets('the history list puts a bulb on a game played with a hint', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      );
    });
    await tester.binding.setSurfaceSize(const Size(420, 1900));
    await appState.load();
    appState.lang = 'en';
    final h = History();
    final a = add(h, hinted: true);
    final b = add(h);
    appState.history = h;
    await tester.pumpWidget(
      const MaterialApp(home: HistoryPage(), onGenerateRoute: onGenerateRoute),
    );
    await tester.pump();
    expect(find.byKey(ValueKey('hinted-${a.id}')), findsOneWidget);
    expect(find.byKey(ValueKey('hinted-${b.id}')), findsNothing);
  });
}
