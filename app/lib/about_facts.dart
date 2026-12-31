/// The numbers the about page shows, kept as constants so the page reads no
/// word list to draw them. test/about_facts_test.dart counts the words and
/// scores the example again, with the app's own code.
library;

/// The words the game accepts as a guess, all languages and lengths.
const aboutWordCount = 1081546;

/// The example of the maths card: [aboutGuess] as the first guess of a classic
/// English free play game whose answer is [aboutAnswer].
const aboutGuess = 'crane';
const aboutAnswer = 'heart';

/// The five letter words that could be the answer before the guess, and after.
const aboutFitBefore = 11436;
const aboutFitAfter = 36;

const aboutSkill = 89;
const aboutLuck = 64;
const aboutRisk = 28;
const aboutBits = 7.40;

/// The bits [aboutGuess] is expected to gain, and the most any guess is.
const aboutExpectedBits = 5.60;
const aboutBestGuess = 'tares';
const aboutBestBits = 6.27;
