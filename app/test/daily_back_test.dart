import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/my_dailies.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/today_prefs.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Back on a solved daily leaves it, and never shows that daily again (#383).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    dailyClock = DateTime.now;
    TrustedClock.reset();
    await appState.load();
    appState.setup(lang: 'en', mode: GameMode.classic);
    appState.myDailies = MyDailies();
    appState.todaySort = TodaySort.status;
    appState.dailyOrder = [];
    appState.daily.clear();
    for (final m in GameMode.standard) {
      appState.dailyLogOf('en', m).clear();
    }
  });
  tearDown(TrustedClock.reset);

  Future<String> answerOf(WidgetTester tester) async {
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    return Daily.of(bank)!.answer;
  }

  Future<void> showToday(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: TodayPage()),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
  }

  /// Waits for the daily's words to load and the game to show.
  Future<void> settleGame(WidgetTester tester) async {
    for (var i = 0; i < 20 && find.byType(GamePage).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.byType(GamePage), findsWidgets);
  }

  Future<void> solve(WidgetTester tester, String answer) async {
    for (final ch in answer.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey(ch.codeUnitAt(0)),
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.text('solved in 1 of 6'), findsOneWidget);
  }

  Future<void> back(WidgetTester tester) async {
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
  }

  testWidgets('back on a solved daily goes back to today', (tester) async {
    final answer = await answerOf(tester);
    await showToday(tester);
    await tester.tap(find.byKey(const ValueKey('today-row-classic')));
    await settleGame(tester);
    await solve(tester, answer);
    await back(tester);
    expect(find.byType(GamePage), findsNothing);
    expect(find.byType(TodayPage), findsOneWidget);
  });

  testWidgets('a second tap while the clock is asked opens the daily once', (
    tester,
  ) async {
    // the clock is stale and its server is slow: the tap waits on it, and
    // the player taps again
    final answered = Completer<http.Response>();
    TrustedClock.clientFactory = () => MockClient((_) => answered.future);
    final answer = await answerOf(tester);
    await showToday(tester);
    final row = find.byKey(const ValueKey('today-row-classic'));
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(row);
    await tester.pump(const Duration(milliseconds: 300));
    answered.complete(http.Response('', 500));
    await tester.pump();
    await settleGame(tester);
    await solve(tester, answer);
    await back(tester);
    // not the same daily again, under the one just left
    expect(find.byType(GamePage), findsNothing);
    expect(find.byType(TodayPage), findsOneWidget);
  });
}
