/// Which languages each font can draw. A font supports a language only if it
/// has every letter of the language's word list, name and interface text as a
/// glyph of its own: a letter the shaper would put together from a base and a
/// combining mark does not count. test/font_support_test.dart recomputes this
/// table from the font files, so a new language or font cannot be forgotten.
library;

import 'ids.dart';

/// The languages (by code) each font lacks a letter of. A font that is not
/// here has every letter of every language.
const fontMissing = <String, Set<String>>{
  'atkinson': {'ca', 'en', 'fr', 'pl'},
};

bool fontSupports(String font, String lang) =>
    !(fontMissing[font]?.contains(lang) ?? false);

/// The font drawn for [lang] when [chosen] is stored: [chosen] if it has the
/// letters, else the default, else Fira Sans, else JetBrains Mono.
String fontFor(String chosen, String lang) {
  for (final id in [chosen, defaultTileFont, 'fira']) {
    if (tileFonts.containsKey(id) && fontSupports(id, lang)) return id;
  }
  return 'jetbrains';
}
