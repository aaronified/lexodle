# Letter fonts

All under the SIL Open Font License 1.1 (the LICENSE file of each is here).

- Atkinson Hyperlegible Next, Bitter, Libron, Merienda: unmodified. Libron and
  Merienda have reserved font names, so they must stay unmodified.
- Fira Sans, Nunito (no reserved names): cut with fontTools from the
  google/fonts files (ofl/firasans; ofl/nunito, its variable font set to
  weights 400 and 700). Both keep the Latin ranges U+0020-036F, U+1E00-1EFF,
  U+2000-206F, U+20A0-20CF, U+2100-22FF and U+25A0-25FF, and Cyrillic
  U+0400-052F, U+1C80-1C8F, U+2DE0-2DFF, U+A640-A69F. Fira Sans also keeps
  Greek, U+0370-03FF and U+1F00-1FFF. What is not in them falls back to
  JetBrains Mono.

A font is offered for a language only if it has every letter of it
(lib/tiles/font_support.dart).
