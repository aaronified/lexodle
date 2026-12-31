import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/clock.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/first_run/first_game_engine.dart';
import 'package:lexodle/first_run/mode_lesson_page.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/retired_words.dart';
import 'package:lexodle/swear_words.dart';
import 'package:lexodle/versus_game.dart';
import 'package:lexodle/words.dart';

/// From [dictionaryAnswersFrom] every answer is a word of a dictionary of its
/// language, or one kept by hand; the others are guesses only. Every daily that
/// was not one of them is what it was.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final before = dailyShift(dictionaryAnswersFrom, -1);

  void today(String date) {
    dailyClock = () => DateTime.parse('${date}T06:00:00Z');
    WordBank.clearCache();
  }

  setUp(() => today(dictionaryAnswersFrom));
  tearDown(() {
    dailyClock = TrustedClock.now;
    WordBank.clearCache();
  });

  Future<WordBank> load(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  test('the lists hold words of the language, and they stay guesses', () async {
    for (final l in await WordBank.languages()) {
      final raw = await rootBundle.loadString(
        'assets/words/undrawn/${l.code}.txt',
      );
      final listed = raw.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
      final bank = await WordBank.load(l);
      for (final w in listed) {
        expect(bank.had(w), isTrue, reason: '${l.code} $w');
        expect(bank.canAnswer(w), isFalse, reason: '${l.code} $w');
      }
      if ({'ru', 'uk'}.contains(l.code)) expect(listed, isEmpty);
    }
  });

  test('misspellings, chat words and foreign words are guesses only', () async {
    const out = {
      'en': 'untill ofcourse aswell thankyou atleast bruh hmmm sheesh prolly',
      'es': 'tambien despues dificil jaja jajaja imágen',
      'fr': 'parceque derniere etre',
      'de': 'bischen soetwas vorallem hmmm',
      'it': 'perchè poichè affinchè altronde',
      'pt': 'tambem hmmm facil',
      'nl': 'mischien kadootje kompleet',
      'pl': 'jezeli narazie napewno',
      'sv': 'tillslut hållt',
      'da': 'idag imorgen',
      'nb': 'norskt',
      'tr': 'herkez yanlız süpriz',
      'ro': 'sîntem cînd',
      'cs': 'narozdíl',
      'id': 'silahkan dimana berfikir',
      'hu': 'valszeg muszály szvsz',
      'ca': 'bueno carinyo',
    };
    for (final e in out.entries) {
      final bank = await load(e.key);
      for (final w in e.value.split(' ')) {
        expect(bank.valid.contains(w), isTrue, reason: '${e.key} $w');
        expect(bank.canAnswer(w), isFalse, reason: '${e.key} $w');
      }
    }
  });

  test('ordinary words, their forms and well known new ones stay', () async {
    const stay = {
      'en': 'house sawn dwarves donut gameplay podcast lockdown colour color',
      'es': 'casa podés tarot koala también pingüino hashtag',
      'fr': 'maison coeur oeuvre weekend connait',
      'de': 'haus knackig rüber streamen häuser gegangen',
      'it': 'casa soia iglù puffo perché router',
      'pt': 'casa chef vegano podcast também',
      'nl': 'huis appèl smoothie misschien',
      'pl': 'domu selfie smartfon jeżeli domami',
      'sv': 'huset mejl tweets människa',
      'da': 'huset anime sclerose',
      'nb': 'noen poeng sofaen videoen klimaet temaer',
      'tr': 'evler koala hikâye internet önsöz geldim',
      'ro': 'casa karaoke tumoră',
      'cs': 'domem rally hradech',
      'id': 'rumah sarapan pinguin lewatkan',
      'hu': 'nekem jogok könyvet boldogan országok házban',
      'ca': 'casa vosté interés',
      'ru': 'домов книгами',
      'uk': 'книгами',
    };
    for (final e in stay.entries) {
      final bank = await load(e.key);
      for (final w in e.value.split(' ')) {
        if (!bank.valid.contains(w)) continue;
        expect(bank.canAnswer(w), isTrue, reason: '${e.key} $w');
      }
    }
  });

  test('every length keeps enough answers, and the scores the same', () async {
    for (final l in await WordBank.languages()) {
      final bank = await WordBank.load(l);
      for (final n in l.lengths) {
        final w = bank.drawWeights(n, Draw.sigmoid);
        final curve = bank.curveWeights(n);
        expect(w.where((x) => x > 0).length, greaterThan(1100));
        expect(
          w.fold(0, (a, b) => a + b) / curve.fold(0, (a, b) => a + b),
          greaterThan(0.6),
          reason: '${l.code} $n',
        );
        expect(bank.law(n, Draw.sigmoid)!.values, everyElement(greaterThan(0)));
      }
    }
  });

  test('the day before, the draw was what it had been', () async {
    today(before);
    final bank = await load('en');
    expect(bank.canAnswer('untill'), isTrue);
    expect(bank.canAnswer('untill', dictionaryAnswersFrom), isFalse);
    final words = bank.answers(6);
    final weights = bank.drawWeights(6, Draw.sigmoid);
    expect(weights[words.indexOf('untill')], greaterThan(0));
  });

  // the draw of a version of the app from before (the list has one more word,
  // never drawn, so it keeps its own replay)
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
      var swapped = 0;
      for (var n = -20; n < 365; n++) {
        final day = dailyShift(dictionaryAnswersFrom, n);
        final was = bank
            .dailyOn(day)
            .answers(dailyLength)[oldPick(l.code, bank, l.code, day)];
        final now = Daily.of(bank, day)!.answer;
        final out =
            !bank.canAnswer(was, day) ||
            day.compareTo(dailySwearsOutFrom) >= 0 && isSwear(l.code, was);
        if (out) swapped++;
        expect(now == was, !out, reason: '${l.code} $day');
        expect(bank.canAnswer(now, day), isTrue, reason: '${l.code} $day');
      }
      expect(swapped, lessThan(70), reason: l.code);
    }
  });

  test('no daily and no versus of more words has one', () async {
    for (final code in ['en', 'es', 'pt']) {
      final bank = await load(code);
      bool ok(String w) => bank.canAnswer(w, dictionaryAnswersFrom);
      for (var n = 0; n < 120; n++) {
        final day = dailyShift(dictionaryAnswersFrom, n);
        for (final mode in [GameMode.quartet, GameMode.relay, GameMode.duo]) {
          expect(DailyMulti.of(bank, mode, day)!.answers.every(ok), isTrue);
        }
        if (n < 40) {
          expect(DailyBlitz.of(bank, day)!.words(30).every(ok), isTrue);
        }
      }
      final rng = Random(5);
      for (var n = 0; n < 200; n++) {
        final puzzle = VersusPuzzle.draw(bank, GameMode.quartet, rng)!;
        expect(puzzle.answers.every(ok), isTrue);
      }
    }
  });

  test('a mastermind always has a real word left', () async {
    final bank = await load('en');
    final rng = Random(9);
    for (var n = 0; n < 40; n++) {
      final day = dailyShift(dictionaryAnswersFrom, n);
      for (final how in ['random', 'largest', 'daily']) {
        var left = how == 'daily'
            ? bank.dailyOn(day).answers(5)
            : bank.guessable(5);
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
            expect(bank.canAnswer(g), isTrue, reason: '$how $day');
            break;
          }
          left = filterEligible(left, g, m);
          expect(left.any(bank.canAnswer), isTrue, reason: '$how $day');
        }
      }
    }
  });

  test('the first game and the lessons never have one', () async {
    final bank = await load('en');
    final words = bank.guessable(5);
    final engine = FirstGameEngine(words, can: bank.canAnswer);
    expect(engine.pool, hasLength(3000));
    expect(engine.pool.every(bank.canAnswer), isTrue);
    expect(engine.valid, hasLength(words.length));
    for (final mode in [GameMode.quartet, GameMode.equations]) {
      final lesson = await loadLessonBank(mode);
      expect(lesson.engine.pool, isNotEmpty);
      expect(lesson.engine.pool.every(lesson.bank.canAnswer), isTrue);
    }
  });
}
