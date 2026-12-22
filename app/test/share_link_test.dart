import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/link_gate.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/review.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/solver_gate.dart';
import 'package:lexodle/store.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The key of a letter; a sign of an equation is told by its character alone.
LogicalKeyboardKey _key(String ch) => RegExp('[a-z]').hasMatch(ch)
    ? LogicalKeyboardKey(ch.codeUnitAt(0))
    : LogicalKeyboardKey.keyA;

const _squares = ['🟩', '🟨', '⬜', '⬛', '🟥', '🟦'];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'seenHowTo': true,
      'dailyIntroSeen': true,
    });
    dailyClock = () => DateTime(2026, 10, 28, 12);
  });
  tearDown(() => dailyClock = DateTime.now);

  group('the text of a share (#284)', () {
    const classic = ShareResult(
      mode: GameMode.classic,
      date: '2026-12-17',
      result: 'solved in 4 of 6',
      skill: 64,
      luck: 39,
      risk: 62,
      hints: 1,
      tries: [
        ShareTry(89, luck: 58, risk: 32),
        ShareTry(66, luck: 48, risk: 16, hinted: true),
        ShareTry(2, luck: 0, risk: 100),
        ShareTry(99, luck: 50, risk: 100),
      ],
    );

    test('has no squares: who, the day, the result, the numbers, the link', () {
      final t = classic.text(name: 'maya', link: 'https://x/#/puzzle?l=en');
      for (final s in _squares) {
        expect(t, isNot(contains(s)));
      }
      expect(
        t,
        'maya · lexodle daily · thu 17 dec\n'
        'classic · solved in 4 of 6 · 1 hint\n'
        'skill 64 · luck +39% · risk 62\n'
        '\n'
        'each try: skill · luck · risk\n'
        '1  89 · +58% · 32\n'
        '2  66 · +48% · 16 (hint)\n'
        '3  2 · 0% · 100\n'
        '4  99 · +50% · 100\n'
        '\n'
        'https://x/#/puzzle?l=en',
      );
    });

    test('without a name, and for a game that is not a daily', () {
      const free = ShareResult(
        mode: GameMode.classic,
        result: 'solved in 1 of 6',
        skill: 100,
        luck: 0,
        tries: [ShareTry(100, luck: 0)],
      );
      final t = free.text(link: 'L');
      expect(t.split('\n').first, 'lexodle');
      expect(t, contains('1  100 · 0% · –'));
    });

    test('a quartet has no risk, and says where each board was solved', () {
      const q = ShareResult(
        mode: GameMode.quartet,
        date: '2026-12-17',
        result: 'solved all 4 in 6 of 9',
        extra: ['boards solved at 4 · 3 · 5 · 6'],
        skill: 88,
        luck: -8,
        hasRisk: false,
        tries: [ShareTry(93, luck: -27)],
      );
      final t = q.text(link: 'L');
      expect(t, contains('boards solved at 4 · 3 · 5 · 6'));
      expect(t, contains('skill 88 · luck \u22128%'));
      expect(t, isNot(contains('risk')));
      expect(t, contains('1  93 · \u221227%'));
    });
  });

  group('the sender a link carries', () {
    test('reads back, the guesses hidden from a chat', () {
      final s = LinkSender(
        name: 'alexandra-maria k',
        id: 'k3x7',
        colour: 2,
        guesses: ['crane', 'sloth', 'taken'],
      );
      expect(s.query, isNot(contains('crane')));
      final back = LinkSender.parse(Uri.splitQueryString(s.query))!;
      expect(back.name, 'alexandra-maria'); // (16 characters at most)
      expect((back.id, back.colour), ('k3x7', 2));
      expect(back.guesses, ['crane', 'sloth', 'taken']);
    });

    test('an equation\'s guesses read back', () {
      expect(revealGuesses(hideGuesses(['12+3=15', '3*5=15'])), [
        '12+3=15',
        '3*5=15',
      ]);
    });

    test('no id, a damaged id or damaged guesses', () {
      expect(LinkSender.parse({'by': 'maya'}), isNull);
      expect(LinkSender.parse({'id': 'K3X7!'}), isNull);
      final s = LinkSender.parse({'id': 'k3x7', 'r': '%%%', 'c': '99'})!;
      expect(s.guesses, isEmpty);
      expect(s.colour, 0);
      expect(s.shown, 'someone');
    });

    test('one per id, a newer link replacing the older; 30 days kept', () {
      final day = Duration.millisecondsPerDay;
      final keep = LinkSenders()
        ..add('k', LinkSender(name: 'sam', id: 'aaaa'), 0)
        ..add('k', LinkSender(name: 'sam', id: 'bbbb'), day)
        ..add('k', LinkSender(name: 'sammy', id: 'aaaa'), 2 * day);
      expect([for (final s in keep.of('k')) s.name], ['sam', 'sammy']);
      final back = LinkSenders.fromJson(keep.toJson());
      expect(back.of('k').length, 2);
      back.prune(33 * day);
      expect(back.of('k'), isEmpty);
    });

    test('the result each sender is shown with', () {
      LinkSender s(List<String> g) => LinkSender(id: 'abcd', guesses: g);
      expect(senderResult(s(['crane', 'taken']), ['taken']), '2');
      expect(senderResult(s(['crane', 'slate']), ['taken']), '✕');
      expect(
        senderResult(s(['a', 'b', 'c']), ['a', 'b', 'c', 'd']),
        '✕ 3 of 4',
      );
      expect(senderResult(s(['x', 'y']), const []), '2');
    });
  });

  group('the identity of a game', () {
    test('a daily by its day, any other game by its words', () {
      expect(
        dailyGameKey('en', GameMode.quartet, '2026-12-17'),
        'd|en|quartet|2026-12-17',
      );
      final k = wordsGameKey(
        'en',
        GameMode.classic,
        length: 5,
        tries: 6,
        answers: ['taken'],
      );
      expect(k, 'w|en|classic|5|6|${wordHash('taken')}');
      expect(k, isNot(contains('taken')));
    });

    test('a daily link opens today, an earlier day as a free game', () {
      final today = dailyDate();
      expect(dailyLinkDay('en', GameMode.classic, today)!.practice, isFalse);
      final past = dailyLinkDay('en', GameMode.classic, '2026-10-20')!;
      expect(
        (past.date, past.practice, past.past),
        ('2026-10-20', false, true),
      );
      expect(dailyLinkDay('en', GameMode.classic, '2026-11-20'), isNull);
    });
  });

  group('opening a shared link', () {
    Future<WordBank> english(WidgetTester tester) async =>
        (await tester.runAsync(
          () async => WordBank.load(
            (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
          ),
        ))!;

    Future<void> open(WidgetTester tester, String link) async {
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await tester.pumpWidget(const SizedBox());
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

    Future<void> play(WidgetTester tester, String word) async {
      for (final ch in word.split('')) {
        await tester.sendKeyEvent(_key(ch), character: ch);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }

    String routeOf(String link) => link.substring(link.indexOf('#') + 1);

    testWidgets('a game is played once; opened again, it shows how it went', (
      tester,
    ) async {
      final bank = await english(tester);
      await appState.load();
      final answer = bank.answers(5)[120];
      final link = linkWithSender(
        Puzzle.hashed(
          'en',
          GameMode.classic,
          length: 5,
          tries: 6,
          answers: [answer],
        ).link,
        LinkSender(name: 'maya', id: 'k3x7', guesses: [answer]),
      );
      await open(tester, routeOf(link));
      expect(find.byType(GamePage), findsOneWidget);
      // who sent it is under the bar, with the try they finished on
      expect(find.byKey(const ValueKey('senders-strip')), findsOneWidget);
      expect(find.text('maya'), findsOneWidget);
      await play(tester, answer);
      expect(find.text('solved in 1 of 6'), findsOneWidget);
      expect(appState.history.games, hasLength(1));
      // opened again (or a third time): nothing new starts or counts
      for (var i = 0; i < 2; i++) {
        await open(tester, routeOf(link));
        expect(find.byType(GamePage), findsNothing);
        expect(find.byType(ReviewPage), findsOneWidget);
        expect(appState.history.games, hasLength(1));
      }
      expect(appState.stats.played, 0);
    });

    testWidgets('a made puzzle is played once too', (tester) async {
      final bank = await english(tester);
      await appState.load();
      final word = bank.answers(5)[321];
      final link = DiyPuzzle('en', word, 6).link;
      await open(tester, routeOf(link));
      expect(find.byType(GamePage), findsOneWidget);
      await play(tester, word);
      expect(appState.history.games, hasLength(1));
      await open(tester, routeOf(link));
      expect(find.byType(GamePage), findsNothing);
      expect(find.byType(ReviewPage), findsOneWidget);
      expect(appState.history.games, hasLength(1));
    });

    /// A player who has played nothing yet.
    Future<void> fresh() async {
      SharedPreferences.setMockInitialValues({
        'seenHowTo': true,
        'dailyIntroSeen': true,
      });
      await appState.load();
      appState.setup(lang: 'en');
      appState.stats = Stats();
      appState.ach = {};
      appState.progress = {};
      appState.lex = Lex();
    }

    /// The daily record of [date] in [mode]: it must stay as it was.
    void noDaily(GameMode mode, String date) {
      expect(appState.dailyFor('en', date, mode), isNull);
      expect(appState.dailyLogOf('en', mode), isEmpty);
      expect(appState.dailyStreakFor('en', mode), 0);
      expect(appState.dailyBestOf('en', mode), 0);
    }

    for (final mode in GameMode.values) {
      testWidgets('a ${mode.name} daily opened after its day is an ordinary '
          'scored game, once', (tester) async {
        await tester.runAsync(WordBank.languages);
        await fresh();
        appState.lex.veteran = true;
        const date = '2026-10-24';
        final link = linkWithSender(
          dailyLink('en', mode, date),
          LinkSender(name: 'jo', id: 'jo01', guesses: const ['crane']),
        );
        await open(tester, routeOf(link));
        expect(find.text('jo'), findsOneWidget);
        final List<String> words;
        if (mode.multi) {
          final page = tester.widget<MultiGamePage>(find.byType(MultiGamePage));
          expect((page.practice, page.past), (false, true));
          expect(page.daily!.date, date);
          words = page.daily!.answers;
        } else {
          final page = tester.widget<GamePage>(find.byType(GamePage));
          expect((page.practice, page.past), (false, true));
          expect(page.daily!.date, date);
          // (a mastermind has no word: six guesses end it)
          words = mode == GameMode.mastermind
              ? page.bank.answers(5).take(6).toList()
              : [page.daily!.answer];
        }
        final lex = appState.lexBalance;
        for (final w in words) {
          await play(tester, w);
        }
        await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
        await tester.pumpAndSettle();
        // it counts: statistics, achievements and lex
        expect(find.text('not scored'), findsNothing);
        expect(find.text('daily ${dailyDateLabel(date)}'), findsOneWidget);
        expect(find.byKey(const ValueKey('next-daily')), findsNothing);
        expect(appState.stats.played, 1);
        final won = appState.history.games.single.won;
        if (mode != GameMode.mastermind) expect(won, isTrue);
        if (won) {
          expect(appState.unlockedCount, greaterThan(0));
          expect(appState.lexBalance, greaterThan(lex));
        }
        final g = appState.history.scoredGames.single;
        expect((g.daily, g.past, g.mode), (date, true, mode));
        // and it is not that day's daily, nor after a rebuild
        noDaily(mode, date);
        expect(appState.ach['dailies']?.value ?? 0, 0);
        expect(appState.history.dailyRow(date, 'en', mode), isNull);
        appState.rebuildAchievements();
        expect(appState.ach['dailies']?.value ?? 0, 0);
        expect(appState.stats.played, 1);
        // opened again: the game as it ended, nothing new kept or counted
        for (var i = 0; i < 2; i++) {
          await open(tester, routeOf(link));
          expect(find.text('not scored'), findsNothing);
          expect(find.text('daily ${dailyDateLabel(date)}'), findsOneWidget);
          final replay = mode.multi
              ? tester.widget<MultiGamePage>(find.byType(MultiGamePage)).replay
              : tester.widget<GamePage>(find.byType(GamePage)).replay;
          expect(replay, isNotEmpty);
          expect(appState.history.games, hasLength(1));
          expect(appState.stats.played, 1);
        }
        noDaily(mode, date);
      });
    }

    for (final mode in [GameMode.classic, GameMode.quartet]) {
      testWidgets('a past ${mode.name} left half played comes back as it was', (
        tester,
      ) async {
        final bank = await english(tester);
        await fresh();
        const date = '2026-10-24';
        final link = routeOf(dailyLink('en', mode, date));
        await open(tester, link);
        final answers = mode.multi
            ? DailyMulti.of(bank, mode, date)!.answers
            : [Daily.of(bank, date, mode)!.answer];
        final wrong = bank.answers(5).firstWhere((w) => !answers.contains(w));
        await play(tester, wrong);
        expect(appState.progress.keys, ['f|en|$date|${mode.name}']);
        // the solver does not read a word of it
        expect(SolverGate.inPlay(), {wrong});
        noDaily(mode, date);
        await open(tester, link);
        for (final a in answers) {
          await play(tester, a);
        }
        final g = appState.history.games.single;
        expect(appState.history.guessesOf(g.id).map((r) => r.word), [
          wrong,
          ...answers,
        ]);
        expect(appState.progress, isEmpty);
      });
    }

    testWidgets('a past lockdown lost to its hearts opens over, counted once', (
      tester,
    ) async {
      final bank = await english(tester);
      const date = '2026-10-24';
      final link = routeOf(dailyLink('en', GameMode.lockdown, date));
      final answer = Daily.of(bank, date, GameMode.lockdown)!.answer;
      final wrong = bank.answers(5).firstWhere((w) => w != answer);
      for (final first in [
        <String>[],
        [wrong],
      ]) {
        await fresh();
        await open(tester, link);
        for (final w in first) {
          await play(tester, w);
        }
        for (var i = 0; i < dailyHearts; i++) {
          for (final ch in 'zzzzz'.split('')) {
            await tester.sendKeyEvent(_key(ch), character: ch);
          }
          await tester.sendKeyEvent(LogicalKeyboardKey.enter);
          await tester.pump(const Duration(seconds: 1));
          // (the row keeps the refused word)
          for (var k = 0; k < 5; k++) {
            await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
          }
          await tester.pump(const Duration(seconds: 1));
        }
        expect(find.textContaining('the word was'), findsOneWidget);
        expect(appState.stats.played, 1);
        await open(tester, link);
        expect(find.textContaining('the word was'), findsOneWidget);
        await play(tester, answer);
        expect(appState.stats.played, 1);
        expect(appState.history.games, hasLength(first.length));
        noDaily(GameMode.lockdown, date);
      }
    });

    testWidgets('a day whose daily was played opens it, and counts nothing', (
      tester,
    ) async {
      final bank = await english(tester);
      await fresh();
      const date = '2026-10-24';
      final answer = Daily.of(bank, date)!.answer;
      appState.saveDaily('en', date, [answer], won: true);
      await open(tester, routeOf(dailyLink('en', GameMode.classic, date)));
      expect(find.text('solved in 1 of 6'), findsOneWidget);
      expect(appState.stats.played, 0);
      expect(appState.history.games, isEmpty);
    });

    testWidgets('today\'s daily opens as the receiver\'s own, scored', (
      tester,
    ) async {
      final bank = await english(tester);
      await appState.load();
      appState.setup(lang: 'en');
      final today = dailyDate();
      final answer = Daily.of(bank, today)!.answer;
      final link = linkWithSender(
        dailyLink('en', GameMode.classic, today),
        LinkSender(name: 'maya', id: 'k3x7', guesses: ['crane', answer]),
      );
      await open(tester, routeOf(link));
      final page = tester.widget<GamePage>(find.byType(GamePage));
      expect(page.practice, isFalse);
      expect(page.daily!.date, today);
      expect(find.text('maya'), findsOneWidget);
      expect(find.text('2'), findsOneWidget, reason: 'maya finished on 2');
      await play(tester, answer);
      expect(appState.dailyFor('en', today)!.over, isTrue);
      expect(appState.history.scoredGames, hasLength(1));
      // the share of the end sheet has the day and no squares
      await tester.ensureVisible(find.byKey(const ValueKey('share-result')));
      await tester.tap(find.byKey(const ValueKey('share-result')));
      await tester.pumpAndSettle();
      final preview = tester.widget<Text>(
        find.byKey(const ValueKey('share-preview')),
      );
      for (final s in _squares) {
        expect(preview.data, isNot(contains(s)));
      }
      expect(preview.data, contains('lexodle daily · '));
      expect(preview.data, contains('&d=$today'));
      expect(preview.data, isNot(contains(answer)));
      // opened again: the day as it ended, counted once
      await open(tester, routeOf(link));
      expect(find.text('solved in 1 of 6'), findsOneWidget);
      expect(appState.history.scoredGames, hasLength(1));
    });
  });
}
