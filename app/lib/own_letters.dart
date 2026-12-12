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
};

final _plain = RegExp(r'^[a-z]$');

/// Whether the letter [ch] has a key in the language [code].
bool ownLetter(String code, String ch) =>
    _plain.hasMatch(ch) || (ownLetters[code] ?? '').contains(ch);

/// Whether every letter of [word] has a key in the language [code].
bool ownWord(String code, String word) =>
    word.split('').every((ch) => ownLetter(code, ch));
