import 'daily.dart' show dailyDate;
import 'name_words.dart';
import 'own_letters.dart';
import 'retired_abbreviations.dart';
import 'swear_words.dart';

/// The first daily that never has a retired word as its answer. Earlier dailies
/// keep the draw they had, so one played before replays against the same word.
const dailyRetireFrom = '2026-11-25';

/// English words that are another word spelt as it is said, with its final g
/// dropped (comin for coming). They stay valid guesses, but from
/// [dailyRetireFrom] no daily (classic, lockdown, blind, quartet, relay) draws
/// one as its answer: a word that would be drawn is drawn again.
const retiredEnglish = <String>{
  'agin', 'bein', 'bitchin', 'bubblin', 'bussin', 'chillin', 'comin', //
  'copin', 'dancin', 'doin', 'filin', 'fittin', 'flamin', 'formin', //
  'freakin', 'frickin', 'friggin', 'gettin', 'gittin', 'goin', 'gradin', //
  'heckin', 'hummin', 'imagin', 'jonesin', 'knockin', 'layin', 'liftin', //
  'likin', 'livin', 'lockin', 'lookin', 'makin', 'maskin', 'messin', //
  'nestin', 'nothin', 'nuthin', 'nuttin', 'pantin', 'playin', 'postin', //
  'pullin', 'punchin', 'rattlin', 'reelin', 'rockin', 'savin', 'seein', //
  'sewin', 'storin', 'takin', 'talkin', 'tellin', 'trappin', 'trippin', //
  'tyin', 'usin', 'waggin', 'youngin', //
};

/// The first daily that never has a word of [retiredEnglishLater] as its answer.
const dailyRetireFromLater = '2026-11-27';

/// English "words" that are not words: abbreviations and acronyms (intnl, accts,
/// mtdna), a web address (https), a typo (rythm), the stretched sounds of chat
/// (whyyy, grrrr, mmhmm) and a word spelt as it is said (gonna, wanna, kinda).
/// They stay valid guesses, but from [dailyRetireFromLater] no daily draws one
/// as its answer.
const retiredEnglishLater = <String>{
  'intnl', 'apprx', 'instr', 'accts', 'appts', 'empts', 'bldgs', 'tbsps', //
  'cllrs', 'srsly', 'https', 'rythm', 'mtdna', 'ssdna', 'dsdna', 'cpdna', //
  'shrna', 'snrna', 'whyyy', 'grrrr', 'grrrl', 'pssst', 'pssht', 'mmhmm', //
  'hmmph', 'hnnng', 'skrrt', 'ooooh', 'yesss', 'waaay', 'buuut', 'maaan', //
  'yaaay', 'heeey', 'baaad', 'yeees', 'yaaas', 'aaagh', 'aieee', 'biiig', //
  'gonna', 'wanna', 'gotta', 'kinda', 'sorta', 'outta', 'tryna', 'finna', //
  'dunno', 'lemme', 'gimme', 'yknow', //
};

/// The first daily that never has a word with a letter its language has no key
/// for (naïve, café in English; see [ownLetters]) as its answer. Earlier
/// dailies keep the draw they had.
const dailyRetireFromAccented = '2026-12-14';

/// Whether the pools hold only the words a language's keyboard can type: from
/// [dailyRetireFromAccented], on the calendar of the daily.
bool ownLettersOnly() => dailyDate().compareTo(dailyRetireFromAccented) >= 0;

/// The first day (on the calendar of the dailies) the pools hold no swear word,
/// slur, vulgar or sexual word (see [swearWords]): no guess, no answer, no word
/// still possible. It is the day the change ships and not the one after, at the
/// owner's word: they went with immediate effect. The days before keep the
/// pools they had, so their reviews and replays do not change. The forms found
/// later that day (crappy, schlongs) have the same dates: no release had the
/// first ones yet, and the daily of 1 January had not begun.
const swearsOutFrom = '2026-12-31';

/// The first daily that never has one of them as its answer: a word that would
/// be drawn is drawn again. The day after [swearsOutFrom], so the daily of the
/// day it ships stays the same for everyone. The order the dailies are drawn by
/// still counts them (see [WordBank.dailyOn]), so every other daily is the same
/// in a version of the app from before.
const dailySwearsOutFrom = '2027-01-01';

/// Whether [word] is a swear word that may not be the answer of the daily of
/// [date] in the language [code] (or of the `places`).
bool swearAnswer(String code, String word, String date) =>
    date.compareTo(dailySwearsOutFrom) >= 0 && isSwear(code, word);

/// The first day (on the calendar of the dailies) no answer is a word that is
/// only a name (see [isName]), in a daily or in any other game. They stay valid
/// guesses and count among the words still possible, so the scores and the
/// ready-made openings do not change. As with the swear words, a daily is
/// swapped on its own day only.
const namesOutFrom = '2027-01-01';

/// Whether [word] of the language [code] is a name that may not be the answer
/// of a game of [date].
bool nameAnswer(String code, String word, String date) =>
    date.compareTo(namesOutFrom) >= 0 && isName(code, word);

/// The first day (on the calendar of the dailies) every answer is a word of a
/// spelling dictionary of its language, or one of the well known ones kept by
/// hand (ramen, podcast), in a daily or in any other game. The rest are in
/// assets/words/undrawn, built by tools/build_undrawn.py (untill, bruh, words of
/// other languages): like the names, they stay valid guesses and count among
/// the words still possible, and a daily is swapped on its own day only.
/// 0.19.1 does not know of it, so the day has to come after a release that does.
const dictionaryAnswersFrom = '2027-01-05';

/// Whether [word] may not be the answer of the daily of [date] in the language
/// [code]: the g-dropped English words from [dailyRetireFrom]; from
/// [dailyRetireFromLater] the other English words above, from
/// [dailyRetireFromAccented] the words with an accent and, in every language,
/// the words the Wiktionary shows as nothing but an abbreviation.
bool retiredAnswer(String code, String word, String date) =>
    (date.compareTo(dailyRetireFromAccented) >= 0 && !ownWord(code, word)) ||
    (code == 'en' &&
        date.compareTo(dailyRetireFrom) >= 0 &&
        retiredEnglish.contains(word)) ||
    (date.compareTo(dailyRetireFromLater) >= 0 &&
        ((code == 'en' && retiredEnglishLater.contains(word)) ||
            (retiredAbbreviations[code]?.contains(word) ?? false)));

/// Every word of the language [code] that is no word to guess: the g-dropped
/// English ones, the other English abbreviations and respellings and, in every
/// language, the ones the Wiktionary shows as nothing but an abbreviation. They
/// are taken out of the guesses and of free play from [dailyRetireFromLater].
Set<String> removedWords(String code) => {
  if (code == 'en') ...retiredEnglish,
  if (code == 'en') ...retiredEnglishLater,
  ...?retiredAbbreviations[code],
};
