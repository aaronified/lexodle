/// Which languages each font can draw. A font supports a language only if it
/// has every letter of the language's word list, name and interface text as a
/// glyph of its own: a letter the shaper would put together from a base and a
/// combining mark does not count. test/font_support_test.dart recomputes this
/// table from the font files, so a new language or font cannot be forgotten.
library;

import '../own_letters.dart' show cyrillicLanguages;
import 'ids.dart';

/// The languages (by code) each font lacks a letter of. A font that is not
/// here has every letter of every language.
const fontMissing = <String, Set<String>>{
  'atkinson': {'ca', 'en', 'fr', 'pl', 'ru', 'uk'},
  'libron': {'ru', 'uk'},
  'merienda': {'ru', 'uk'},
};

bool fontSupports(String font, String lang) =>
    !(fontMissing[font]?.contains(lang) ?? false);

/// Whether [font] can be the app's while the words are in [lang] and the
/// interface in [ui]: it has the letters of the words, and, when the interface
/// is in Cyrillic, those of the interface too.
bool fontOffered(String font, String lang, String ui) =>
    fontSupports(font, lang) &&
    (!cyrillicLanguages.contains(ui) || fontSupports(font, ui));

/// The font drawn for words in [lang], with the interface in [ui], when
/// [chosen] is stored: [chosen] if it has the letters, else the default, else
/// Fira Sans, else JetBrains Mono.
String fontFor(String chosen, String lang, [String ui = 'en']) {
  for (final id in [chosen, defaultTileFont, 'fira']) {
    if (tileFonts.containsKey(id) && fontOffered(id, lang, ui)) return id;
  }
  return 'jetbrains';
}
