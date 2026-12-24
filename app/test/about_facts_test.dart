// The numbers of the about page are constants (lib/about_facts.dart); here they
// are worked out again from the word lists and with the app's own scoring.
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/about_facts.dart';
import 'package:lexodle/logic.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/words.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('the count of words is every word the game accepts', () async {
    var words = 0;
    for (final lang in await WordBank.languages()) {
      final bank = await WordBank.load(lang);
      for (final n in lang.lengths) {
        words += bank.guessable(n).length;
      }
    }
    expect(words, aboutWordCount);
  });

  test('the example guess is scored as the page says', () async {
    final english = (await WordBank.languages()).firstWhere(
      (l) => l.code == 'en',
    );
    final bank = await WordBank.load(english);
    final eligible = bank.answers(5);
    // free play draws a classic answer by the curve unless told otherwise
    final law = bank.law(5, Draw.sigmoid);
    final land = await analyseGuesses(
      eligible,
      bank.guessable(5),
      weights: law,
      answer: aboutAnswer,
    );
    final after = filterEligible(
      eligible,
      aboutGuess,
      evaluate(aboutAnswer, aboutGuess),
    );
    final m = scoreGuess(
      eligible,
      aboutGuess,
      after.length,
      weights: law,
      afterWords: after,
      triesLeft: 6,
    ).withLandscape(land);

    expect(eligible.length, aboutFitBefore);
    expect(after.length, aboutFitAfter);
    expect(m.skill.round(), aboutSkill);
    expect(m.luck.round(), aboutLuck);
    expect(m.risk!.round(), aboutRisk);
    expect(m.gain, closeTo(aboutBits, .005));
    expect(m.expectedGain, closeTo(aboutExpectedBits, .005));
    expect(land.bestGain, closeTo(aboutBestBits, .005));
    expect(land.top.first.word, aboutBestGuess);
  }, timeout: const Timeout(Duration(minutes: 3)));
}
