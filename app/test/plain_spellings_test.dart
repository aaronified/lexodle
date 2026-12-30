import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/history.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/own_letters.dart';
import 'package:lexodle/plain_spellings.dart';
import 'package:lexodle/puzzle.dart';
import 'package:lexodle/replay.dart';
import 'package:lexodle/retired_words.dart';
import 'package:lexodle/words.dart';

/// The borrowed words that get no plain spelling: it would be a name (Canada,
/// Linné, Juan), another word or none at all (länder, baäls, pølse, the old
/// Spanish spellings with ç, whose modern ones are in the list), or have nine
/// letters (mediaeval).
const leftOut = <String, Set<String>>{
  'en': {'cañada', 'mediæval', 'athenæum', 'æsthetic'},
  'es': {'dança', 'cabeça', 'cabeças', 'caçador', 'fuerça'},
  'fr': {'länder'},
  'de': {'linné', 'linnés', 'nestlés', 'napoléon'},
  'nl': {'baäls'},
  'sv': {'pølse'},
  'cs': {'jüan', 'jüanů', 'jüanu', 'jüany', 'jüanem'},
  'ca': {'länder'},
};

String _strip(String code, String w) {
  const from = 'àáâãäåāçćčèéêëēìíîïīñńòóôõöøōùúûüūýÿžśšłđạảấầậồộơư';
  const to = 'aaaaaaaccceeeeeiiiiinnooooooouuuuuyyzsslđaaaaaooou';
  return [
    for (final ch in w.split(''))
      ownLetter(code, ch) || !from.contains(ch) ? ch : to[from.indexOf(ch)],
  ].join().replaceAll('đ', 'd');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final before = dailyShift(dailyPlainFrom, -1);

  void today(String date) {
    dailyClock = () => DateTime.parse('${date}T06:00:00Z');
    WordBank.clearCache();
  }

  Future<WordBank> load(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  tearDown(() {
    dailyClock = DateTime.now;
    WordBank.clearCache();
  });

  test(
    'every borrowed word is plain, in the list plain, or left out',
    () async {
      today(before);
      for (final l in await WordBank.languages()) {
        final list = (await WordBank.load(l)).dailyOn(before);
        final plain = plainSpellings[l.code] ?? const {};
        final seen = <String>{};
        for (final w in list.valid) {
          if (ownWord(l.code, w)) continue;
          final out = leftOut[l.code]?.contains(w) ?? false;
          expect(
            plain.containsKey(w) ||
                out ||
                list.valid.contains(_strip(l.code, w)),
            isTrue,
            reason: '${l.code} $w',
          );
          expect(plain.containsKey(w) && out, isFalse, reason: '${l.code} $w');
        }
        for (final e in plain.entries) {
          final why = '${l.code} ${e.key}';
          expect(list.valid, contains(e.key), reason: why);
          expect(list.valid, isNot(contains(e.value)), reason: why);
          expect(e.value, _strip(l.code, e.key), reason: why);
          expect(ownWord(l.code, e.value), isTrue, reason: why);
          expect(e.value.length, e.key.length, reason: why);
          expect(removedWords(l.code), isNot(contains(e.value)), reason: why);
          expect(seen.add(e.value), isTrue, reason: why);
        }
      }
    },
  );

  test(
    'the pools change on the day, and only by the plain spellings',
    () async {
      for (final l in await WordBank.languages()) {
        today(before);
        final old = await WordBank.load(l);
        today(dailyPlainFrom);
        final now = await WordBank.load(l);
        final plain = plainSpellings[l.code] ?? const {};
        expect(
          now.valid.difference(old.valid),
          plain.values.toSet(),
          reason: l.code,
        );
        expect(old.valid.difference(now.valid), isEmpty, reason: l.code);
        final full = now.dailyOn(before), next = now.dailyOn(dailyPlainFrom);
        for (var n = 4; n <= 8; n++) {
          // the same places and weights, so the draw of a day does not move
          expect(next.answers(n).length, full.answers(n).length);
          expect(next.guessWeights(n), full.guessWeights(n));
          for (var i = 0; i < full.answers(n).length; i++) {
            final w = full.answers(n)[i];
            expect(next.answers(n)[i], plain[w] ?? w, reason: l.code);
          }
        }
      }
    },
  );

  test(
    'french plays shonen and shojo, german cafe; own accents stay',
    () async {
      today(dailyPlainFrom);
      final fr = await load('fr'), de = await load('de'), pl = await load('pl');
      for (final w in ['shonen', 'shojo', 'café']) {
        expect(fr.valid, contains(w));
      }
      for (final w in ['shōnen', 'shōjo']) {
        expect(fr.valid, isNot(contains(w)));
      }
      expect(de.valid, containsAll(['cafe', 'über']));
      expect(de.valid, isNot(contains('café')));
      expect(pl.valid, containsAll(['cafe', 'żółty', 'shonen']));
    },
  );

  test(
    'a day before keeps its daily, and its list, once the day has come',
    () async {
      for (final code in ['de', 'fr', 'sv', 'en']) {
        final days = [
          for (var n = 1; n < 60; n++) dailyShift(dailyPlainFrom, -n),
        ];
        List<String> drawn(WordBank b) => [
          for (final d in days) ...[
            Daily.of(b, d)!.answer,
            Daily.of(b, d, GameMode.lockdown)!.answer,
            ...DailyMulti.of(b, GameMode.quartet, d)!.answers,
          ],
        ];
        today(before);
        final old = await load(code);
        final was = drawn(old);
        today(dailyPlainFrom);
        final now = await load(code);
        expect(drawn(now), was, reason: code);
        final kept = now.on(before).valid;
        expect(kept.length, old.valid.length, reason: code);
        expect(kept.containsAll(old.valid), isTrue, reason: code);
        expect(now.on(before).guessable(5), old.guessable(5), reason: code);
        expect(now.on(dailyPlainFrom), same(now));
      }
    },
  );

  test(
    'a daily from the day can be a plain spelling, never the accented',
    () async {
      today(dailyPlainFrom);
      final de = await load('de');
      final plain = plainSpellings['de']!.values.toSet();
      var drawn = 0;
      for (var n = 0; n < 2500; n++) {
        final a = Daily.of(de, dailyShift(dailyPlainFrom, n))!.answer;
        expect(ownWord('de', a), isTrue, reason: a);
        if (plain.contains(a)) drawn++;
      }
      expect(drawn, greaterThan(0));
    },
  );

  test(
    'a page held over midnight gets the new pool, with its added words',
    () async {
      today(before);
      final held = (await load('de')).withWord('qwxyz');
      expect(held.valid, isNot(contains('cafe')));
      final next = held.on(dailyPlainFrom);
      expect(next.valid, containsAll(['cafe', 'qwxyz']));
      expect(next.added, {'qwxyz'});
      expect(next.on(before).valid, isNot(contains('cafe')));
    },
  );

  test('a link made with either spelling opens', () async {
    today(dailyPlainFrom);
    final de = await load('de');
    for (final w in ['café', 'cafe']) {
      final p = Puzzle.hashed(
        'de',
        GameMode.classic,
        length: 4,
        tries: 6,
        answers: [w],
      );
      expect(p.answersIn(de), [w]);
    }
  });

  test('a game of the history is reviewed in the pool of its day', () async {
    today(dailyPlainFrom);
    final de = await load('de');
    GameRow game(String daily) => GameRow(
      id: 1,
      lang: 'de',
      mode: GameMode.classic,
      length: 5,
      tries: 6,
      pool: 1,
      answers: const ['kraft'],
      won: true,
      at: 0,
      daily: daily,
    );
    final old = lawOfGame(de, game(before));
    expect(old.eligible, contains('crêpe'));
    expect(old.eligible, isNot(contains('crepe')));
    expect(old.law, isNot(contains('crepe')));
    final now = lawOfGame(de, game(dailyPlainFrom));
    expect(now.eligible, contains('crepe'));
    expect(now.law, contains('crepe'));
  });
}
