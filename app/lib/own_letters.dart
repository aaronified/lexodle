/// The letters beyond a to z that belong to each language itself (its accents
/// and extra letters). A word with any other letter (café in German, ñ in
/// French) is a loan the keyboard has no key for, so it is no answer and no
/// guess. English has none: its few accented words are typed without them.
const ownLetters = <String, String>{
  'en': '',
  'es': 'áéíóúüñ',
  'fr': 'àâæçéèêëîïôœùûüÿ',
  'de': 'äöüß',
  'it': 'àèéìòóù',
  'pt': 'áàâãçéêíóôõú',
  'nl': 'áàéèêëíïîóôöúüû',
  'pl': 'ąćęłńóśźż',
  'sv': 'åäöé',
  'da': 'æøåé',
  'nb': 'æøåéèêóòôüàá',
  'tr': 'çğıöşüâîû',
  'ro': 'ăâîșț',
  'cs': 'áčďéěíňóřšťúůýž',
  'id': '',
  'hu': 'áéíóöőúüű',
  'ca': 'àéèíïóòúüçŀ',
  // the whole alphabet: these have no a to z (see [baseLetters]). Russian ё is
  // written е in the lists and has no key (see [typedLetter])
  'ru': 'абвгдежзийклмнопрстуфхцчшщъыьэюя',
  'uk': 'абвгґдеєжзиіїйклмнопрстуфхцчшщьюя',
};

/// The languages written in Cyrillic.
const cyrillicLanguages = {'ru', 'uk'};

/// The letters every language of the script of [code] has: a to z, or none for
/// a language whose [ownLetters] are its whole alphabet.
String baseLetters(String code) =>
    cyrillicLanguages.contains(code) ? '' : 'abcdefghijklmnopqrstuvwxyz';

/// Every letter with a key in the language [code].
Set<String> alphabetOf(String code) => {
  ...'${baseLetters(code)}${ownLetters[code] ?? ''}'.split(''),
};

/// Whether the letter [ch] has a key in the language [code].
bool ownLetter(String code, String ch) =>
    ch.length == 1 &&
    (baseLetters(code).contains(ch) || (ownLetters[code] ?? '').contains(ch));

/// Whether every letter of [word] has a key in the language [code].
bool ownWord(String code, String word) =>
    word.split('').every((ch) => ownLetter(code, ch));

/// [ownWord] for many words of one language [code]: the same answer for every
/// word, with the letters that have a key looked up once and not for each
/// letter of each word (a language's list is tens of thousands of words).
bool Function(String word) ownWordsOf(String code) {
  // (a letter is one code unit to [ownWord] too: it splits a word into them)
  final keys = '${baseLetters(code)}${ownLetters[code] ?? ''}'.codeUnits
      .toSet();
  return (word) {
    for (var i = 0; i < word.length; i++) {
      if (!keys.contains(word.codeUnitAt(i))) return false;
    }
    return true;
  };
}

/// The letter a typed [ch] stands for on a keyboard of [letters]: ё is е, as
/// the Russian lists write it, unless the keyboard has a ё.
String typedLetter(String ch, Set<String> letters) =>
    ch == 'ё' && !letters.contains(ch) ? 'е' : ch;

/// [s] with the letters whose code points are out of place moved to where the
/// Russian and Ukrainian alphabets have them (ґ after г, є and ё after е, і and
/// ї after и), for comparing two words from a to z.
String alphabetical(String s) {
  final b = StringBuffer();
  for (final ch in s.split('')) {
    b.write(switch (ch) {
      'ґ' => 'г\uffff',
      'є' || 'ё' => 'е\uffff',
      'і' => 'и\uffff',
      'ї' => 'и\uffff\uffff',
      _ => ch,
    });
  }
  return b.toString();
}
