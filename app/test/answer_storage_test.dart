import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<WordBank> _english(WidgetTester tester) async => (await tester.runAsync(
  () async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
  ),
))!;

Future<void> _word(WidgetTester tester, String w) async {
  for (final ch in w.split('')) {
    await tester.sendKeyEvent(
      LogicalKeyboardKey(ch.codeUnitAt(0)),
      character: ch,
    );
  }
  await tester.pump();
}

Future<void> _enter(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
}

Future<void> _clear(WidgetTester tester, int n) async {
  for (var i = 0; i < n; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
  }
  await tester.pump();
}

final _bad = find.byWidgetPredicate((w) => w is MarkTile && w.bad);
final _share = find.byKey(const ValueKey('share-result'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({'seenHowTo': true}));

  Future<void> show(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(home: page, onGenerateRoute: onGenerateRoute),
    );
    await tester.pump();
  }

  group('a game in play keeps its answer hashed', () {
    test('a saved answer is found back among the words', () {
      final h = savedAnswerHash('crane');
      expect(h, isNot(contains('crane')));
      expect(h, isNot(wordHash('crane')), reason: 'not the link\'s hash');
      expect(savedAnswersIn(['slate', 'crane'], [h]), ['crane']);
      expect(savedAnswersIn(['slate'], [h]), isNull);
    });

    test('an old save loses its plain answers', () {
      final games = <String, Map<String, dynamic>>{
        'p|en|classic|5|6': {'a': 'crane', 'g': <String>[]},
        'p|en|quartet|5|9': {
          'a': ['crane', 'slate', 'brick', 'mount'],
        },
        'p|en|mastermind|5|0': {'a': ''},
        'd|en|2026-10-24|classic': {'a': 'ghost', 'g': <String>[]},
        'p|en|blind|5|10': {'g': <String>[]},
      };
      expect(AppState.hideSavedAnswers(games), isTrue);
      final all = jsonEncode(games);
      for (final w in ['"crane"', '"slate"', '"ghost"']) {
        expect(all, isNot(contains(w)));
      }
      expect(games['p|en|classic|5|6']!['ah'], savedAnswerHash('crane'));
      expect(games['p|en|quartet|5|9']!['ah'], [
        for (final w in ['crane', 'slate', 'brick', 'mount'])
          savedAnswerHash(w),
      ]);
      expect(games['p|en|mastermind|5|0']!.containsKey('ah'), isFalse);
      expect(games['d|en|2026-10-24|classic']!.containsKey('ah'), isFalse);
      expect(AppState.hideSavedAnswers(games), isFalse, reason: 'once only');
    });

    testWidgets('a free game is saved without its answer and resumes', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 6);
      final bank = await _english(tester);
      await show(tester, GamePage(bank: bank, random: Random(7)));
      final answer = (tester.state(find.byType(GamePage)) as dynamic).answer;
      final guess = bank.answers(5).firstWhere((w) => w != answer);
      await _word(tester, guess);
      await _enter(tester);
      final saved = appState.progressFor('p|en|classic|5|6')!;
      expect(saved.containsKey('a'), isFalse);
      expect(saved['ah'], savedAnswerHash(answer as String));
      expect(jsonEncode(saved), isNot(contains('"$answer"')));

      await show(tester, GamePage(bank: bank, random: Random(99)));
      final state = tester.state(find.byType(GamePage)) as dynamic;
      expect(state.answer, answer);
      expect(state.guesses, [guess]);
    });

    testWidgets('an answer no longer in the list starts a new game', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 6);
      final bank = await _english(tester);
      appState.saveProgress('p|en|classic|5|6', {
        'ah': savedAnswerHash('qqqqq'),
        'g': [bank.answers(5)[3]],
      });
      await show(tester, GamePage(bank: bank, random: Random(7)));
      final state = tester.state(find.byType(GamePage)) as dynamic;
      expect(state.guesses, isEmpty);
      expect(bank.answers(5), contains(state.answer));
    });

    testWidgets('a free quartet is saved without its words and resumes', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.quartet);
      final bank = await _english(tester);
      await show(tester, MultiGamePage(bank: bank));
      final game = (tester.state(find.byType(MultiGamePage)) as dynamic).game;
      final words = [for (final b in game.boards) b.answer as String];
      final guess = bank.answers(5).firstWhere((w) => !words.contains(w));
      await _word(tester, guess);
      await _enter(tester);
      final key = 'p|en|quartet|5|${triesFor(GameMode.quartet, 6)}';
      final saved = appState.progressFor(key)!;
      expect(saved.containsKey('a'), isFalse);
      for (final w in words) {
        expect(jsonEncode(saved), isNot(contains('"$w"')));
      }

      await show(tester, MultiGamePage(bank: bank));
      final back = (tester.state(find.byType(MultiGamePage)) as dynamic).game;
      expect([for (final b in back.boards) b.answer], words);
      expect(back.guesses, [guess]);
    });

    testWidgets('a daily in play saves no answer', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      final bank = await _english(tester);
      appState.dailyIntroSeen = true;
      final d = Daily.of(bank)!;
      await show(tester, GamePage(bank: bank, daily: d));
      final guess = bank.answers(5).firstWhere((w) => w != d.answer);
      await _word(tester, guess);
      await _enter(tester);
      final saved = appState.progress.entries
          .where((e) => e.key.startsWith('d|'))
          .map((e) => e.value)
          .toList();
      expect(saved, isNotEmpty);
      for (final s in saved) {
        expect(s.containsKey('a'), isFalse);
        expect(s.containsKey('ah'), isFalse);
      }
    });
  });

  group('the link is shared once the game is over', () {
    testWidgets('classic', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 6);
      final bank = await _english(tester);
      await show(tester, GamePage(bank: bank, random: Random(3)));
      final answer =
          (tester.state(find.byType(GamePage)) as dynamic).answer as String;
      expect(_share, findsNothing);
      await _word(tester, bank.answers(5).firstWhere((w) => w != answer));
      await _enter(tester);
      expect(_share, findsNothing);
      await _word(tester, answer);
      await _enter(tester);
      expect(_share, findsOneWidget);
    });

    testWidgets('quartet', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.quartet);
      final bank = await _english(tester);
      await show(tester, MultiGamePage(bank: bank));
      final game = (tester.state(find.byType(MultiGamePage)) as dynamic).game;
      final words = [for (final b in game.boards) b.answer as String];
      expect(_share, findsNothing);
      for (final (i, w) in words.indexed) {
        await _word(tester, w);
        await _enter(tester);
        if (i < words.length - 1) expect(_share, findsNothing);
      }
      expect(_share, findsOneWidget);
    });
  });

  group('an answer added to the list', () {
    testWidgets('is red as it is typed, like any word not in the list, '
        'and still wins', (tester) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      final bank = (await _english(tester)).withWord('qzxjk');
      expect(bank.added, {'qzxjk'});
      expect(bank.valid, contains('qzxjk'));
      await show(
        tester,
        GamePage(bank: bank, daily: const Daily('', 'qzxjk'), practice: true),
      );
      // a word in the list is not red
      await _word(tester, bank.answers(5).first);
      expect(_bad, findsNothing);
      await _clear(tester, 5);
      // a word that is not in the list is red
      await _word(tester, 'zzzzq');
      expect(_bad, findsNWidgets(5));
      await _clear(tester, 5);
      // and so is the added answer: nothing tells it apart
      await _word(tester, 'qzxjk');
      expect(_bad, findsNWidgets(5));
      await _enter(tester);
      final state = tester.state(find.byType(GamePage)) as dynamic;
      expect(state.over, isTrue);
      expect(state.won, isTrue);
    });
  });
}
