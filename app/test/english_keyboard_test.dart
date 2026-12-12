import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/daily.dart';
import 'package:lexodle/words.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the English keyboard has a to z only, and accents are typed plain',
    () async {
      dailyClock = () => DateTime.utc(2026, 12, 14, 6);
      WordBank.clearCache();
      addTearDown(() {
        dailyClock = DateTime.now;
        WordBank.clearCache();
      });
      final langs = await WordBank.languages();
      final en = await WordBank.load(langs.firstWhere((l) => l.code == 'en'));
      for (final n in [4, 5, 6, 7, 8]) {
        expect(
          en.letters(n).every((c) => RegExp('^[a-z]\$').hasMatch(c)),
          isTrue,
          reason: '$n letters',
        );
      }
      // a word with a letter the keyboard has no key for is in no pool
      expect(en.valid, isNot(contains('aperçu')));
      expect(en.valid, isNot(contains('naïve')));
      expect(en.valid, contains('naive'));
      // when the plain spelling is a word, that is what is typed
      expect(en.resolve('cafe'), 'cafe');
      expect(en.resolve('crane'), 'crane');
      expect(en.resolve('zzzzz'), 'zzzzz');
      // other languages keep their own letters, and no others
      final fr = await WordBank.load(langs.firstWhere((l) => l.code == 'fr'));
      expect(fr.letters(5), contains('é'));
      expect(fr.letters(5), isNot(contains('ñ')));
      expect(fr.resolve('ecole'), 'ecole');
    },
  );
  test('before 14 dec 2026 the pools keep the loan words', () async {
    dailyClock = () => DateTime.utc(2026, 12, 13, 6);
    WordBank.clearCache();
    addTearDown(() {
      dailyClock = DateTime.now;
      WordBank.clearCache();
    });
    final langs = await WordBank.languages();
    final en = await WordBank.load(langs.firstWhere((l) => l.code == 'en'));
    expect(en.valid, contains('aperçu'));
    final de = await WordBank.load(langs.firstWhere((l) => l.code == 'de'));
    expect(de.letters(5), contains('é'));
  });
}
