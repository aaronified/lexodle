import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

LogicalKeyboardKey _key(String ch) => LogicalKeyboardKey(ch.codeUnitAt(0));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  test('the streak a daily left: 0 the day it was lost (#309)', () async {
    await appState.load();
    final today = dailyDate();
    final yesterday = dailyShift(today, -1);
    appState.recordDaily(yesterday, dailySolved, lang: 'en');
    appState.recordDaily(today, dailyMissed, lang: 'en');
    expect(appState.dailyStreakAt('en', GameMode.classic, today), 0);
    expect(appState.dailyStreakAt('en', GameMode.classic, yesterday), 1);
    // each mode keeps its own
    expect(appState.dailyStreakAt('en', GameMode.blind, yesterday), 0);
  });

  testWidgets('a lost blind daily does not show the classic streak (#309)', (
    tester,
  ) async {
    late WordBank bank;
    await tester.runAsync(() async {
      final langs = await WordBank.languages();
      bank = await WordBank.load(langs.firstWhere((l) => l.code == 'en'));
    });
    await tester.binding.setSurfaceSize(const Size(420, 1900));
    await appState.load();
    appState.lang = 'en';
    final today = dailyDate();
    // the classic daily of today was won: its streak is 1 or more
    appState.recordDaily(today, dailySolved, lang: 'en');
    final classic = appState.dailyStreak;
    expect(classic, greaterThan(0));
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          bank: bank,
          mode: GameMode.blind,
          daily: Daily(today, 'crane', length: 5, tries: 1),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    for (final ch in 'stare'.split('')) {
      await tester.sendKeyEvent(_key(ch), character: ch);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.textContaining('· streak 0 ·'), findsOneWidget);
    expect(find.textContaining('· streak $classic ·'), findsNothing);
  });
}
