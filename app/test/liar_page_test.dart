import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/liar.dart';
import 'package:lexodle/liar_mark.dart';
import 'package:lexodle/first_run/row_lessons.dart';
import 'package:lexodle/liar_page.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The liar screen, played through.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;

  Future<void> start(WidgetTester t) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.daily.clear();
    appState.progress.clear();
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.liar);
    appState.lex.veteran = true;
    appState.dailyIntroSeen = true;
    await t.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    bank = (await t.runAsync(
      () async => WordBank.load(
        (await WordBank.languages()).firstWhere((l) => l.code == 'en'),
      ),
    ))!;
  }

  Future<void> open(WidgetTester t, Widget page) async {
    await t.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
    await t.pump();
    await t.pump();
  }

  Future<void> play(WidgetTester t, String w) async {
    for (final ch in w.split('')) {
      await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: ch);
    }
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    await t.pump(const Duration(milliseconds: 50));
  }

  MarkTile tile(WidgetTester t, int r, int i) =>
      t.widget(find.byKey(ValueKey('tile-$r-$i')));
  List<Mark?> colours(WidgetTester t, int r) => [
    for (var i = 0; i < 5; i++) tile(t, r, i).mark,
  ];

  /// The taps that mark [row]'s lie with its true colour.
  Future<void> catchLie(WidgetTester t, int r, LiarRow row) async {
    final at = row.lie!.at;
    LiarTile? mark;
    do {
      await t.tap(find.byKey(ValueKey('tile-$r-$at')));
      await t.pump();
      mark = tapLie(mark, at, row.shown[at]);
    } while (mark!.mark != row.real[at]);
  }

  testWidgets('a row lies once, a tap marks it, and the end tells', (t) async {
    await start(t);
    await open(t, LiarPage(bank: bank, answer: 'crane'));
    final row = LiarRow.of('crane', 'slate', plain: true);
    await play(t, 'slate');
    expect(colours(t, 0), row.shown);
    expect(find.byType(LiarMark), findsWidgets);
    expect(find.byKey(const ValueKey('lie-edge')), findsNothing);

    await catchLie(t, 0, row);
    expect(colours(t, 0), row.real);
    expect(find.byKey(const ValueKey('lie-edge')), findsOneWidget);
    expect(
      find.byKey(ValueKey('lie-chip-${row.lie!.mark.name}')),
      findsOneWidget,
    );

    // a second row, left unmarked, and the word
    await play(t, 'moist');
    await play(t, 'crane');
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(colours(t, 0), row.real);
    expect(colours(t, 1), evaluate('crane', 'moist'));
    // each lie is told, marked or not; the one caught has a solid edge
    expect(find.byKey(const ValueKey('lie-edge')), findsOneWidget);
    expect(find.byKey(const ValueKey('lie-edge-caught')), findsOneWidget);
    expect(find.text('solid edge: a lie you caught'), findsOneWidget);
    expect(find.textContaining('1 of 2'), findsWidgets);

    final kept = appState.history.games.last;
    expect((kept.mode, kept.won), (GameMode.liar, true));
    expect(
      [for (final g in appState.history.guessesOf(kept.id)) g.fits],
      [true, false, false],
    );
    expect(kept.answers, ['crane']);
  });

  testWidgets('there is no limit, and a guess cannot be made again', (t) async {
    await start(t);
    await open(t, LiarPage(bank: bank, answer: 'crane'));
    final words = bank
        .guessable(5)
        .where((w) => w != 'crane')
        .take(12)
        .toList();
    for (final w in words) {
      await play(t, w);
    }
    expect(find.textContaining('12 guesses'), findsWidgets);
    // entered again it adds no row, and says so
    await play(t, words.first);
    expect(find.text('already guessed'), findsOneWidget);
    // twelve rows and the one being typed
    expect(find.byType(MarkTile), findsNWidgets(13 * 5));
    for (var i = 0; i < 5; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    }
    await play(t, 'crane');
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(appState.history.games.last.won, isTrue);
    expect(
      appState.history.guessesOf(appState.history.games.last.id),
      hasLength(13),
    );
  });

  testWidgets('a game left half played comes back with its marks', (t) async {
    await start(t);
    await open(t, LiarPage(bank: bank));
    await play(t, 'slate');
    final before = colours(t, 0);
    await t.tap(find.byKey(const ValueKey('tile-0-1')));
    await t.pump();
    final marked = colours(t, 0);
    expect(marked, isNot(before));
    await open(t, LiarPage(bank: bank));
    expect(colours(t, 0), marked);
    expect(find.byKey(const ValueKey('lie-edge')), findsOneWidget);
  });

  testWidgets('the daily is kept, counted once, and opens over', (t) async {
    await start(t);
    final day = Daily.of(bank, null, GameMode.liar)!;
    await open(t, liarDailyPage(bank, null)!);
    await play(t, 'slate');
    expect(appState.dailyFor('en', dailyDate(), GameMode.liar)!.guesses, [
      'slate',
    ]);
    await play(t, day.answer);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(appState.dailyFor('en', dailyDate(), GameMode.liar)!.over, isTrue);
    expect(appState.dailyStreakFor('en', GameMode.liar), 1);
    final games = appState.history.games.length;
    await open(t, liarDailyPage(bank, null)!);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(appState.history.games.length, games);
    expect(colours(t, 1), everyElement(Mark.correct));
  });

  testWidgets('a game opened from the history shows what was caught', (
    t,
  ) async {
    await start(t);
    final row = LiarRow.of('crane', 'slate', plain: true);
    final g = appState.history.add(
      at: DateTime(2027).millisecondsSinceEpoch,
      lang: 'en',
      mode: GameMode.liar,
      length: 5,
      tries: liarTries,
      pool: 2000,
      answers: const ['crane'],
      won: true,
      guesses: const [
        GuessRow(game: 0, n: 0, word: 'slate', fits: true),
        GuessRow(game: 0, n: 1, word: 'crane'),
      ],
    );
    final games = appState.history.games.length;
    await open(
      t,
      LiarPage(
        bank: bank,
        answer: 'crane',
        practice: true,
        replay: const ['slate', 'crane'],
        played: g,
      ),
    );
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(colours(t, 0), row.real);
    expect(find.textContaining('1 of 1'), findsWidgets);
    expect(appState.history.games.length, games);
  });

  testWidgets('a screen reader hears the row, and can mark a tile', (t) async {
    final handle = t.ensureSemantics();
    await start(t);
    await open(t, LiarPage(bank: bank, answer: 'crane'));
    await play(t, 'slate');
    final said = find.bySemanticsLabel(RegExp('guess 1', caseSensitive: false));
    expect(said, findsWidgets);
    await t.tap(find.byKey(const ValueKey('tile-0-0')));
    await t.pump();
    expect(find.bySemanticsLabel(RegExp('marked')), findsWidgets);
    handle.dispose();
  });

  testWidgets('the keys follow the board, and split where rows disagree', (
    t,
  ) async {
    await start(t);
    await open(t, LiarPage(bank: bank, answer: 'crane'));
    // a guess whose rows make a key split
    final words = bank.guessable(5).where((w) => w != 'crane').toList();
    final rows = [LiarRow.of('crane', 'slate', plain: true)];
    final other = words.firstWhere(
      (w) => liarKeys(
        [...rows, LiarRow.of('crane', w, plain: true)],
        [null, null],
      ).split.isNotEmpty,
    );
    rows.add(LiarRow.of('crane', other, plain: true));
    await play(t, 'slate');
    await play(t, other);
    await t.pumpAndSettle();
    final keys = liarKeys(rows, [null, null]);
    for (final ch in keys.split.keys) {
      expect(find.byKey(ValueKey('half-$ch-0')), findsOneWidget);
      expect(find.byKey(ValueKey('half-$ch-1')), findsOneWidget);
    }
    // nothing marked, nothing red
    expect(find.byKey(const ValueKey('wrong-dot')), findsNothing);
  });

  testWidgets('two marked rows that cannot both be right show red', (t) async {
    await start(t);
    await open(t, LiarPage(bank: bank, answer: 'crane'));
    final words = bank.guessable(5).where((w) => w != 'crane').toList();
    final a = LiarRow.of('crane', 'slate', plain: true);
    // a second word, and a mark on each row, that contradict each other
    late String second;
    late int at;
    final first = (at: 0, mark: tapLie(null, 0, a.shown[0])!.mark);
    search:
    for (final w in words) {
      final b = LiarRow.of('crane', w, plain: true);
      for (var i = 0; i < 5; i++) {
        if (liarRed([a, b], [first, tapLie(null, i, b.shown[i])]).isNotEmpty) {
          second = w;
          at = i;
          break search;
        }
      }
    }
    await play(t, 'slate');
    await play(t, second);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('tile-0-0')));
    await t.pump();
    expect(find.byKey(const ValueKey('wrong-dot')), findsNothing);
    await t.tap(find.byKey(ValueKey('tile-1-$at')));
    await t.pump();
    expect(find.byKey(const ValueKey('wrong-dot')), findsWidgets);
  });

  testWidgets('its lesson refuses a word guessed before', (t) async {
    await start(t);
    await open(t, LiarLessonPage(onTaught: () {}, onClose: () {}));
    await t.pumpAndSettle();
    await play(t, 'slate');
    await play(t, 'slate');
    expect(find.text('already guessed'), findsOneWidget);
    expect(tile(t, 0, 0).mark, isNotNull);
    expect(tile(t, 1, 0).mark, isNull);
  });
}
