import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/blitz_page.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/given_rows.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/puzzle.dart' show savedAnswerHash;
import 'package:lexodle/ui.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The blitz screen, played through with a clock of its own.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late WordBank bank;
  var now = Duration.zero;

  Future<void> start(WidgetTester t, {String day = '2027-01-06'}) async {
    dailyClock = () => DateTime.parse('${day}T06:00:00Z');
    addTearDown(() => dailyClock = TrustedClock.now);
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await appState.load();
    appState.daily.clear();
    appState.progress.clear();
    appState.setup(lang: 'en', length: 5, tries: 6, mode: GameMode.blitz);
    appState.lex.veteran = true;
    appState.dailyIntroSeen = true;
    await t.binding.setSurfaceSize(const Size(420, 1100));
    addTearDown(() => t.binding.setSurfaceSize(null));
    now = Duration.zero;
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

  Future<void> openDaily(WidgetTester t) => open(
    t,
    BlitzPage(
      bank: bank,
      date: dailyDate(),
      daily: DailyBlitz.of(bank),
      clock: () => now,
    ),
  );

  Future<void> pass(WidgetTester t, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      now += const Duration(seconds: 1);
      await t.pump(const Duration(seconds: 1));
    }
  }

  Future<void> type(WidgetTester t, String w) async {
    for (final ch in w.split('')) {
      await t.sendKeyEvent(LogicalKeyboardKey.keyA, character: ch);
    }
    await t.pump();
  }

  Future<void> play(WidgetTester t, String w) async {
    await type(t, w);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
  }

  BlitzPills pills(WidgetTester t) => t.widget(find.byType(BlitzPills));
  String note(WidgetTester t) =>
      t.widget<Text>(find.byKey(const ValueKey('blitz-note'))).data!;
  String caption(WidgetTester t) =>
      t.widget<Caption>(find.byKey(const ValueKey('blitz-previous'))).text;
  Mark? mark(WidgetTester t, int r, int i) =>
      t.widget<MarkTile>(find.byKey(ValueKey('tile-$r-$i'))).mark;

  testWidgets('the daily: clock, chain, end, and one record', (t) async {
    await start(t);
    final words = DailyBlitz.of(bank)!.words(3);
    await openDaily(t);
    // the clock waits for the first letter
    await pass(t, 5);
    expect(pills(t).timer.elapsedMs, 0);
    expect(pills(t).limit.inSeconds, 90);

    await type(t, words[0]);
    await pass(t, 4);
    expect(pills(t).timer.elapsedMs, 4000);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.pump();
    expect(pills(t).limit.inSeconds, 108);
    expect(pills(t).solved, 1);
    expect(find.text(words[0]), findsNothing);
    expect(note(t), contains(words[0]));
    // and stands still while the word is on show
    now += const Duration(milliseconds: 900);
    await t.pump(const Duration(milliseconds: 950));
    expect(pills(t).timer.elapsedMs, lessThan(4100));
    // the word before opens the board, with its colours, and the keys have them
    expect(find.byType(GivenRows), findsOneWidget);
    expect([
      for (var i = 0; i < 5; i++) mark(t, 0, i),
    ], evaluate(words[1], words[0], plain: true));
    expect(mark(t, 1, 0), isNull);
    final keys = t.widget<LetterKeyboard>(find.byType(LetterKeyboard)).marks;
    expect(keys[words[1][0]], isIn([Mark.correct, Mark.present]));
    expect(caption(t), endsWith(words[1][0]));
    // and cannot be guessed again
    await play(t, words[0]);
    expect(find.textContaining('already'), findsOneWidget);
    await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);

    // five misses, and the word goes by with nothing for it
    const misses = [
      'fuzzy',
      'mummy',
      'puppy',
      'kudzu',
      'vivid',
      'jazzy',
      'civic',
    ];
    final wrong = misses.where((w) => w != words[1] && w != words[0]).take(5);
    for (final w in wrong) {
      expect(note(t), isNot(contains(words[1])));
      await play(t, w);
    }
    expect(appState.dailyFor('en', dailyDate(), GameMode.blitz)!.over, isFalse);
    expect(note(t), contains(words[1]));
    expect(pills(t).solved, 1);
    await t.pump(const Duration(seconds: 1));

    final left = pills(t).limit.inMilliseconds - pills(t).timer.elapsedMs;
    await pass(t, left ~/ 1000 + 2);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('blitz-stats')), findsOneWidget);
    final day = appState.dailyFor('en', dailyDate(), GameMode.blitz)!;
    expect((day.over, day.won), (true, true));
    expect(appState.dailyStreakFor('en', GameMode.blitz), 1);
    final kept = appState.history.games.last;
    expect(kept.answers, words);
    expect(appState.history.blitzSolvedOn(dailyDate(), 'en'), 1);

    // opened again: over, and not counted twice
    final games = appState.history.games.length;
    await openDaily(t);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('blitz-stats')), findsOneWidget);
    expect(appState.history.games.length, games);
  });

  testWidgets('the board ends above the words over it', (t) async {
    await start(t);
    for (final size in const [Size(384, 764), Size(360, 580)]) {
      appState.daily.clear();
      await t.binding.setSurfaceSize(size);
      await openDaily(t);
      await t.pumpAndSettle();
      final board = t.getRect(find.byKey(const ValueKey('boards-scroll')));
      final words = t.getRect(find.byKey(const ValueKey('blitz-note')));
      expect(board.bottom, lessThanOrEqualTo(words.top + .5), reason: '$size');
    }
    await open(t, const SizedBox());
  });

  testWidgets('a daily of before the chain is played as it was', (t) async {
    await start(t, day: '2027-01-04');
    final words = DailyBlitz.of(bank)!.words(2);
    await openDaily(t);
    await play(t, words[0]);
    expect(pills(t).limit.inSeconds, 115);
    await t.pump(const Duration(milliseconds: 950));
    expect(find.byType(GivenRows), findsNothing);
    expect(mark(t, 0, 0), isNull);
    expect(caption(t), endsWith(words[0]));
    await open(t, const SizedBox());
  });

  testWidgets('a free run left before the chain goes on as it was', (t) async {
    await start(t);
    const key = 'p|en|blitz|5|6';
    appState.saveProgress(key, {
      'ah': [savedAnswerHash('crane'), savedAnswerHash('clamp')],
      'g': ['crane', 'moist'],
      'in': <String, dynamic>{},
      'sm': [1000, 2000],
    }, ms: 2000);
    Widget page() => BlitzPage(bank: bank, clock: () => now);
    await open(t, page());
    await t.tap(find.byKey(const ValueKey('blitz-paused')));
    await t.pump();
    expect(find.byType(GivenRows), findsNothing);
    expect(caption(t), endsWith('crane'));
    // the first word gave 25 seconds, the clue at the second 5
    expect(pills(t).limit.inSeconds, 120);
    expect(mark(t, 0, 0), Mark.present);
    await play(t, 'clamp');
    await open(t, const SizedBox());
    expect(appState.progressFor(key)!['ch'], isNull);
    // and a new one is a chain, still one when it is opened again
    appState.clearProgress(key);
    await open(t, page());
    await play(t, 'moist');
    await open(t, const SizedBox());
    expect(appState.progressFor(key)!['ch'], isTrue);
  });

  testWidgets('the daily of an earlier day counts, and is not that daily', (
    t,
  ) async {
    await start(t);
    const date = '2026-10-24';
    final streak = appState.dailyStreakFor('en', GameMode.blitz);
    Widget page() => BlitzPage(
      bank: bank,
      date: date,
      daily: DailyBlitz.of(bank, date),
      past: true,
      clock: () => now,
    );
    await open(t, page());
    await play(t, DailyBlitz.of(bank, date)!.words(1).single);
    await t.pump(const Duration(seconds: 1));
    await pass(t, 120);
    await t.pumpAndSettle(const Duration(seconds: 3));
    final g = appState.history.scoredGames.last;
    expect((g.daily, g.past, g.mode), (date, true, GameMode.blitz));
    expect(appState.dailyFor('en', date, GameMode.blitz), isNull);
    expect(appState.dailyStreakFor('en', GameMode.blitz), streak);
    final games = appState.history.games.length;
    await open(t, page());
    await play(t, 'moist');
    await pass(t, 100);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(appState.history.games.length, games, reason: 'it counts once');
  });

  testWidgets('leaving stops the clock, and the board is covered', (t) async {
    await start(t);
    await openDaily(t);
    await type(t, 'cra');
    await pass(t, 10);
    final words = DailyBlitz.of(bank)!.words(1);

    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await pass(t, 30);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    t.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await t.pump();
    expect(find.byKey(const ValueKey('blitz-paused')), findsOneWidget);
    await pass(t, 5);
    expect(pills(t).timer.elapsedMs, 10000);
    await t.tap(find.byKey(const ValueKey('blitz-paused')));
    await t.pump();
    await pass(t, 2);
    expect(pills(t).timer.elapsedMs, 12000);

    // the page closed and opened again: the time is gone all the same
    await open(t, const SizedBox());
    await openDaily(t);
    expect(find.byKey(const ValueKey('blitz-paused')), findsOneWidget);
    expect(pills(t).timer.elapsedMs, 12000);
    await t.tap(find.byKey(const ValueKey('blitz-paused')));
    await t.pump();
    for (var i = 0; i < 3; i++) {
      await t.sendKeyEvent(LogicalKeyboardKey.backspace);
    }
    await play(t, words.single);
    expect(pills(t).solved, 1);
    await t.pump(const Duration(seconds: 1));
    await open(t, const SizedBox());
  });

  testWidgets('a free run goes on where it was, and starts anew', (t) async {
    await start(t);
    Widget page() => BlitzPage(bank: bank, random: Random(4), clock: () => now);
    await open(t, page());
    await play(t, 'moist');
    final first = mark(t, 0, 0);
    expect(first, isNotNull);
    await pass(t, 3);
    await open(t, const SizedBox());
    await open(t, page());
    await t.tap(find.byKey(const ValueKey('blitz-paused')));
    await t.pump();
    expect(mark(t, 0, 0), first);
    await pass(t, 100);
    await t.pumpAndSettle(const Duration(seconds: 3));
    expect(find.byKey(const ValueKey('blitz-stats')), findsOneWidget);
    // no word found is a run lost
    expect(appState.history.games.last.won, isFalse);
    await t.tap(find.text('replay'));
    // (the header waits for a second tap)
    await t.pump(const Duration(milliseconds: 350));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('blitz-stats')), findsNothing);
    expect(pills(t).timer.elapsedMs, 0);
    expect(mark(t, 0, 0), isNull);
  });

  testWidgets('a guess that tells nothing new adds nothing', (t) async {
    await start(t);
    await openDaily(t);
    final word = DailyBlitz.of(bank)!.words(1).single;
    final grey = bank.valid
        .where((w) => w.length == 5 && !w.split('').any(word.contains))
        .toList();
    // two words of the same letters
    late String a, b;
    final seen = <String, String>{};
    for (final w in grey) {
      final k = (w.split('')..sort()).join();
      if (seen[k] case final other?) {
        (a, b) = (other, w);
        break;
      }
      seen[k] = w;
    }
    await play(t, a);
    expect(pills(t).gain, blitzClueGain(0));
    await play(t, b);
    expect(pills(t).gain, 0);
    expect(note(t), isNotEmpty);
    // a guess made already is refused
    await play(t, b);
    expect(find.textContaining('already'), findsOneWidget);
    await open(t, const SizedBox());
  });
}
