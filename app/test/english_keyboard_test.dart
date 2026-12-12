import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/words.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'the English keyboard has a to z only, and accents are typed plain',
    () async {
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
}
