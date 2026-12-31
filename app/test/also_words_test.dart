import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/words.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('latin can be guessed, and is never the answer', () async {
    final en = (await WordBank.languages()).firstWhere((l) => l.code == 'en');
    final bank = await WordBank.load(en);
    expect(bank.valid, containsAll(['latin', 'greek', 'english']));
    expect(bank.answers(5), isNot(contains('latin')));
    expect(bank.guessable(5), isNot(contains('latin')));
  });
}
