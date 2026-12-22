import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/sender_boards.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
  });

  Future<WordBank> english(WidgetTester tester) async {
    final bank = (await tester.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
    await tester.runAsync(appState.load);
    appState.setup(lang: 'en');
    appState.history.games.clear();
    appState.progress = {};
    return bank;
  }

  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
    await tester.pumpAndSettle();
  }

  Future<void> open(WidgetTester tester, String link) async {
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      MaterialApp(
        initialRoute: link.substring(link.indexOf('#') + 1),
        onGenerateRoute: onGenerateRoute,
        onGenerateInitialRoutes: onGenerateInitialRoutes,
      ),
    );
    await settle(tester);
  }

  Future<void> play(WidgetTester tester, String word) async {
    for (final ch in word.split('')) {
      await tester.sendKeyEvent(
        LogicalKeyboardKey.findKeyByKeyId(ch.codeUnitAt(0))!,
        character: ch,
      );
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(tester);
  }

  /// What a sender's page must leave as it found it.
  String kept() => jsonEncode([
    appState.history.games.length,
    appState.stats.played,
    appState.stats.wins,
    appState.lexBalance,
    appState.unlockedCount,
    appState.progress,
    appState.linkGames.counted,
  ]);

  Finder chip(String id) => find.byKey(ValueKey('sender-chip-$id'));
  final you = find.byKey(const ValueKey('you-chip'));

  /// A link to a fresh game of [mode] sent by maya (who guessed [theirs] of
  /// the words), and its words.
  (String, List<String>) shared(
    WordBank bank,
    GameMode mode,
    List<String> Function(List<String> answers) theirs,
  ) {
    final all = bank.answers(5);
    final answers = [for (var i = 0; i < mode.boards; i++) all[200 + i * 7]];
    final link = linkWithSender(
      Puzzle.hashed(
        'en',
        mode,
        length: 5,
        tries: mode.multi ? 9 : 6,
        answers: answers,
      ).link,
      LinkSender(name: 'maya', id: 'k3x7', guesses: theirs(answers)),
    );
    return (link, answers);
  }

  testWidgets('blind: a sender\'s colours are on their board', (tester) async {
    final bank = await english(tester);
    final all = bank.answers(5);
    final answer = all[200], other = all[11];
    final link = linkWithSender(
      Puzzle.hashed(
        'en',
        GameMode.blind,
        length: 5,
        tries: dailyTriesOf(GameMode.blind),
        answers: [answer],
      ).link,
      LinkSender(
        name: 'maya',
        id: 'k3x7',
        guesses: [other, answer],
        colours: const ['yx---', '-----'],
      ),
    );
    await open(tester, link);
    await play(tester, answer);
    await tester.tap(chip('k3x7'));
    await settle(tester);
    expect(tester.takeException(), isNull);
    final page = tester.state<State<GamePage>>(find.byType(GamePage).last);
    final notes = (page as dynamic).notes as List;
    expect(notes[0].take(2).toList(), [Mark.present, Mark.absent]);
  });

  for (final mode in [GameMode.classic, GameMode.quartet]) {
    testWidgets('${mode.name}: boards open after you finish, and back', (
      tester,
    ) async {
      final bank = await english(tester);
      final other = bank.answers(5)[11];
      final (link, answers) = shared(bank, mode, (a) => [other, ...a]);
      await open(tester, link);
      final page = find.byType(mode.multi ? MultiGamePage : GamePage);
      expect(you, findsNothing);
      await tester.tap(chip('k3x7'));
      await tester.pump();
      expect(find.text('maya’s boards open once you finish'), findsOneWidget);
      // the game is still there to be played
      for (final a in answers) {
        await play(tester, a);
      }
      expect(you, findsOneWidget);
      expect(find.byKey(const ValueKey('compare')), findsOneWidget);
      final before = kept();

      await tester.tap(chip('k3x7'));
      await settle(tester);
      expect(tester.takeException(), isNull);
      // their game: their first guess, which you never made, and their result
      final n = answers.length + 1;
      expect(
        find.text(mode.multi ? 'solved all 4 in $n of 9' : 'solved in $n of 6'),
        findsOneWidget,
      );
      expect(find.textContaining('time '), findsNothing);
      expect(find.byKey(const ValueKey('earned-fold')), findsNothing);
      expect(find.byKey(const ValueKey('share-result')), findsNothing);
      expect(find.byKey(const ValueKey('compare')), findsNothing);
      expect(find.text('replay'), findsNothing);
      expect(find.text('not scored'), findsNothing);
      expect(page, findsOneWidget);
      expect(kept(), before);

      await tester.tap(you);
      await settle(tester);
      expect(find.textContaining('time '), findsOneWidget);
      expect(find.byKey(const ValueKey('compare')), findsOneWidget);
      // and the system's back does the same
      await tester.tap(chip('k3x7'));
      await settle(tester);
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.textContaining('time '), findsOneWidget);
      expect(kept(), before);
    });

    testWidgets('${mode.name}: a link played already opens the end sheet', (
      tester,
    ) async {
      final bank = await english(tester);
      final other = bank.answers(5)[11];
      final (link, answers) = shared(bank, mode, (a) => a);
      await open(tester, link);
      for (final w in [other, ...answers]) {
        await play(tester, w);
      }
      final before = kept();
      final medals = find.byKey(const ValueKey('earned-fold'));
      final earned = medals.evaluate().length;
      final time = (tester.widget<Text>(find.textContaining('time '))).data;
      await open(tester, link);
      expect(tester.takeException(), isNull);
      expect(
        find.text('played on this phone already: here is how it went'),
        findsOneWidget,
      );
      expect(
        find.byType(mode.multi ? MultiGamePage : GamePage),
        findsOneWidget,
      );
      expect(find.text(time!), findsOneWidget);
      expect(medals, findsNWidgets(earned));
      expect(find.byKey(const ValueKey('compare')), findsOneWidget);
      expect(find.text('not scored'), findsNothing);
      // the player's own game can still be sent back
      expect(find.byKey(const ValueKey('share-result')), findsOneWidget);
      await tester.tap(chip('k3x7'));
      await settle(tester);
      expect(find.textContaining('time '), findsNothing);
      await tester.tap(you);
      await settle(tester);
      expect(kept(), before);
    });
  }

  testWidgets('a board that cannot be played back says so', (tester) async {
    final bank = await english(tester);
    final (link, answers) = shared(bank, GameMode.classic, (_) => ['zzzzz']);
    await open(tester, link);
    await play(tester, answers.single);
    await tester.tap(chip('k3x7'));
    await tester.pump();
    expect(find.text('their board cannot be shown'), findsOneWidget);
    expect(find.byType(GamePage), findsOneWidget);
    expect(find.textContaining('time '), findsOneWidget);
  });

  testWidgets('a mastermind that is not a daily cannot be shown', (
    tester,
  ) async {
    final bank = await english(tester);
    GameRow game(String daily) => GameRow(
      id: 0,
      at: 0,
      lang: 'en',
      mode: GameMode.mastermind,
      length: 5,
      tries: 0,
      pool: 100,
      answers: [''],
      won: true,
      daily: daily,
    );
    final maya = LinkSender(name: 'maya', id: 'k3x7', guesses: ['crane']);
    expect(boardsCanShow(bank, game(''), maya), isFalse);
    expect(boardsCanShow(bank, game('2026-10-20'), maya), isTrue);
  });
}
