import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/packs.dart';
import 'package:lexodle/swear_words.dart';
import 'package:lexodle/words.dart';

/// The word packs (lib/packs.dart), with the words they ship with.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => WordPack.adultsMay = () => false);

  Future<Language> language(String code) async =>
      (await WordBank.languages()).firstWhere((l) => l.code == code);

  test('an id finds its pack, and each has a name of its own', () {
    for (final p in WordPack.all) {
      expect(WordPack.byId(p.id), same(p));
      expect(p.label, isNotEmpty);
    }
    expect({for (final p in WordPack.all) p.label}, hasLength(9));
    expect(WordPack.byId('next year'), isNull);
  });

  test('the normal words are for every language, the others for English', () {
    expect(WordPack.offered('fr'), [WordPack.normal]);
    expect(
      WordPack.offered('en'),
      containsAll([WordPack.geography, WordPack.romance]),
    );
  });

  test('normal words and places alone are the banks there were', () async {
    final en = await language('en');
    expect(
      await packBank(en, targets: {WordPack.normal}),
      same(await WordBank.load(en)),
    );
    final places = await packBank(
      en,
      guesses: {WordPack.geography},
      targets: {WordPack.geography},
    );
    expect(places.narrowed, isFalse);
  });

  test('a theme narrows the answers and not the guesses', () async {
    final en = await language('en');
    final normal = await WordBank.load(en);
    for (final p in WordPack.all.where((p) => p.theme)) {
      final bank = await packBank(en, targets: {p});
      for (final n in en.lengths) {
        final answers = bank.answers(n);
        expect(bank.guessable(n), hasLength(normal.guessable(n).length));
        expect(normal.valid.containsAll(bank.guessable(n)), isTrue);
        expect(answers.every(normal.canAnswer), isTrue, reason: '$p $n');
        expect(answers.length, lessThan(normal.answers(n).length));
        expect(bank.answerWeights(n), hasLength(answers.length));
        expect(bank.curveWeights(n), hasLength(answers.length));
        for (final d in Draw.values) {
          expect(bank.drawWeights(n, d).every((w) => w > 0), isTrue);
        }
      }
      expect(bank.adult, isFalse);
      // each can be played at three lengths or more
      final counts = await packCounts(en, {p});
      expect(counts.values.where(enoughTargets).length, greaterThan(2));
    }
  });

  test('romance has enough answers at every length', () async {
    final counts = await packCounts(await language('en'), {WordPack.romance});
    expect(counts.keys, [4, 5, 6, 7, 8]);
    expect(counts.values.every(enoughTargets), isTrue, reason: '$counts');
  });

  test('packs mix: guesses of one, answers of two', () async {
    final en = await language('en');
    final bank = await packBank(
      en,
      targets: {WordPack.food, WordPack.geography},
    );
    expect(bank.answers(5), containsAll(['bread', 'paris']));
    expect(bank.valid, containsAll(['crane', 'paris']));
    final food = await packBank(en, targets: {WordPack.food});
    expect(food.valid, isNot(contains('paris')));
  });

  test('a word put in is an answer of the bank it was put in alone', () async {
    final en = await language('en');
    final bank = await packBank(en, targets: {WordPack.food});
    final crane = bank.withWord('crane');
    expect(crane.answers(5), contains('crane'));
    expect(crane.added, isEmpty, reason: 'it is a guess already');
    expect(bank.answers(5), isNot(contains('crane')));
    expect(bank.withWord('zzzzz').added, {'zzzzz'});
    expect(crane.curveWeights(5), hasLength(crane.answers(5).length));
  });

  group('after dark', () {
    test(
      'is locked, and not there to choose, until an adult opens it',
      () async {
        final en = await language('en');
        expect(WordPack.offered('en'), isNot(contains(WordPack.afterDark)));
        for (final (g, t) in [
          ({WordPack.normal}, {WordPack.afterDark}),
          ({WordPack.normal, WordPack.afterDark}, {WordPack.normal}),
        ]) {
          await expectLater(
            packBank(en, guesses: g, targets: t),
            throwsA(isA<PackClosed>()),
          );
        }
        WordPack.adultsMay = () => true;
        expect(WordPack.offered('en'), contains(WordPack.afterDark));
        expect(WordPack.offered('de'), isNot(contains(WordPack.afterDark)));
        // and again once it is switched off, though its bank was just made
        await packBank(en, targets: {WordPack.afterDark});
        WordPack.adultsMay = () => false;
        await expectLater(
          packBank(en, targets: {WordPack.afterDark}),
          throwsA(isA<PackClosed>()),
        );
      },
    );

    test('its words are in its own bank and in no other', () async {
      WordPack.adultsMay = () => true;
      final en = await language('en');
      final bank = await packBank(en, targets: {WordPack.afterDark});
      final normal = await WordBank.load(en);
      expect(bank.adult, isTrue);
      expect(bank.valid.containsAll(normal.valid), isTrue);
      final own = bank.valid.difference(normal.valid);
      expect(own.length, greaterThan(100));
      for (final n in en.lengths) {
        expect(
          bank.answers(n).toSet().containsAll(own.where((w) => w.length == n)),
          isTrue,
        );
      }
      // (the places have a list of their own: one can be named like a word)
      for (final p in WordPack.all.where((p) => p.theme || p.langs.isEmpty)) {
        final other = await packBank(en, guesses: {p}, targets: {p});
        expect(other.adult, isFalse);
        expect(other.valid.intersection(own), isEmpty, reason: '$p');
        expect(other.valid.where((w) => isSwear('en', w)), isEmpty);
      }
    });

    test('4 letters are too few, 5 to 8 are enough', () async {
      WordPack.adultsMay = () => true;
      final counts = await packCounts(await language('en'), {
        WordPack.afterDark,
      });
      expect(
        {for (final e in counts.entries) e.key: enoughTargets(e.value)},
        {4: false, 5: true, 6: true, 7: true, 8: true},
      );
      expect(
        tooFewAnswers(counts[4]),
        'only ${counts[4]} answers at this length. a game needs at least 50.',
      );
    });

    test('is not in the assets, which every build has', () {
      final names = [
        for (final f in Directory('assets').listSync(recursive: true)) f.path,
      ];
      expect(names.where((n) => n.contains('after_dark')), isEmpty);
    });
  });

  test('what is drawn is an answer, by every rule', () async {
    final en = await language('en');
    final bank = await packBank(en, targets: {WordPack.romance});
    final rng = Random(4);
    for (final d in Draw.values) {
      final four = chooseTargets(
        bank.answers(5),
        bank.drawWeights(5, d),
        4,
        0,
        rng,
      );
      expect(bank.answers(5), containsAll(four));
    }
  });
}
