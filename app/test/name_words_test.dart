import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/blitz.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/name_words.dart';
import 'package:lexodle/retired_words.dart';
import 'package:lexodle/swear_words.dart';
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/words.dart';

/// A word that is only a name is a guess and never an answer, in a daily or in
/// any other game, from [namesOutFrom]; and every daily that was not one is what
/// it was.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final before = dailyShift(namesOutFrom, -1);

  void today(String date) {
    dailyClock = () => DateTime.parse('${date}T06:00:00Z');
    WordBank.clearCache();
  }

  setUp(() => today(namesOutFrom));
  tearDown(() {
    dailyClock = TrustedClock.now;
    WordBank.clearCache();
  });

  Future<WordBank> load(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  test('the names are words of their list, and stay guesses', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      for (final w in nameWords(l.code)) {
        expect(bank.valid, contains(w), reason: '${l.code} $w');
        expect(isSwear(l.code, w), isFalse, reason: '${l.code} $w');
      }
    }
  });

  test('a word that is an ordinary word too is no name', () {
    const ordinary = {
      'en': 'rose mark billy china turkey jimmy peter daisy violets rooks',
      'es': 'rosa rebeca victoria granada pilar judas',
      'fr': 'pierre rose marie olivier hélice cannes',
      'de': 'rosine kamille brenner roman ernst engel springer leiden helm',
      'it': 'rosa leone mosca marina angelo rosario elio',
      'pt': 'rosa pinto peru madeira domingo janeiro oliveira',
      'nl': 'roos koos edel hagen',
      'pl': 'marek nick polska',
      'sv': 'hans dina inga axel fred gardiner barna',
      'da': 'hans karry gardiner silke villa chance',
      'nb': 'hans fred rosa løven bolla børsa gardiner',
      'tr': 'deniz anne ayla',
      'ro': 'român victoria goma',
      'cs': 'davy rodin',
      'id': 'medan padang natal',
      'hu': 'virág hatvan vinnie',
      'ca': 'clara victòria',
    };
    for (final e in ordinary.entries) {
      for (final w in e.value.split(' ')) {
        expect(isName(e.key, w), isFalse, reason: '${e.key} $w');
      }
    }
  });

  test('no game but a daily draws one, whatever the draw', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      for (final n in l.lengths) {
        final words = bank.answers(n);
        for (final draw in Draw.values) {
          final w = bank.drawWeights(n, draw);
          for (final (i, x) in words.indexed) {
            expect(w[i] == 0, isName(l.code, x), reason: '${l.code} $x');
          }
        }
        // the chances the scores are worked out under have not moved
        expect(bank.law(n, Draw.sigmoid)!.values, everyElement(greaterThan(0)));
      }
    }
  });

  test('the day before, everything was as it had been', () async {
    today(before);
    final bank = await load('en');
    expect(bank.drawWeights(5, Draw.sigmoid), bank.curveWeights(5));
    expect(bank.canAnswer('zhang'), isTrue);
    expect(bank.canAnswer('zhang', namesOutFrom), isFalse);
  });

  test('a versus and a blitz never have one', () async {
    final bank = await load('de');
    final rng = Random(3);
    for (var n = 0; n < 300; n++) {
      final m = n.isEven ? GameMode.classic : GameMode.quartet;
      expect(
        VersusPuzzle.draw(bank, m, rng)!.answers.where((w) => isName('de', w)),
        isEmpty,
      );
    }
    // (the search after a draw with no luck skips them too)
    final names = nameWords('de').where((w) => w.length == 5).toList();
    expect(
      nextInChain(
        [...names, 'stuhl'],
        null,
        {},
        (_) => 0,
        skip: (w) => !bank.canAnswer(w),
      ),
      'stuhl',
    );
  });

  // the draw of a version of the app from before the swear words and the names
  // (the list has one more word, never drawn, so it keeps its own replay)
  int oldPick(String key, WordBank bank, String code, String day) {
    final all = bank.dailyOn(day);
    return dailyCurveIndex(
      key,
      day,
      [...all.curveWeights(dailyLength), 0],
      retired: (i, ds) =>
          i < all.answers(dailyLength).length &&
          retiredAnswer(code, bank.dailyOn(ds).answers(dailyLength)[i], ds),
    );
  }

  test('a daily changes only on a day that had one', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      for (final mode in [
        GameMode.classic,
        GameMode.lockdown,
        GameMode.blind,
        GameMode.liar,
      ]) {
        final key = mode == GameMode.classic
            ? l.code
            : '${l.code}|${mode.name}';
        for (var n = -30; n < 365; n++) {
          final day = dailyShift(namesOutFrom, n);
          final was = bank
              .dailyOn(day)
              .answers(dailyLength)[oldPick(key, bank, l.code, day)];
          final now = Daily.of(bank, day, mode)!.answer;
          // (from [dictionaryAnswersFrom] a word no dictionary has goes too)
          if (n < 0 || !isSwear(l.code, was) && bank.canAnswer(was, day)) {
            expect(now, was, reason: '$key $day');
          } else {
            expect(isName(l.code, now), isFalse, reason: '$key $day');
            expect(isSwear(l.code, now), isFalse, reason: '$key $day');
          }
        }
      }
    }
  });

  test(
    'no daily of more words has one, and earlier days are as were',
    () async {
      for (final code in ['en', 'de', 'da']) {
        final bank = await load(code);
        for (final mode in [GameMode.quartet, GameMode.relay, GameMode.duo]) {
          for (var n = 0; n < 200; n++) {
            final day = dailyShift(namesOutFrom, n);
            expect(
              DailyMulti.of(
                bank,
                mode,
                day,
              )!.answers.where((w) => isName(code, w)),
              isEmpty,
              reason: '$code $day',
            );
          }
          // the day before has the words it had when it was that day
          final now = DailyMulti.of(bank, mode, before)!.answers;
          today(before);
          expect(DailyMulti.of(await load(code), mode, before)!.answers, now);
          today(namesOutFrom);
        }
        for (var n = 0; n < 60; n++) {
          final run = DailyBlitz.of(bank, dailyShift(namesOutFrom, n))!;
          expect(run.words(30).where((w) => isName(code, w)), isEmpty);
        }
      }
    },
  );

  test('a mastermind is never left with names alone', () async {
    final bank = await load('de');
    final all = bank.guessable(5);
    final rng = Random(9);
    for (var n = 0; n < 40; n++) {
      final day = dailyShift(namesOutFrom, n);
      for (final how in ['random', 'largest', 'daily']) {
        var left = how == 'daily' ? bank.dailyOn(day).answers(5) : all;
        final guesses = <String>[], marks = <List<Mark>>[];
        for (var k = 0; k < 6; k++) {
          final g = left[rng.nextInt(left.length)];
          final m = switch (how) {
            'random' => mastermindReply(left, g, rng, can: bank.canAnswer),
            'largest' => mastermindLargest(left, g, can: bank.canAnswer),
            _ => mastermindDailyAnswer(bank, day, guesses, marks, g),
          };
          guesses.add(g);
          marks.add(m);
          if (m.every((x) => x == Mark.correct)) {
            expect(isName('de', g), isFalse, reason: '$how $day');
            break;
          }
          left = filterEligible(left, g, m);
          expect(left.any(bank.canAnswer), isTrue, reason: '$how $day');
        }
      }
    }
  });
}
