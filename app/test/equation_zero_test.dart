import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/equations.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/replay.dart';
import 'package:lexodle/words.dart';

/// 0 as a number of an equation: from [dailyEquationZeroFrom] only.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const before = '2026-12-28', from = dailyEquationZeroFrom;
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
    for (final bank in [old, now]) {
      for (final (date, pool) in [(before, old), (from, now)]) {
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
    expect(lawOfGame(now, row('', late)).eligible.length, 476);
    // 23:00 IST on the 28th
    final eve = DateTime.utc(2026, 12, 28, 17, 30).millisecondsSinceEpoch;
    expect(lawOfGame(now, row('', eve)).eligible.length, 206);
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
