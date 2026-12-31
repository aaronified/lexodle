import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/first_run/lesson_game.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/given_rows.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/played_page.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/rescue.dart';
import 'package:lexodle/review.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/open_review.dart';
import 'package:lexodle/share_link.dart';
import 'package:lexodle/spoken.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The rescue on its screens: the rows it opens with, its daily, and what
/// keeps a game of it (saves, history, links, duels).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;

  setUpAll(() async {
    final english = (await WordBank.languages()).firstWhere(
      (l) => l.code == 'en',
    );
    bank = await WordBank.load(english);
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    dailyClock = () => DateTime.utc(2027, 1, 9, 6);
    await appState.load();
    appState.daily.clear();
    appState.progress.clear();
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.rescue);
    appState.lex.veteran = true;
    appState.dailyIntroSeen = true;
  });

  tearDown(() => dailyClock = DateTime.now);

  const answer = 'crane';
  List<String> givenWords() => rescueOf(bank, answer);

  /// A word that is neither the answer nor on the board.
  String wrongWord() => bank
      .answers(5)
      .firstWhere((w) => w != answer && !givenWords().contains(w));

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
    await t.pumpAndSettle(const Duration(seconds: 2));
  }

  /// A rescue of [answer] as a link opens it: kept while it is played.
  GamePage linked() => GamePage(
    bank: bank,
    mode: GameMode.rescue,
    linkKey: 'a rescue',
    daily: Daily('', answer, length: 5, tries: noLimitTries),
  );

  String wordOn(WidgetTester t, int row) => [
    for (var i = 0; i < 5; i++)
      t.widget<MarkTile>(find.byKey(ValueKey('given-$row-$i'))).ch,
  ].join();

  List<String> wordsOn(WidgetTester t) => [
    for (var r = 0; r < rescueWords; r++) wordOn(t, r),
  ];

  testWidgets('the given rows are shown, colour the keys and count as none', (
    t,
  ) async {
    final semantics = t.ensureSemantics();
    await open(t, linked());
    expect(find.byType(GivenRows), findsOneWidget);
    expect(wordsOn(t), givenWords());
    final keys = t.widget<LetterKeyboard>(find.byType(LetterKeyboard)).marks;
    for (final w in givenWords()) {
      final marks = evaluate(answer, w, plain: true);
      for (var i = 0; i < 5; i++) {
        expect(keys, contains(w[i]));
        if (marks[i] == Mark.correct) expect(keys[w[i]], Mark.correct);
      }
    }
    final first = givenWords().first;
    expect(
      find.bySemanticsLabel(
        givenRowLabel(1, first, evaluate(answer, first, plain: true)),
      ),
      findsOneWidget,
    );
    // a given word is refused
    await play(t, first);
    expect(find.text('already guessed'), findsOneWidget);
    // and the first guess of the player's is the first that counts
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    }
    await play(t, wrongWord());
    await play(t, answer);
    await t.pumpAndSettle(const Duration(seconds: 3));
    final g = appState.history.games.single;
    expect((g.mode, g.won, g.tries), (GameMode.rescue, true, noLimitTries));
    expect(g.given, givenWords());
    expect(
      [for (final r in appState.history.guessesOf(g.id)) r.word],
      [wrongWord(), answer],
    );
    semantics.dispose();
  });

  testWidgets('there is no limit on guesses', (t) async {
    await open(t, linked());
    final words = [
      for (final w in bank.answers(5))
        if (w != answer && !givenWords().contains(w)) w,
    ].take(noLimitTries + 1);
    for (final w in words) {
      await play(t, w);
    }
    expect(appState.history.games, isEmpty);
    await play(t, answer);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(appState.history.games.single.won, isTrue);
  });

  testWidgets('a free game comes back with its own given words', (t) async {
    await open(t, GamePage(bank: bank, mode: GameMode.rescue));
    final before = wordsOn(t);
    final guess = bank.answers(5).firstWhere((w) => !before.contains(w));
    await play(t, guess);
    // (that guess may have been the word: a game over is not kept)
    if (appState.progress.isEmpty) return;
    await t.pumpWidget(const SizedBox());
    await appState.load();
    await open(t, GamePage(bank: bank, mode: GameMode.rescue));
    expect(wordsOn(t), before);
  });

  testWidgets('squished rows keep the given ones on the board', (t) async {
    appState.setSquishIn(GameMode.rescue, true);
    addTearDown(() => appState.setSquishIn(GameMode.rescue, false));
    await open(t, linked());
    await play(t, wrongWord());
    expect(wordsOn(t), givenWords());
    final tile = t.widget<MarkTile>(find.byKey(const ValueKey('given-0-0')));
    expect(tile.squished, isTrue);
    expect(t.takeException(), isNull);
  });

  testWidgets('a finished game plays back and is reviewed with its words', (
    t,
  ) async {
    await open(t, linked());
    await play(t, wrongWord());
    await play(t, answer);
    await t.pumpAndSettle(const Duration(seconds: 3));
    final g = appState.history.games.single;

    // the row as saved and read again
    expect(GameRow.fromAny(g.toRow()).given, givenWords());

    final record = reviewRecordOf(bank, appState.history, g) as GameRecord;
    expect(record.given, givenWords());
    expect(record.guesses, [wrongWord(), answer]);
    expect(record.tries, 0);
    await open(t, ReviewPage(record: record));
    expect(find.byKey(const ValueKey('given-0-0')), findsOneWidget);

    final page = playedGamePage(bank, appState.history, g, linkKey: 'again');
    await open(t, page!);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(wordsOn(t), givenWords());
    expect(appState.history.games, hasLength(1));
  });

  test('a link and a duel carry the given words, hidden', () {
    final given = givenWords();
    final link = Puzzle.hashed(
      'en',
      GameMode.rescue,
      length: 5,
      tries: noLimitTries,
      answers: [answer],
      given: given,
    ).link;
    for (final w in given) {
      expect(link, isNot(contains(w)));
    }
    final uri = Uri.parse(link.substring(link.indexOf('#') + 1));
    expect(Puzzle.parse(uri)!.given, given);
    expect(givenOf(null, GameMode.rescue, 5), isEmpty);
    expect(givenOf(hideGuesses(given), GameMode.classic, 5), isEmpty);
    expect(givenOf(hideGuesses(given), GameMode.rescue, 6), isEmpty);

    final duel = VersusPuzzle(
      [answer],
      length: 5,
      tries: noLimitTries,
      given: given,
    ).text;
    expect(VersusPuzzle.parse(duel, GameMode.rescue)!.given, given);
    expect(versusMode(GameMode.rescue, live: false), isTrue);
    expect(versusMode(GameMode.rescue, live: true), isFalse);
  });

  group('the daily', () {
    testWidgets('has none before its first day', (t) async {
      // the last minute of 4 january in India
      dailyClock = () => DateTime.utc(2027, 1, 4, 18, 29);
      expect(GameMode.rescue.hasDaily, isFalse);
      expect(GameMode.classic.hasDaily, isTrue);
      appState.myDailies.add('en', GameMode.rescue);
      expect(appState.myDailies.has('en', GameMode.rescue), isFalse);
      Uri daily(String date) => Uri.parse('/puzzle?l=en&m=rescue&d=$date');
      expect(Puzzle.parse(daily('2027-01-04')), isNull);
      expect(Puzzle.parse(daily('2027-01-05')), isNotNull);
      // an address or a notification opens the home page, not a daily
      await open(t, dailyPage(bank, GameMode.rescue, null));
      expect(find.byType(GamePage), findsNothing);
      dailyClock = () => DateTime.utc(2027, 1, 4, 18, 30);
      expect(GameMode.rescue.hasDaily, isTrue);
    });

    testWidgets('gives everyone the date\'s words, and resumes', (t) async {
      final d = Daily.of(bank, null, GameMode.rescue)!;
      final words = rescueOf(bank, d.answer, d.date);
      expect(words, hasLength(rescueWords));
      await open(t, dailyPage(bank, GameMode.rescue, null));
      expect(wordsOn(t), words);
      final wrong = bank
          .answers(5)
          .firstWhere((w) => w != d.answer && !words.contains(w));
      await play(t, wrong);
      await t.pumpWidget(const SizedBox());
      await appState.load();
      await open(t, dailyPage(bank, GameMode.rescue, null));
      expect(wordsOn(t), words);
      await play(t, d.answer);
      await t.pumpAndSettle(const Duration(seconds: 3));
      final e = appState.dailyFor('en', d.date, GameMode.rescue)!;
      expect((e.over, e.won), (true, true));
      expect(e.guesses, [wrong, d.answer]);
      expect(appState.dailyStreakFor('en', GameMode.rescue), 1);
    });
  });

  testWidgets('the lesson opens with given rows', (t) async {
    final lesson = (await t.runAsync(() => loadLessonBank(GameMode.rescue)))!;
    var done = 0;
    await open(t, ModeLessonPage(mode: GameMode.rescue, onDone: () => done++));
    await t.pumpAndSettle();
    expect(find.byType(GivenRows), findsOneWidget);
    for (var r = 0; r < rescueWords; r++) {
      expect(find.byKey(ValueKey('given-$r-0')), findsOneWidget);
    }
    // the engine gives words that are not the one to find
    final game = LessonGame(GameMode.rescue, lesson.engine);
    expect(game.given, hasLength(rescueWords));
    expect(done, 0);
  });
}
