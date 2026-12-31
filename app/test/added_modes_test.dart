import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/backup.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/first_run/first_game_engine.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/flip_reveal.dart';
import 'package:lexodle/given_rows.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/liar.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/multi_game.dart';
import 'package:lexodle/multi_review.dart';
import 'package:lexodle/open_review.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Duo's screen, the lessons of duo, liar and blitz, and what the three have in
/// common with the older modes: links, the history and the backup.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;
  late Language english;

  setUpAll(() async {
    english = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    bank = await WordBank.load(english);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.daily.clear();
    appState.progress.clear();
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.duo);
    appState.lex.veteran = true;
    appState.dailyIntroSeen = true;
  });

  Future<void> open(WidgetTester t, Widget page) async {
    await t.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        home: page,
        onGenerateRoute: onGenerateRoute,
      ),
    );
    for (var i = 0; i < 4; i++) {
      await t.pump();
    }
  }

  Future<void> play(WidgetTester t, String w) async {
    for (final ch in w.split('')) {
      await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: ch);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
  }

  group('duo', () {
    testWidgets('two boards, split keys, and a solved board locks', (t) async {
      Flips.instant = false;
      addTearDown(() => Flips.instant = true);
      await open(
        t,
        MultiGamePage(
          bank: bank,
          linkKey: 'a shared duo',
          daily: DailyMulti('', GameMode.duo, ['crane', 'moist'], tries: 7),
        ),
      );
      await play(t, 'crank');
      // duo's own keys: a half for each board, a new letter's too
      LetterKeyboard keys() => t.widget(find.byType(LetterKeyboard));
      expect(keys().halves, isTrue);
      expect(find.byKey(const ValueKey('half-c-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('half-z-1')), findsOneWidget);
      await t.pumpAndSettle(const Duration(seconds: 2));
      expect(keys().quadMarks['c'], [Mark.correct, Mark.absent]);
      await play(t, 'crane');
      expect(find.textContaining('1 of 2'), findsWidgets);
      // the keys stay split until the row that solved the board has turned, and
      // are then whole ones for the board that is left
      expect(keys().halves, isTrue);
      await t.pumpAndSettle(const Duration(seconds: 2));
      expect(keys().halves, isFalse);
      expect(keys().quadMarks, isEmpty);
      expect(keys().marks['c'], Mark.absent);
      expect(find.byKey(const ValueKey('half-z-1')), findsNothing);
      // and stay whole while the next guess turns
      await play(t, 'moral');
      expect(keys().halves, isFalse);
      await t.pumpAndSettle(const Duration(seconds: 2));
      expect(keys().marks['m'], Mark.correct);
      await play(t, 'moist');
      await t.pumpAndSettle(const Duration(seconds: 3));
      final g = appState.history.games.last;
      expect((g.mode, g.won, g.tries), (GameMode.duo, true, 7));
      expect(g.answers, ['crane', 'moist']);
    });

    testWidgets('a daily of its own, with seven tries', (t) async {
      final d = DailyMulti.of(bank, GameMode.duo)!;
      await open(t, dailyPage(bank, GameMode.duo, null));
      for (final w in d.answers) {
        await play(t, w);
      }
      await t.pumpAndSettle(const Duration(seconds: 3));
      final e = appState.dailyFor('en', dailyDate(), GameMode.duo)!;
      expect((e.over, e.won), (true, true));
      expect(appState.dailyFor('en', dailyDate(), GameMode.quartet), isNull);
      expect(appState.dailyStreakFor('en', GameMode.duo), 1);
    });
  });

  group('the lessons', () {
    late LessonBank lesson;
    var done = 0;

    Future<void> teach(WidgetTester t, GameMode mode) async {
      appState.modesTaught.clear();
      done = 0;
      lesson = (await t.runAsync(() => loadLessonBank(mode)))!;
      await open(t, ModeLessonPage(mode: mode, onDone: () => done++));
    }

    String coach(WidgetTester t) =>
        t.widget<Text>(find.byKey(const ValueKey('coach'))).data!;

    Future<void> finish(WidgetTester t, GameMode mode) async {
      expect(done, 0);
      expect(appState.isTaught(mode), isFalse);
      await t.tap(find.byKey(const ValueKey('lesson-got-it')));
      await t.pump();
      expect(done, 1);
      expect(appState.isTaught(mode), isTrue);
    }

    testWidgets('duo: split keys, whole ones once a board is solved', (
      t,
    ) async {
      await teach(t, GameMode.duo);
      LetterKeyboard keys() => t.widget(find.byType(LetterKeyboard));
      expect(keys().halves, isTrue);
      final first = lesson.engine.pool.first;
      await play(t, first);
      expect(keys().halves, isTrue);
      expect(keys().quadMarks[first[0]], hasLength(2));
      await play(t, lesson.engine.pick(first, Shape.classic));
      expect(keys().halves, isFalse);
      expect(keys().quadMarks, isEmpty);
      expect(keys().marks, isNotEmpty);
    });

    testWidgets('liar: spot the lie, mark it, find the word', (t) async {
      await teach(t, GameMode.liar);
      final first = lesson.engine.pool.first;
      final answer = lesson.engine.pick(first, Shape.classic);
      final row = LiarRow.of(answer, first, plain: true);
      final start = coach(t);
      await play(t, first);
      expect(coach(t), isNot(start));
      final at = row.lie!.at;
      // a tile that tells the truth is not it
      await t.tap(find.byKey(ValueKey('tile-0-${(at + 1) % 5}')));
      await t.pump();
      final wrong = coach(t);
      LiarTile? mark;
      do {
        await t.tap(find.byKey(ValueKey('tile-0-$at')));
        await t.pump();
        mark = tapLie(mark, at, row.shown[at]);
      } while (!row.caught(mark));
      expect(coach(t), isNot(wrong));
      expect(coach(t), startsWith('yes'));
      await play(t, answer);
      await t.pumpAndSettle();
      await finish(t, GameMode.liar);
    });

    testWidgets('blitz: two words, with a clock that never runs out', (
      t,
    ) async {
      await teach(t, GameMode.blitz);
      // two words: six guesses at the first, then five
      final words = lesson.engine.pool.take(40).iterator;
      for (var i = 0; i < 11; i++) {
        words.moveNext();
        // (the first word opens the board of the second, and is no guess of it)
        final given = [
          for (final tile in t.widgetList<MarkTile>(
            find.descendant(
              of: find.byType(GivenRows),
              matching: find.byType(MarkTile),
            ),
          ))
            tile.ch,
        ].join();
        if (words.current == given) words.moveNext();
        await play(t, words.current);
        if (find.byKey(const ValueKey('lesson-got-it')).evaluate().isNotEmpty) {
          break;
        }
      }
      await finish(t, GameMode.blitz);
      expect(appState.history.games, isEmpty);
    });

    testWidgets('the X leaves without having taught it', (t) async {
      for (final mode in [GameMode.duo, GameMode.liar, GameMode.blitz]) {
        await teach(t, mode);
        await t.tap(find.byKey(const ValueKey('lesson-close')));
        await t.pump();
        expect(done, 1);
        expect(appState.isTaught(mode), isFalse);
      }
    });
  });

  group('links', () {
    Puzzle read(String link) =>
        Puzzle.parse(Uri.parse(link.substring(link.indexOf('#') + 1)))!;

    test('each daily has one, and a duo or liar game of free play too', () {
      for (final mode in GameMode.standard.where((m) => m.added)) {
        final p = read(dailyLink('en', mode, '2027-01-10'));
        expect((p.mode, p.date), (mode, '2027-01-10'));
      }
      final liar = Puzzle.hashed(
        'en',
        GameMode.liar,
        length: 5,
        tries: liarTries,
        answers: const ['crane'],
        guesses: List.filled(30, 'slate'),
        draw: Draw.sigmoid,
      );
      final back = read(liar.link);
      expect(back.guesses, hasLength(30));
      expect(back.answersIn(bank), ['crane']);
      final duo = Puzzle.hashed(
        'en',
        GameMode.duo,
        length: 5,
        tries: 7,
        answers: const ['crane', 'moist'],
        draw: Draw.sigmoid,
      );
      expect(read(duo.link).answersIn(bank), ['crane', 'moist']);
    });
  });

  group('the history', () {
    GameRow add(GameMode mode, List<String> answers, List<String> guesses) =>
        appState.history.add(
          at: DateTime(2027, 1, 10).millisecondsSinceEpoch,
          lang: 'en',
          mode: mode,
          length: 5,
          tries: dailyTriesOf(mode),
          pool: 2000,
          answers: answers,
          won: true,
          daily: '2027-01-10',
          guesses: [
            for (final (i, w) in guesses.indexed)
              GuessRow(game: 0, n: i, word: w, ms: 1000),
          ],
        );

    testWidgets('a game of each opens again, and counts nothing', (t) async {
      final rows = [
        add(GameMode.liar, ['crane'], ['slate', 'crane']),
        add(GameMode.blitz, ['crane', 'clamp'], ['slate', 'crane']),
      ];
      for (final g in rows) {
        await open(
          t,
          Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  openGameReview(context, appState.history, g, english),
              child: const Text('go'),
            ),
          ),
        );
        await t.tap(find.text('go'));
        await t.pump();
        await t.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await t.pumpAndSettle(const Duration(seconds: 1));
        expect(find.text('go'), findsNothing, reason: g.mode.name);
        expect(find.byType(MarkTile), findsWidgets, reason: g.mode.name);
        expect(appState.history.games.length, 2);
      }
    });

    testWidgets('a duo is reviewed as a quartet is', (t) async {
      final g = add(GameMode.duo, ['crane', 'moist'], ['crane', 'moist']);
      final record = reviewRecordOf(bank, appState.history, g) as MultiRecord;
      expect(record.steps, hasLength(2));
      expect(record.answers, ['crane', 'moist']);
      await open(t, MultiReviewPage(record: record));
      expect(t.takeException(), isNull);
      expect(find.textContaining('duo'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });

    test('a backup brings the games and the dailies back', () async {
      add(GameMode.liar, ['crane'], ['slate', 'crane']);
      add(GameMode.blitz, ['crane', 'clamp'], ['slate', 'crane']);
      appState.saveDaily(
        'en',
        dailyDate(),
        const ['crane'],
        won: true,
        mode: GameMode.blitz,
      );
      appState.recordDaily(
        dailyDate(),
        dailySolved,
        lang: 'en',
        mode: GameMode.liar,
      );
      final text = backupToText(appState);
      final b = parseBackup(text);
      expect(
        [for (final g in b.history!.games) g.mode],
        [GameMode.liar, GameMode.blitz],
      );
      expect(b.history!.blitzRunOf(b.history!.games.last)!.solved, 1);
      expect(text, contains('blitz'));
    });
  });

  test('a run that solved words is a day kept, a run with none is missed', () {
    expect(blitzTally(['crane'], ['crane']).solved, 1);
    expect(blitzHot, 5);
  });
}
