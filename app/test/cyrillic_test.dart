// Russian and Ukrainian: their word lists, keyboards, ё, look-ups and order.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/guess_input.dart';
import 'package:lexodle/keyboard.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/own_letters.dart';
import 'package:lexodle/root_meaning.dart';
import 'package:lexodle/typing_keys.dart';
import 'package:lexodle/wiktionary.dart';
import 'package:lexodle/words.dart';

import 'support/fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  Future<WordBank> bank(String code) async => WordBank.load(
    (await WordBank.languages()).firstWhere((l) => l.code == code),
  );

  group('the word lists', () {
    for (final code in ['ru', 'uk']) {
      test('$code: every word is in its own alphabet, most frequent first, and '
          'no word is cut', () async {
        // (the whole list, with the swear words that are out of play)
        final b = (await bank(code)).dailyOn('2026-12-30');
        final abc = alphabetOf(code);
        for (final n in b.language.lengths) {
          expect(b.guessable(n).length, b.language.counts[n], reason: '$n');
          expect(b.guessable(n).toSet().length, b.language.counts[n]);
          for (final w in b.guessable(n)) {
            expect(w.split('').every(abc.contains), isTrue, reason: w);
          }
          final weights = b.guessWeights(n);
          for (var i = 1; i < weights.length; i++) {
            expect(weights[i], lessThanOrEqualTo(weights[i - 1]));
          }
          // the keyboard has nothing the words do not
          expect(abc.containsAll(b.letters(n)), isTrue);
        }
      });
    }

    test('swear words, names, abbreviations and the other language are '
        'out', () async {
      final ru = await bank('ru'), uk = await bank('uk');
      expect(ru.valid, containsAll(['слово', 'время', 'книга', 'подъезд']));
      expect(uk.valid, containsAll(['слово', 'їжак', 'життя', 'ґанок']));
      for (final w in ['сука', 'жопа', 'млрд', 'напр', 'иван', 'германия']) {
        expect(ru.valid, isNot(contains(w)), reason: w);
      }
      for (final w in ['сука', 'дупа', 'млрд', 'хммм', 'конечно', 'город']) {
        expect(uk.valid, isNot(contains(w)), reason: w);
      }
      // every form of a word that is out is out, and a decent word that only
      // looks like one stays
      for (final w in ['сукин', 'суками', 'шлюшек', 'мразью', 'путину']) {
        expect(ru.valid, isNot(contains(w)), reason: w);
      }
      for (final w in ['шлюха', 'сукам', 'сучі', 'жидові', 'путина']) {
        expect(uk.valid, isNot(contains(w)), reason: w);
      }
      expect(ru.valid, containsAll(['сукно', 'сучок', 'страхует', 'жидкий']));
      expect(uk.valid, containsAll(['сукало', 'сучок', 'сукня', 'дрючок']));
      expect(ru.valid, isNot(contains('життя')));
      expect(uk.valid, isNot(contains('жизнь')));
    });
  });

  group('ё is е', () {
    test('the list writes е and keeps the spelling for the look-up', () async {
      final ru = await bank('ru');
      expect(ru.valid.any((w) => w.contains('ё')), isFalse);
      expect(ru.valid, contains('ребенок'));
      expect(WordBank.spellingOf('ru', 'ребенок'), 'ребёнок');
      expect(WordBank.spellingOf('ru', 'слово'), isNull);
      expect(WordBank.spellingOf('en', 'crane'), isNull);
    });

    test('a typed ё goes in as е', () async {
      final letters = (await bank('ru')).letters(5);
      final input = GuessInput(5);
      for (final ch in 'тётка'.split('')) {
        input.type(ch, letters);
      }
      expect(input.word, 'тетка');
      expect(typedLetter('ё', {'ё'}), 'ё');
      expect(typedLetter('é', {'e'}), 'é');
    });

    testWidgets('from a real keyboard too', (tester) async {
      final typed = <String>[];
      final keys = TypingKeys(
        submit: () {},
        back: () {},
        clearRow: () {},
        move: (_) {},
        type: (ch) => typed.add(typedLetter(ch, alphabetOf('ru'))),
      );
      keys.handle(
        const KeyDownEvent(
          physicalKey: PhysicalKeyboardKey.backquote,
          logicalKey: LogicalKeyboardKey(0x451),
          character: 'Ё',
          timeStamp: Duration.zero,
        ),
      );
      expect(typed, ['е']);
    });
  });

  group('the keyboard', () {
    test('each language gets its layout, from the letters alone', () {
      final latin = keyboardLayouts.first;
      expect(layoutFor(alphabetOf('en')), latin);
      expect(layoutFor(alphabetOf('pl')), latin);
      expect(layoutFor(const {}), latin);
      expect(layoutFor(alphabetOf('ru'))[1], 'фывапролджэ');
      expect(layoutFor(alphabetOf('uk'))[1], 'фівапролджєґ');
    });

    test('a layout has every letter of its alphabet, once', () {
      for (final code in ['ru', 'uk']) {
        final keys = layoutFor(alphabetOf(code)).join().split('');
        expect(keys.toSet(), alphabetOf(code), reason: code);
        expect(keys.length, alphabetOf(code).length, reason: code);
      }
    });

    for (final code in ['ru', 'uk']) {
      testWidgets('$code: three rows that fit a 360 dp phone', (tester) async {
        await tester.binding.setSurfaceSize(const Size(360, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final typed = <String>[];
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(fontFamily: 'TileFira'),
            home: Scaffold(
              body: Align(
                alignment: Alignment.bottomCenter,
                child: LetterKeyboard(
                  letters: alphabetOf(code),
                  onLetter: typed.add,
                  onEnter: () {},
                  onBack: () {},
                  onBlank: () {},
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final rows = <double>{};
        for (final l in alphabetOf(code)) {
          final r = tester.getRect(find.text(l));
          rows.add(r.center.dy.roundToDouble());
          expect(r.left, greaterThanOrEqualTo(0), reason: l);
          expect(r.right, lessThanOrEqualTo(360), reason: l);
          final key = find.ancestor(
            of: find.text(l),
            matching: find.byType(InkWell),
          );
          expect(tester.getSize(key).width, greaterThan(24), reason: l);
          await tester.tap(find.text(l));
        }
        expect(rows, hasLength(3));
        expect(typed.toSet(), alphabetOf(code));
      });
    }
  });

  test('a guess is scored letter by letter as in any language', () {
    const c = Mark.correct, p = Mark.present, a = Mark.absent;
    expect(evaluate('їжак', 'жаїк'), [p, p, p, c]);
    expect(evaluate('молоко', 'топоры'), [a, c, a, c, a, a]);
    expect(patternCode('молоко', 'колобо'), patternCode('abcbdb', 'dbcbeb'));
  });

  test('a word goes through a shared link', () {
    for (final (code, w) in [('ru', 'подъезд'), ('uk', 'їжачок')]) {
      expect(alphabetOf(code).containsAll(w.split('')), isTrue);
      expect(RegExp(r'^\p{L}+$', unicode: true).hasMatch(w), isTrue);
      expect(Uri.decodeComponent(Uri.encodeComponent(w)), w);
    }
  });

  group('definitions', () {
    test('the page with ё is asked first, and no capitalised one', () async {
      await bank('ru');
      expect(titleCandidates('ребенок', 'ru'), ['ребёнок', 'ребенок']);
      expect(titleCandidates('слово', 'ru'), ['слово']);
      expect(titleCandidates('їжак', 'uk'), ['їжак']);
      expect(titleCandidates('haus', 'de'), ['Haus', 'haus']);
      // no Wiktionary of their own is read yet: the English one is
      expect(editionOf('ru').host, 'en.wiktionary.org');
      expect(editionOf('uk').host, 'en.wiktionary.org');
    });

    test('the word a form is a form of is read without its stress', () {
      expect(rootOfSense('genitive singular of стол (stol)', 'стола'), 'стол');
      expect(
        rootOfSense('nominative/accusative plural of кни́га (kníga)', 'книги'),
        'книга',
      );
      expect(
        rootOfSense('inflection of зеле́ний (zelényj):', 'зелена'),
        'зелений',
      );
      expect(rootOfSense('alternative spelling of ещё (ješčó)', 'еще'), isNull);
      expect(rootOfSense('book', 'книга'), isNull);
      expect(rootOfSense('plural of deke', 'dekes'), 'deke');
    });
  });

  test('a to z follows the alphabet, not the code points', () {
    List<String> sorted(List<String> l) =>
        l..sort((a, b) => alphabetical(a).compareTo(alphabetical(b)));
    expect(sorted(['їжак', 'йод', 'іній', 'зуб', 'ива']), [
      'зуб',
      'ива',
      'іній',
      'їжак',
      'йод',
    ]);
    expect(sorted(['єдність', 'жито', 'ґанок', 'гроза', 'дім', 'етап']), [
      'гроза',
      'ґанок',
      'дім',
      'етап',
      'єдність',
      'жито',
    ]);
    expect(sorted(['zoo', 'crane']), ['crane', 'zoo']);
  });
}
