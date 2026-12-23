import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/home.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

LogicalKeyboardKey _key(String ch) => LogicalKeyboardKey(ch.codeUnitAt(0));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    dailyClock = () => DateTime(2026, 10, 28, 12);
  });
  tearDown(() => dailyClock = DateTime.now);

  Uri uriOf(Puzzle p) => Uri.parse(p.link.substring(p.link.indexOf('#') + 1));

  group('the link', () {
    test('a puzzle reads back, with its guesses', () {
      final p = Puzzle.hashed(
        'fr',
        GameMode.quartet,
        length: 5,
        tries: 9,
        answers: ['crane', 'light', 'house', 'dying'],
        guesses: ['abcde', 'fghij'],
      );
      expect(p.link, startsWith(puzzleBase));
      expect(p.link, isNot(contains('crane')));
      expect(uriOf(p).path, Routes.puzzle);
      final back = Puzzle.parse(uriOf(p))!;
      expect(back.lang, 'fr');
      expect(back.mode, GameMode.quartet);
      expect((back.length, back.tries), (5, 9));
      expect(back.hashes, p.hashes);
      expect(back.guesses, ['abcde', 'fghij']);
    });

    test('without guesses the link has none', () {
      final p = Puzzle.hashed(
        'en',
        GameMode.classic,
        length: 5,
        tries: 6,
        answers: ['crane'],
      );
      expect(p.link, isNot(contains('&g=')));
      expect(Puzzle.parse(uriOf(p))!.guesses, isEmpty);
    });

    test('the hash is the same everywhere, and tells words apart', () {
      expect(wordHash('crane'), wordHash('crane'));
      expect(wordHash('crane'), hasLength(16));
      expect(wordHash('crane'), isNot(wordHash('crate')));
      expect(RegExp(r'^[0-9a-f]{16}$').hasMatch(wordHash('crane')), isTrue);
    });

    test('the link carries the draw of its words; without it, equal', () {
      for (final (draw, q) in [
        (Draw.sigmoid, '&dr=s'),
        (Draw.frequency, '&dr=f'),
        (Draw.equal, ''),
      ]) {
        final p = Puzzle.hashed(
          'en',
          GameMode.classic,
          length: 5,
          tries: 6,
          answers: ['crane'],
          guesses: ['slate'],
          draw: draw,
        );
        expect(
          p.link,
          endsWith('w=${wordHash('crane')}$q&g=slate'),
          reason: draw.name,
        );
        expect(Puzzle.parse(uriOf(p))!.draw, draw);
      }
      final old = Puzzle.parse(
        Uri.parse('/puzzle?l=en&m=classic&n=5&t=6&w=${wordHash('crane')}'),
      )!;
      expect(old.draw, Draw.equal);
    });

    test('a link that is not a puzzle is not one', () {
      final h = wordHash('crane');
      Puzzle? p(String q) => Puzzle.parse(Uri.parse('/puzzle?$q'));
      expect(p('l=en&m=classic&n=5&t=6&w=$h'), isNotNull);
      expect(p('m=classic&n=5&t=6&w=$h'), isNull, reason: 'no language');
      expect(p('l=en&n=5&t=6&w=$h'), isNull, reason: 'no mode');
      expect(p('l=en&m=blitz&n=5&t=6&w=$h'), isNull, reason: 'unknown mode');
      expect(p('l=EN!&m=classic&n=5&t=6&w=$h'), isNull, reason: 'odd language');
      expect(p('l=en&m=classic&n=5&t=6&w=$h.$h'), isNull, reason: 'one word');
      expect(p('l=en&m=quartet&n=5&t=9&w=$h'), isNull, reason: 'four words');
      expect(p('l=en&m=classic&n=5&t=6&w=nothex'), isNull);
      expect(p('l=en&m=classic&n=3&t=6&w=$h'), isNull, reason: 'length');
      expect(p('l=en&m=classic&n=5&t=0&w=$h'), isNull, reason: 'tries');
      expect(p('l=en&m=classic&n=5&t=2&w=$h&g=crane.slate.audio'), isNull);
      expect(p('l=en&m=classic&n=5&t=6&w=$h&g=cran'), isNull, reason: 'length');
      // a daily is named by its date alone (#284)
      expect(p('l=en&m=classic&d=2026-10-24')!.date, '2026-10-24');
      expect(p('l=en&m=classic&d=2026-1-24'), isNull, reason: 'odd date');
      expect(p('l=en&m=classic&d=someday'), isNull, reason: 'no date');
    });
  });

  group('opening a link', () {
    Future<WordBank> english(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;

    Future<void> open(WidgetTester tester, String link) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      await tester.pumpWidget(
        MaterialApp(
          initialRoute: link,
          onGenerateRoute: onGenerateRoute,
          onGenerateInitialRoutes: onGenerateInitialRoutes,
        ),
      );
      await tester.pump();
      await tester.runAsync(() => Future.delayed(const Duration(seconds: 2)));
      await tester.pumpAndSettle();
    }

    String routeOf(Puzzle p) => p.link.substring(p.link.indexOf('#') + 1);

    testWidgets('a classic puzzle is played as an ordinary game, scored', (
      tester,
    ) async {
      final bank = await english(tester);
      final answer = bank.answers(5)[100];
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.classic,
            length: 5,
            tries: 6,
            answers: [answer],
          ),
        ),
      );
      expect(find.byType(GamePage), findsOneWidget);
      // the title is the flag, the mode's icon and the length and tries
      expect(find.textContaining('5 letters · 6 tries'), findsOneWidget);
      // the colours and the tries left, no skill or luck while playing
      expect(find.text('6 tries left'), findsOneWidget);
      for (final ch in answer.split('')) {
        await tester.sendKeyEvent(_key(ch), character: ch);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('solved in 1 of 6'), findsOneWidget);
      expect(find.text('not scored'), findsNothing);
      // it counts, and is no daily
      expect(appState.history.scoredGames, hasLength(1));
      expect(appState.stats.played, 1);
      expect(appState.dailyLogOf('en'), isEmpty);
      expect(appState.unlockedCount, greaterThan(0));
    });

    testWidgets('a puzzle is scored under the draw its link names', (
      tester,
    ) async {
      final bank = await english(tester);
      for (final mode in [GameMode.classic, GameMode.quartet]) {
        final words = [
          for (final i in [3, 30, 300, 1000].take(mode.boards))
            bank.answers(5)[i],
        ];
        await tester.pumpWidget(const SizedBox());
        await open(
          tester,
          routeOf(
            Puzzle.hashed(
              'en',
              mode,
              length: 5,
              tries: 9,
              answers: words,
              draw: Draw.sigmoid,
            ),
          ),
        );
        final draw = mode.multi
            ? tester.widget<MultiGamePage>(find.byType(MultiGamePage)).draw
            : tester.widget<GamePage>(find.byType(GamePage)).draw;
        expect(draw, Draw.sigmoid, reason: mode.name);
      }
    });

    testWidgets('the length and the tries are the link\'s', (tester) async {
      final bank = await english(tester);
      final answer = bank.answers(7)[10];
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.classic,
            length: 7,
            tries: 4,
            answers: [answer],
          ),
        ),
      );
      expect(find.text('4 tries left'), findsOneWidget);
    });

    testWidgets('a quartet puzzle opens its four words', (tester) async {
      final bank = await english(tester);
      final words = [
        for (final i in [3, 30, 300, 1000]) bank.answers(5)[i],
      ];
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.quartet,
            length: 5,
            tries: 9,
            answers: words,
          ),
        ),
      );
      final page = tester.widget<MultiGamePage>(find.byType(MultiGamePage));
      expect(page.practice, isFalse);
      expect(page.linkKey, isNotNull);
      expect(page.daily!.answers, words);
      expect(page.daily!.tries, 9);
    });

    testWidgets('the language is the link\'s, not the player\'s', (
      tester,
    ) async {
      final bank = await english(tester);
      await appState.load();
      appState.setup(lang: 'fr');
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.classic,
            length: 5,
            tries: 6,
            answers: [bank.answers(5)[7]],
          ),
        ),
      );
      expect(find.byType(GamePage), findsOneWidget);
      expect(
        tester.widget<GamePage>(find.byType(GamePage)).bank.language.code,
        'en',
      );
    });

    testWidgets('a link whose word is not in the list goes home', (
      tester,
    ) async {
      await english(tester);
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.classic,
            length: 5,
            tries: 6,
            answers: ['zzzzz'],
          ),
        ),
      );
      expect(find.byType(GamePage), findsNothing);
      expect(find.byType(HomePage), findsWidgets);
      await open(tester, '/puzzle?l=xx&m=classic');
      expect(find.byType(GamePage), findsNothing);
    });

    testWidgets('a link with the guesses opens already played', (tester) async {
      final bank = await english(tester);
      final answer = bank.answers(5)[50];
      appState.stats = Stats();
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.classic,
            length: 5,
            tries: 6,
            answers: [answer],
            guesses: ['crane', 'slate'],
          ),
        ),
      );
      expect(find.byType(GamePage), findsOneWidget);
      expect(find.text('4 tries left'), findsOneWidget);
      expect(appState.history.games, isEmpty);
      expect(appState.stats.played, 0);
    });

    testWidgets(
      'the share sheet copies the text and the link, without squares',
      (tester) async {
        final bank = await english(tester);
        final answer = bank.answers(5)[200];
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await open(
          tester,
          routeOf(
            Puzzle.hashed(
              'en',
              GameMode.classic,
              length: 5,
              tries: 6,
              answers: [answer],
              draw: Draw.sigmoid,
            ),
          ),
        );
        // nothing is shared while the game is played: the link would carry
        // the answer, hashed
        expect(find.byKey(const ValueKey('share-result')), findsNothing);
        for (final w in ['crane', answer]) {
          for (final ch in w.split('')) {
            await tester.sendKeyEvent(_key(ch), character: ch);
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pumpAndSettle();
        }
        // the end sheet's share opens the sheet; copy sends the text and the
        // link (#284)
        await tester.ensureVisible(find.byKey(const ValueKey('share-result')));
        await tester.tap(find.byKey(const ValueKey('share-result')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('share-copy')));
        await tester.pump();
        expect(find.text('copied'), findsOneWidget);
        expect(copied, isNot(contains(answer)), reason: 'the word is hashed');
        expect(copied, isNot(contains('crane')), reason: 'the guesses hidden');
        expect(copied, contains(wordHash(answer)));
        expect(copied, isNot(contains('&g=')));
        for (final square in ['🟩', '🟨', '⬜', '⬛']) {
          expect(copied, isNot(contains(square)), reason: 'no squares');
        }
        final link = Uri.parse(copied!.substring(copied!.indexOf('#') + 1));
        // and says how the word was drawn, for whoever opens it next
        expect(Puzzle.parse(link)!.draw, Draw.sigmoid);
        expect(Puzzle.parse(uriOf(Puzzle.parse(link)!))!.answersIn(bank), [
          answer,
        ]);
        // the link carries the sender, and the guesses, hidden
        final sender = LinkSender.parse(link.queryParameters)!;
        expect(sender.guesses, ['crane', answer]);
        expect(sender.id, appState.senderId);
      },
    );

    testWidgets('the link of a shared quartet says how its words were drawn', (
      tester,
    ) async {
      final bank = await english(tester);
      final answers = [
        for (final i in [3, 30, 300, 1000]) bank.answers(5)[i],
      ];
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await open(
        tester,
        routeOf(
          Puzzle.hashed(
            'en',
            GameMode.quartet,
            length: 5,
            tries: 9,
            answers: answers,
            draw: Draw.sigmoid,
          ),
        ),
      );
      for (final w in answers) {
        for (final ch in w.split('')) {
          await tester.sendKeyEvent(_key(ch), character: ch);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(find.byKey(const ValueKey('share-result')));
      await tester.tap(find.byKey(const ValueKey('share-result')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('share-copy')));
      await tester.pump();
      final link = Uri.parse(copied!.substring(copied!.indexOf('#') + 1));
      expect(Puzzle.parse(link)!.draw, Draw.sigmoid);
    });

    testWidgets('a game can be shared once over, not while it is played', (
      tester,
    ) async {
      final bank = await english(tester);
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await appState.load();
      appState.setup(lang: 'en', length: 5, tries: 6);
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(bank: bank),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('share-result')), findsNothing);
      final answer =
          (tester.state(find.byType(GamePage)) as dynamic).answer as String;
      for (final ch in answer.split('')) {
        await tester.sendKeyEvent(_key(ch), character: ch);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('share-result')), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: GamePage(bank: bank, daily: Daily.of(bank, '2026-10-24')),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('share-result')), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        MaterialApp(
          home: MultiGamePage(
            bank: bank,
            daily: DailyMulti.of(bank, GameMode.quartet, '2026-10-24'),
          ),
          onGenerateRoute: onGenerateRoute,
        ),
      );
      await tester.pump();
      expect(find.byKey(const ValueKey('share-result')), findsNothing);
    });
  });
}
