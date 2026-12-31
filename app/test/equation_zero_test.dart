import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/diy.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/first_run/modes_tour_page.dart';
import 'package:lexodle/game.dart';
import 'package:lexodle/help.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/main.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/replay.dart';
import 'package:lexodle/routes.dart';
import 'package:lexodle/words.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 0 as a number of an equation: from [dailyEquationZeroFrom], and only added or
/// taken away from [dailyEquationNoTimesZeroFrom].
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const before = '2026-12-28', from = dailyEquationZeroFrom;
  const eve = '2026-12-31', last = dailyEquationNoTimesZeroFrom;
  final loneZero = RegExp(r'(?<!\d)0(?!\d)');

  Future<WordBank> load(String date) async {
    final langs = await WordBank.languages();
    return Equations.load(langs.firstWhere((l) => l.code == 'en'), date: date);
  }

  test('the old pool is the new one without a lone 0', () async {
    final old = await load(before), now = await load(from);
    for (final (n, was, is_) in [
      (6, 206, 476),
      (7, 6371, 11857),
      (8, 17356, 67346),
    ]) {
      expect(old.answers(n).length, was);
      expect(now.answers(n).length, is_);
      expect(old.answers(n), [
        for (final e in now.answers(n))
          if (!loneZero.hasMatch(e)) e,
      ]);
    }
    expect(now.valid, containsAll(['15+0=15', '0*7+2=2']));
    expect(old.valid, isNot(contains('15+0=15')));
    expect(now.valid.any(RegExp(r'(^|[-+*/=])0\d').hasMatch), isFalse);
  });

  test('nothing multiplies or divides with a 0 from its date', () async {
    // (worked out another way than the app does)
    bool pointless(String e) => e
        .split('=')
        .first
        .split(RegExp(r'[-+]'))
        .map((term) => term.split(RegExp(r'[*/]')))
        .any((numbers) => numbers.length > 1 && numbers.contains('0'));
    final was = await load(eve), now = await load(last);
    for (final (n, count) in [(6, 206), (7, 7595), (8, 18566)]) {
      expect(now.answers(n).length, count);
      expect(now.answers(n), [
        for (final e in was.answers(n))
          if (!pointless(e)) e,
      ]);
    }
    expect(
      now.valid,
      containsAll(['8-2*4=0', '15+0=15', '9*9-0=81', '9*10=90', '100/5=20']),
    );
    for (final e in ['0*8270=0', '0*78/2=0', '5+0*83=5', '0/9+5=5']) {
      expect(was.valid, contains(e));
      expect(now.valid, isNot(contains(e)));
      // a guess of a game of the days before is still one
      expect(now.had(e), isTrue);
      expect(equationProblem(e, date: eve), isNull);
      expect(equationProblem(e, date: last), 'no × or ÷ with a 0');
    }
    for (final e in ['8-2*4=0', '15+0=15', '9*10=90']) {
      expect(equationProblem(e, date: last), isNull);
    }
    // what is wrong anyway keeps its own reason
    expect(equationProblem('5/0+1=1', date: last), 'no dividing by 0');
    expect(equationProblem('0*5=3', date: last), 'both sides must be equal');
  });

  test('a made equation of the days before still opens', () {
    final old = DiyPuzzle('en', '0*8270=0', 5, mode: GameMode.equations);
    expect(
      DiyPuzzle.parse(Uri.parse(Uri.parse(old.link).fragment))?.word,
      '0*8270=0',
    );
  });

  test('a lone 0 is a fault only before the date', () {
    expect(equationProblem('5+0=5', date: before), isNotNull);
    expect(equationProblem('5+0=5', date: from), isNull);
    expect(equationProblem('5-5=0', date: from), isNull);
    expect(equationProblem('05+1=6', date: from), isNotNull);
    expect(equationProblem('5-5=00', date: from), isNotNull);
  });

  test('the daily is drawn from the pool of its date', () async {
    // whichever bank it is asked with
    final old = await load(before), now = await load(from);
    final clean = await load(last);
    for (final bank in [old, now, clean]) {
      for (final (date, pool) in [
        (before, old),
        (from, now),
        (eve, now),
        (last, clean),
      ]) {
        final answers = pool.answers(equationDailyLength);
        expect(
          Daily.of(bank, date, GameMode.equations)!.answer,
          answers[dailyIndex('equations', date, answers.length)],
        );
      }
    }
  });

  test('a game of the history is replayed with the pool of its day', () async {
    final now = await load(from);
    GameRow row(String daily, int at) => GameRow(
      id: 1,
      at: at,
      lang: 'en',
      mode: GameMode.equations,
      length: 6,
      tries: 5,
      pool: 0,
      answers: const ['4*7=28'],
      won: true,
      daily: daily,
    );
    final late = DateTime.utc(2027, 1, 5).millisecondsSinceEpoch;
    expect(lawOfGame(now, row(before, late)).eligible.length, 206);
    expect(lawOfGame(now, row(from, late)).eligible.length, 476);
    expect(lawOfGame(now, row(last, late)).eligible.length, 206);
    expect(lawOfGame(now, row('', late)).eligible.length, 206);
    // 23:00 IST on the 28th and on the 31st
    final day28 = DateTime.utc(2026, 12, 28, 17, 30).millisecondsSinceEpoch;
    expect(lawOfGame(now, row('', day28)).eligible.length, 206);
    final day31 = DateTime.utc(2026, 12, 31, 17, 30).millisecondsSinceEpoch;
    expect(lawOfGame(now, row('', day31)).eligible.length, 476);
  });

  testWidgets('a game says why, and one open past midnight can be won', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 1700));
    final clock = dailyClock;
    dailyClock = () => DateTime.utc(2027, 1, 1, 6);
    addTearDown(() => dailyClock = clock);
    await appState.load();
    appState.endNumbersOpen = true;
    appState.lex.veteran = true;
    // the pool the page is given once the day has changed
    final bank = (await tester.runAsync(() => load(last)))!;
    await tester.pumpWidget(
      MaterialApp(
        home: GamePage(
          bank: bank,
          mode: GameMode.equations,
          practice: true,
          daily: const Daily('', '0*8270=0', length: 8, tries: 5),
        ),
        onGenerateRoute: onGenerateRoute,
      ),
    );
    await tester.pump();
    Future<void> play(String e) async {
      for (final ch in e.split('')) {
        await tester.tap(find.text(ch).last);
        await tester.pump();
      }
      await tester.tap(find.text('enter'));
      await tester.pump();
    }

    await play('0×8271=0');
    expect(find.text('no × or ÷ with a 0'), findsOneWidget);
    for (var i = 0; i < 8; i++) {
      await tester.tap(find.text('⌫'));
      await tester.pump();
    }
    await play('0×8270=0');
    expect(find.textContaining('solved in 1 of 5'), findsOneWidget);
  });

  testWidgets('the 0 is taught before the first guess, from its date', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({'seenHowTo': true});
    await tester.binding.setSurfaceSize(const Size(420, 900));
    final clock = dailyClock;
    addTearDown(() => dailyClock = clock);
    await appState.load();
    const rule = 'a 0 can go with +, − or =, never with × or ÷.';
    for (final (day, taught) in [(31, findsNothing), (32, findsOneWidget)]) {
      dailyClock = () => DateTime.utc(2026, 12, day, 6);
      final help = modeHelp(GameMode.equations).first.lines;
      expect(help.contains(rule), day == 32);
      expect(help.every((l) => l.length < 60), isTrue);
      await tester.runAsync(() => loadLessonBank(GameMode.equations));
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey(day),
          home: ModeLessonPage(mode: GameMode.equations, onDone: () {}),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.textContaining('it must be true.'), findsOneWidget);
      expect(find.textContaining(rule), taught);
      await tester.pumpWidget(
        MaterialApp(
          key: ValueKey('tour $day'),
          home: ModesTourPage(onLearn: (_) {}, onDone: () {}),
        ),
      );
      await tester.pumpAndSettle();
      while (find.text(GameMode.equations.label).evaluate().isEmpty) {
        await tester.tap(find.byKey(const ValueKey('tour-next')));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining(rule), taught);
    }
  });

  test('two loads at once share their pools', () async {
    final de = (await WordBank.languages()).firstWhere((l) => l.code == 'de');
    final both = await Future.wait([
      Equations.load(de, date: from),
      Equations.load(de, date: from),
    ]);
    for (final bank in both) {
      expect(Equations.bankFor(bank, before).answers(6).length, 206);
    }
  });
}
