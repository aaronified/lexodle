import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/geography.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/lex.dart';
import 'package:lexodle/liar_page.dart';
import 'package:lexodle/link_gate.dart';
import 'package:lexodle/logic.dart' show evaluate;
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

    test('a blind game\'s colours read back, hidden from a chat', () {
      final s = LinkSender(
        id: 'k3x7',
        guesses: const ['crane', 'slate'],
        colours: const ['gyx--', '-----'],
      );
      expect(s.query, isNot(contains('gyx')));
      final back = LinkSender.parse(Uri.splitQueryString(s.query))!;
      expect(back.colours, s.colours);
      expect(LinkSender.fromJson(s.toJson())!.colours, s.colours);
      expect(LinkSender.parse({'id': 'k3x7', 'p': '%%'})!.colours, isEmpty);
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
        expect(find.byType(GamePage), findsOneWidget);
        expect(find.byType(ReviewPage), findsNothing);
        expect(appState.history.games, hasLength(1));
      }
      expect(appState.stats.played, 1);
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
      expect(find.byType(GamePage), findsOneWidget);
      expect(find.byType(ReviewPage), findsNothing);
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

    // (a blitz run ends with its clock: see blitz_page_test.dart)
    for (final mode in GameMode.values.where((m) => m != GameMode.blitz)) {
      testWidgets('a ${mode.name} daily opened after its day is an ordinary '
          'scored game, once', (tester) async {
        await tester.runAsync(WordBank.languages);
        await fresh();
        appState.lex.veteran = true;
        // (the rescue has no daily before its first day)
        final rescue = mode == GameMode.rescue;
        final date = rescue ? rescueDailyFrom : '2026-10-24';
        if (rescue) dailyClock = () => DateTime(2027, 1, 9, 12);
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
        } else if (mode == GameMode.liar) {
          final page = tester.widget<LiarPage>(find.byType(LiarPage));
          expect((page.practice, page.past), (false, true));
          expect(page.date, date);
          words = [page.answer!];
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
              : mode == GameMode.liar
              ? tester.widget<LiarPage>(find.byType(LiarPage)).replay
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
          for (final ch in '${'qxjvkwy'[i]}zzzz'.split('')) {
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

    Future<WordBank> bankOf(WidgetTester tester, GameMode mode) async =>
        (await tester.runAsync(() async {
          final en = (await WordBank.languages()).firstWhere(
            (l) => l.code == 'en',
          );
          return mode == GameMode.equations
              ? Equations.load(en)
              : mode == GameMode.themed
              ? Geography.load(en)
              : WordBank.load(en);
        }))!;

    /// Lets the background analysis end, so that the game is recorded.
    Future<void> settle(WidgetTester tester) async {
      await tester.runAsync(() => Future.delayed(const Duration(seconds: 1)));
      await tester.pumpAndSettle();
    }

    /// The link to a random game or a made puzzle of [mode], and its words.
    (String, List<String>) sharedGame(
      WordBank bank,
      GameMode mode, {
      required bool made,
      Duration? limit,
    }) {
      final n = mode == GameMode.equations ? 6 : 5;
      final answers = bank.answers(n).skip(40).take(mode.boards).toList();
      final tries = mode.multi ? 9 : 6;
      final link = made
          ? DiyPuzzle(
              'en',
              answers.first,
              tries,
              mode: mode,
              words: answers,
              hearts: mode == GameMode.lockdown ? 7 : null,
              limit: limit,
            ).link
          : Puzzle.hashed(
              'en',
              mode,
              length: n,
              tries: tries,
              answers: answers,
            ).link;
      return (routeOf(link), answers);
    }

    Finder gamePage(GameMode mode) => find.byType(
      mode.multi
          ? MultiGamePage
          : mode == GameMode.liar
          ? LiarPage
          : GamePage,
    );

    for (final made in [false, true]) {
      for (final mode in GameMode.values) {
        // (a link to a blitz run opens the app: it has no word to name)
        if (mode == GameMode.blitz) continue;
        if (made && !diyApplies(mode)) continue;
        final what = made ? 'made puzzle' : 'random game';
        testWidgets('a shared ${mode.name} $what resumes, counts once', (
          tester,
        ) async {
          final bank = await bankOf(tester, mode);
          await fresh();
          appState.lex.veteran = true;
          final (link, answers) = sharedGame(bank, mode, made: made);
          final lex = appState.lexBalance;
          await open(tester, link);
          expect(gamePage(mode), findsOneWidget);
          // (a rescue has 3 words on its board already, which are no guess)
          final given = mode == GameMode.rescue
              ? rescueOf(bank, answers.first)
              : const <String>[];
          final wrong = bank
              .answers(answers.first.length)
              .firstWhere((w) => !answers.contains(w) && !given.contains(w));
          await play(tester, wrong);
          // left half played: kept, and it comes back as it was
          expect(appState.progress.keys.single, startsWith('f|w|en|'));
          expect(appState.progress.toString(), isNot(contains(answers.first)));
          expect(SolverGate.inPlay(), {wrong});
          await tester.pumpWidget(const SizedBox());
          await appState.load();
          await open(tester, link);
          if (mode == GameMode.mastermind) {
            // (it settles on its own word: what is left is guessed in turn)
            for (var i = 0; i < 60 && appState.history.games.isEmpty; i++) {
              final m = appState.progress.values.single;
              final row = bank.answers(5).firstWhere((w) {
                final gs = m['g'] as List, ms = m['m'] as List;
                for (var k = 0; k < gs.length; k++) {
                  if (gs[k] == w) return false;
                  final r = evaluate(w, gs[k] as String, plain: true);
                  for (var j = 0; j < 5; j++) {
                    if (r[j].index != (ms[k] as List)[j]) return false;
                  }
                }
                return true;
              });
              await play(tester, row);
              await settle(tester);
            }
          } else {
            for (final a in answers) {
              await play(tester, a);
            }
          }
          await settle(tester);
          expect(find.text('not scored'), findsNothing);
          expect(find.text('replay'), findsNothing);
          expect(find.byKey(const ValueKey('next-daily')), findsNothing);
          final g = appState.history.scoredGames.single;
          expect((g.mode, g.won, g.daily, g.past), (mode, true, '', false));
          expect(appState.history.guessesOf(g.id).first.word, wrong);
          expect(appState.stats.played, 1);
          expect(appState.unlockedCount, greaterThan(0));
          expect(appState.lexBalance, greaterThan(lex));
          expect(appState.dailyLogOf('en', mode), isEmpty);
          expect(appState.daily, isEmpty);
          expect(appState.progress, isEmpty);
          // opened again, also after a restart: how it went
          await tester.pumpWidget(const SizedBox());
          await appState.load();
          await open(tester, link);
          expect(gamePage(mode), findsOneWidget);
          expect(find.text('replay'), findsNothing);
          expect(appState.history.games, hasLength(1));
          expect(appState.stats.played, 1);
        });
      }
    }

    testWidgets('left before the last guess was recorded, it counts once', (
      tester,
    ) async {
      for (final mode in [GameMode.classic, GameMode.quartet]) {
        final bank = await bankOf(tester, mode);
        await fresh();
        final (link, answers) = sharedGame(bank, mode, made: false);
        // as the page keeps it when it is closed while skill is worked out
        appState.saveProgress(
          'f|${wordsGameKey('en', mode, length: 5, tries: mode.multi ? 9 : 6, answers: answers)}',
          {'g': answers},
          ms: 4000,
        );
        await open(tester, link);
        await settle(tester);
        expect(tester.takeException(), isNull);
        expect(appState.stats.played, 1);
        expect(appState.history.games.single.won, isTrue);
        expect(appState.progress, isEmpty);
        await open(tester, link);
        expect(gamePage(mode), findsOneWidget);
        expect(appState.stats.played, 1);
      }
    });

    testWidgets('a shared lockdown lost before any guess is over for good', (
      tester,
    ) async {
      final bank = await bankOf(tester, GameMode.lockdown);
      await fresh();
      final (link, answers) = sharedGame(bank, GameMode.lockdown, made: true);
      await open(tester, link);
      for (var i = 0; i < 7; i++) {
        for (final ch in '${'qxjvkwy'[i]}zzzz'.split('')) {
          await tester.sendKeyEvent(_key(ch), character: ch);
        }
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.pump(const Duration(seconds: 1));
        for (var k = 0; k < 5; k++) {
          await tester.sendKeyEvent(LogicalKeyboardKey.backspace);
        }
        await tester.pump(const Duration(seconds: 1));
      }
      expect(appState.stats.played, 1);
      // (nor when what was kept of its play is gone)
      for (final gone in [false, true]) {
        if (gone) appState.progress = {};
        await open(tester, link);
        expect(find.text('the word was ${answers.first}'), findsOneWidget);
        await play(tester, answers.first);
        expect(appState.stats.played, 1);
        expect(appState.history.games, isEmpty);
      }
    });

    for (final mode in [GameMode.classic, GameMode.quartet]) {
      testWidgets('a made ${mode.name} out of time with no guess counts once', (
        tester,
      ) async {
        final bank = await bankOf(tester, mode);
        await fresh();
        const limit = Duration(minutes: 1);
        final (link, answers) = sharedGame(
          bank,
          mode,
          made: true,
          limit: limit,
        );
        appState.saveProgress(
          'f|${wordsGameKey('en', mode, length: 5, tries: mode.multi ? 9 : 6, answers: answers)}',
          {'g': <String>[]},
          ms: 61000,
        );
        for (var i = 0; i < 2; i++) {
          await open(tester, link);
          expect(tester.takeException(), isNull);
          expect(find.text('time is up'), findsOneWidget);
          for (final a in answers) {
            await play(tester, a);
          }
          expect(appState.stats.played, 1);
          expect(appState.stats.wins, 0);
          expect(appState.history.games, isEmpty);
        }
        // the history can be backed up and read
        expect(parseBackup(backupToText(appState)).linkGames!.counted, {
          ...appState.linkGames.counted,
        });
      });
    }

    testWidgets('its row gone, or a backup restored: it never counts again', (
      tester,
    ) async {
      final bank = await bankOf(tester, GameMode.classic);
      await fresh();
      final before = parseBackup(backupToText(appState));
      final (link, answers) = sharedGame(bank, GameMode.classic, made: false);
      await open(tester, link);
      await play(tester, answers.single);
      expect(appState.stats.played, 1);
      final after = parseBackup(backupToText(appState));
      void restore(Backup b) => appState.restore(
        settings: b.settings,
        stats: b.stats,
        ach: b.achievements,
        languages: b.languages,
        history: b.history,
        collected: b.collected,
        lex: b.lex,
        linkGames: b.linkGames,
      );
      // a backup from before the game
      restore(before);
      expect(appState.stats.played, 0);
      await open(tester, link);
      expect(find.text('the word was ${answers.single}'), findsOneWidget);
      await play(tester, answers.single);
      expect(appState.stats.played, 0);
      expect(appState.history.games, isEmpty);
      // a new phone, with the backup from after it
      await fresh();
      expect(appState.linkGames.counted, isEmpty);
      restore(after);
      appState.history = History();
      await open(tester, link);
      await play(tester, answers.single);
      expect(appState.stats.played, 1);
      restore(after);
      await open(tester, link);
      expect(find.byType(GamePage), findsOneWidget);
      expect(appState.stats.played, 1);
    });

    testWidgets('the same link open twice counts once', (tester) async {
      final bank = await bankOf(tester, GameMode.classic);
      await fresh();
      final (link, answers) = sharedGame(bank, GameMode.classic, made: false);
      await open(tester, link);
      final nav = tester.state<NavigatorState>(find.byType(Navigator));
      nav.pushNamed(link);
      await tester.pump();
      await settle(tester);
      await play(tester, answers.single);
      expect(appState.stats.played, 1);
      nav.pop();
      await tester.pumpAndSettle();
      expect(find.byType(GamePage), findsOneWidget);
      await tester.tapAt(const Offset(200, 300));
      await play(tester, answers.single);
      expect(appState.stats.played, 1);
      expect(appState.history.games, hasLength(1));
      expect(appState.progress, isEmpty);
    });

    testWidgets('the sender\'s own game opens as already played', (
      tester,
    ) async {
      final bank = await bankOf(tester, GameMode.classic);
      await fresh();
      final (link, answers) = sharedGame(bank, GameMode.classic, made: false);
      appState.recordHistory(
        lang: 'en',
        mode: GameMode.classic,
        length: 5,
        tries: 6,
        pool: 100,
        answers: answers,
        won: true,
        guesses: [
          GuessRow(game: 0, n: 0, word: answers.single, skill: 1, luck: 0),
        ],
      );
      await open(tester, link);
      expect(find.byType(GamePage), findsOneWidget);
      expect(appState.stats.played, 0);
      expect(appState.history.games, hasLength(1));
    });

    testWidgets('a puzzle made on this phone is not scored on it', (
      tester,
    ) async {
      final bank = await bankOf(tester, GameMode.classic);
      await fresh();
      final (link, answers) = sharedGame(bank, GameMode.classic, made: true);
      await tester.binding.setSurfaceSize(const Size(420, 1700));
      await tester.pumpWidget(const MaterialApp(home: DiyPage()));
      await settle(tester);
      for (final ch in answers.single.split('')) {
        await tester.sendKeyEvent(_key(ch), character: ch);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('diy-make')));
      await tester.pumpAndSettle();
      expect(appState.linkGames.made, hasLength(1));
      await open(tester, link);
      await play(tester, answers.single);
      expect(find.text('not scored'), findsOneWidget);
      expect(appState.stats.played, 0);
      expect(appState.history.games.single.unscored, isTrue);
      expect(appState.linkGames.counted, isEmpty);
      await open(tester, link);
      expect(find.byType(GamePage), findsOneWidget);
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
