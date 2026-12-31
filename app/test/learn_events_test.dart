// The lessons of classic and blind record what their learn achievements count.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/guess_page.dart';
import 'package:lexodle/learn_log.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/master_game.dart';
import 'package:lexodle/master_page.dart';
import 'package:lexodle/maths_page.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.learnLog = LearnLog();
    appState.achOf('').clear();
    appState.setup(lang: 'en', length: 5);
  });

  Future<WordBank> bankOf(WidgetTester tester) async => (await tester.runAsync(
    () async => WordBank.load(
      (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
    ),
  ))!;

  Future<void> tall(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  for (final (kind, mode, id) in [
    (MasterKind.classic, GameMode.classic, 'learn_words'),
    (MasterKind.blind, GameMode.blind, 'learn_words_blind'),
  ]) {
    testWidgets('a word solved in how to master ${kind.name} is recorded', (
      tester,
    ) async {
      final bank = await bankOf(tester);
      final game = MasterGame(
        bank: bank,
        kind: kind,
        length: 5,
        answer: 'prism',
        analyse: true,
      );
      await tall(tester);
      await tester.pumpWidget(
        MaterialApp(
          home: MasterPage(bank: bank, kind: kind, game: game),
        ),
      );
      for (final ch in 'prism'.split('')) {
        game.type(ch);
      }
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      // the guess is scored off the screen's thread
      for (var i = 0; i < 200 && appState.learnLog.events.isEmpty; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pump(const Duration(seconds: 10));
      expect(appState.learnLog.events, hasLength(1));
      final e = appState.learnLog.events.single;
      expect(e.kind, LearnKind.free);
      expect(e.mode, mode);
      expect(e.hints, 0);
      expect(e.avgSkill, greaterThan(0));
      expect(appState.achOf('')[id], isNotNull);
    });
  }

  testWidgets('ten answers in guess the best are one round', (tester) async {
    final bank = await bankOf(tester);
    await tall(tester);
    await tester.pumpWidget(MaterialApp(home: GuessPage(bank: bank, seed: 3)));
    final option = find.byKey(const ValueKey('guess-option-0'));
    for (var i = 0; i < drillRoundLength; i++) {
      for (var j = 0; j < 600 && option.evaluate().isEmpty; j++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(appState.learnLog.events, isEmpty, reason: 'after $i');
      await tester.tap(option);
      await tester.pump(const Duration(milliseconds: 400));
      if (i == drillRoundLength - 1) break;
      final next = find.byKey(const ValueKey('guess-next'));
      await tester.ensureVisible(next);
      await tester.tap(next);
      await tester.pump(const Duration(milliseconds: 400));
    }
    await tester.pump(const Duration(seconds: 5));
    final e = appState.learnLog.events.single;
    expect(e.kind, LearnKind.choose);
    expect(e.mode, GameMode.classic);
    expect(e.questions, drillRoundLength);
    expect(appState.achOf('')['learn_rounds']!.value, 1);
  });

  testWidgets('the maths screen works out an example and shows its four tabs', (
    tester,
  ) async {
    final bank = await bankOf(tester);
    await tall(tester);
    await tester.pumpWidget(MaterialApp(home: MathsPage(bank: bank)));
    final slider = find.byKey(const ValueKey('maths-slider'));
    for (var i = 0; i < 3000 && slider.evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(slider, findsOneWidget);
    for (final tab in MathsTab.values) {
      final pill = find.byKey(ValueKey('maths-tab-${tab.name}'));
      await tester.ensureVisible(pill);
      await tester.tap(pill);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab.name);
    }
  });
}
