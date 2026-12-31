import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/saved_words.dart';
import 'package:lexodle/shelf.dart';
import 'package:lexodle/shelf_view.dart';
import 'package:lexodle/today_page.dart';
import 'package:lexodle/wiktionary.dart';
import 'package:lexodle/word_page.dart';
import 'package:lexodle/words.dart';
import 'package:lexodle/words_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.setup(lang: 'en', mode: GameMode.classic);
  });

  void play(
    GameMode mode,
    List<String> answers, {
    bool won = true,
    String daily = '',
    DateTime? at,
  }) {
    appState.history.add(
      at: (at ?? DateTime(2026, 10, 3)).millisecondsSinceEpoch,
      lang: 'en',
      mode: mode,
      length: 5,
      tries: 6,
      pool: 100,
      answers: answers,
      won: won,
      daily: daily,
      guesses: const [],
    );
  }

  test('a word sits on the shelf of the month and mode that first won it', () {
    final h = History();
    void add(GameMode m, String w, DateTime at, bool won) => h.add(
      at: at.millisecondsSinceEpoch,
      lang: 'en',
      mode: m,
      length: 5,
      tries: 6,
      pool: 100,
      answers: [w],
      won: won,
      guesses: const [],
    );
    add(GameMode.blind, 'river', DateTime(2026, 8, 2), false);
    add(GameMode.classic, 'river', DateTime(2026, 9, 2), true);
    add(GameMode.quartet, 'river', DateTime(2026, 10, 2), true);
    add(GameMode.quartet, 'stone', DateTime(2026, 10, 2), true);
    final slots = shelfSlots(h);
    expect(slots['en\triver']!.mode, GameMode.classic);
    expect(slots['en\triver']!.month, DateTime(2026, 9));
    final shelves = shelvesOf([
      'old',
      'river',
      'stone',
    ], (k) => slots['en\t$k']);
    expect(shelves.map((s) => s.$1), [
      DateTime(2026, 10),
      DateTime(2026, 9),
      null,
    ]);
    expect(shelves.last.$2, ['old']);
  });

  test('a saved word sits on the shelf of the month it was saved in', () {
    final h = appState.history;
    play(GameMode.blind, ['river'], won: false, at: DateTime(2026, 8, 2));
    play(GameMode.quartet, ['river', 'stone'], at: DateTime(2026, 9, 2));
    play(GameMode.relay, ['crane'], won: false, at: DateTime(2026, 9, 3));
    SavedWord word(String w, String date) =>
        SavedWord(lang: 'en', word: w, date: date);
    final slots = savedSlots([
      word('river', '2026-12-30'),
      word('crane', '2026-10-01'),
      word('other', '2026-10-01'),
      word('stone', 'no date'),
    ], h);
    // the mode that won it, as in the collection, though another missed it first
    expect(slots['en\triver']!.mode, GameMode.quartet);
    expect(slots['en\triver']!.month, DateTime(2026, 12));
    // never won: the mode that missed it
    expect(slots['en\tcrane']!.mode, GameMode.relay);
    // no game had it: a month and no mode
    expect(slots['en\tother']!.mode, isNull);
    expect(slots['en\tother']!.month, DateTime(2026, 10));
    expect(slots['en\tstone'], isNull);
  });

  testWidgets('the saved words turn into shelves too, and keep all they show', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(() => WordBank.languages());
    appState.savedWords = SavedWords();
    appState.saveWord('fr', 'ombre', null, today: '2026-10-02');
    appState.saveWord(
      'en',
      'light',
      WordInfo(
        url: '',
        ipa: ['/laɪt/'],
        blocks: [PosBlock('Noun')..senses.add(Sense('what lets you see'))],
      ),
      today: '2026-11-05',
    );
    final note = 'a note of mine ' * 8;
    appState.setWordNote('en', 'light', note);
    play(GameMode.quartet, ['light']);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: WordsPage()),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pumpAndSettle();
    // the list first, as ever: no modes over it
    expect(find.byKey(const ValueKey('word-row-en-light')), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-modes')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('words-shelf')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-row-en-light')), findsNothing);
    expect(find.text('november 2026'), findsOneWidget);
    expect(find.text('october 2026'), findsOneWidget);
    // the count, and the goal card under the shelves
    expect(find.text('2 words saved'), findsNWidgets(2));
    // every word here is saved: a ribbon on each would say nothing
    expect(find.byKey(const ValueKey('shelf-ribbon-en\tlight')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('shelf-spine-en\tlight')));
    await tester.pumpAndSettle();
    expect(find.text('what lets you see'), findsOneWidget);
    expect(find.text('noun · /laɪt/'), findsOneWidget);
    expect(find.text('✎ $note'), findsOneWidget);
    expect(find.text('2026-11-05'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('peek-open')));
    await tester.pumpAndSettle();
    expect(find.byType(WordPage), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    Future<void> pick(String icon) async {
      final chip = find.byKey(ValueKey('shelf-mode-$icon'));
      await tester.ensureVisible(chip);
      await tester.pumpAndSettle();
      await tester.tap(chip);
      await tester.pumpAndSettle();
    }

    await pick('layout-grid');
    expect(find.text('1 word saved · quartet'), findsOneWidget);
    expect(find.byKey(const ValueKey('shelf-spine-fr\tombre')), findsNothing);
    await pick('columns');
    expect(find.text('no saved word matches.'), findsOneWidget);

    // back in the list, the mode does not hide a word
    await tester.tap(find.byKey(const ValueKey('words-shelf')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('word-row-fr-ombre')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the collected words turn into shelves, filtered by mode', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    appState.collection
      ..addWord('en', 'light')
      ..addWord('en', 'about');
    play(GameMode.quartet, ['light']);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WordsPage())),
    );
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('words-tab-collected')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('collected-shelf')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-spine-light')), findsOneWidget);
    expect(find.text('october 2026'), findsOneWidget);
    expect(find.text('date not kept'), findsOneWidget);
    expect(find.text('2 words won in english'), findsOneWidget);
    final quartet = find.byKey(const ValueKey('shelf-mode-layout-grid'));
    await tester.ensureVisible(quartet);
    await tester.pumpAndSettle();
    await tester.tap(quartet);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('shelf-spine-about')), findsNothing);
    expect(find.text('1 word won in english · quartet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shelf-spine-light')));
    await tester.pump();
    expect(find.byKey(const ValueKey('shelf-opened')), findsOneWidget);
    expect(find.text('open the entry ›'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a screen reader can pull a word out of its shelf', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CustomScrollView(
            slivers: [
              ShelfSliver(
                shelves: const [
                  (null, ['light']),
                ],
                monthName: (_) => 'date not kept',
                langOf: (_) => 'en',
                wordOf: (key) => key,
              ),
            ],
          ),
        ),
      ),
    );
    tester.semantics.tap(find.semantics.byLabel('light'));
    await tester.pump();
    expect(find.byKey(const ValueKey('shelf-opened')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the shelves fit a small screen with huge text', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    appState.collection.addWord('en', 'mmmmmmmm');
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: const Scaffold(body: WordsPage()),
      ),
    );
    await tester.pump();
    await tester.drag(
      find.byKey(const ValueKey('words-pages')),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('collected-shelf')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('all done: today\'s words above the list, a missed one too', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = dailyDate();
    appState.daily.clear();
    for (final m in GameMode.standard) {
      appState.dailyLogOf('en', m).clear();
    }
    appState.chooseDaily('en', GameMode.lockdown, on: true);
    appState.recordDaily(today, dailySolved);
    play(GameMode.classic, ['about'], daily: today, at: DateTime.now());
    Future<void> show() async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: TodayPage(key: UniqueKey())),
        ),
      );
      await tester.pump();
    }

    await show();
    // a daily still open: no card, no word
    expect(find.byKey(const ValueKey('today-done-card')), findsNothing);
    expect(find.text('about'), findsNothing);
    appState.recordDaily(today, dailyMissed, mode: GameMode.lockdown);
    play(
      GameMode.lockdown,
      ['crane'],
      won: false,
      daily: today,
      at: DateTime.now(),
    );
    await show();
    final card = find.byKey(const ValueKey('today-done-card'));
    expect(card, findsOneWidget);
    expect(find.byKey(const ValueKey('done-word-about')), findsOneWidget);
    expect(find.byKey(const ValueKey('done-word-crane')), findsOneWidget);
    expect(
      tester.getBottomLeft(card).dy,
      lessThan(
        tester.getTopLeft(find.byKey(const ValueKey('today-row-classic'))).dy,
      ),
    );
    await tester.tap(find.byKey(const ValueKey('done-word-about')));
    await tester.pump();
    expect(find.text('open the entry ›'), findsOneWidget);

    // a lost quartet: the word solved on it is not marked missed
    appState.chooseDaily('en', GameMode.quartet, on: true);
    appState.recordDaily(today, dailyMissed, mode: GameMode.quartet);
    appState.history.add(
      at: DateTime.now().millisecondsSinceEpoch,
      lang: 'en',
      mode: GameMode.quartet,
      length: 5,
      tries: 9,
      pool: 100,
      answers: ['stone', 'river'],
      won: false,
      daily: today,
      guesses: const [GuessRow(game: 0, n: 0, word: 'stone')],
    );
    await show();
    Color? ink(String w) => tester
        .widget<Text>(
          find.descendant(
            of: find.byKey(ValueKey('done-word-$w')),
            matching: find.byType(Text),
          ),
        )
        .style!
        .color;
    expect(ink('stone'), ink('about'));
    expect(ink('river'), ink('crane'));
    expect(tester.takeException(), isNull);
  });
}
