// Fails on a new hard-coded string shown to the player: a literal in Text(,
// TextSpan(text: or tooltip: that has a word in it. Put it in lib/l10n/src
// instead (docs/i18n.md), or, if it is not to be translated, in [allowed].
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// What is the same in every language, by file (path under lib/).
const allowed = <String, Set<String>>{
  // the app's and a currency's own names
  'home.dart': {'lexodle'},
  'first_run/language_theme_page.dart': {'lexodle'},
  'first_run/lex_step_page.dart': {'lex'},
  'lex_widgets.dart': {r'lex · $count'},
  // a site's name
  'place_info_view.dart': {'wikipedia ↗'},
  // the theme choice, hidden (_showThemes) until there is a second theme
  'game_modes_dialog.dart': {
    'countries, cities, rivers, mountains, lakes, bays. every guess has ',
    'an info dot that tells about the word.',
    'upcoming feature: this theme cannot be played yet.',
  },
};

/// Translated apart from the rest (#282); take these out once they are.
const elsewhere = {'achievements_page.dart', 'achievement_detail.dart'};

/// The string literals of the expression starting at [at] in [s], up to its end
/// (a comma or bracket at this depth), leaving out those inside further brackets
/// (keys, arguments of `tr.` messages) and those compared with.
List<String> literals(String s, int at) {
  final found = <String>[];
  var depth = 0;
  for (var i = at; i < s.length; i++) {
    final ch = s[i];
    if (ch == '/' && s.startsWith('//', i)) {
      i = s.indexOf('\n', i);
      if (i < 0) break;
    } else if (ch == "'" || ch == '"') {
      final text = StringBuffer();
      var j = i + 1;
      var braces = 0;
      for (; j < s.length && (braces > 0 || s[j] != ch); j++) {
        if (s[j] == r'\') {
          j++;
        } else if (braces == 0 && s.startsWith(r'${', j)) {
          braces = 1;
          j++;
        } else if (braces > 0) {
          if (s[j] == '{') braces++;
          if (s[j] == '}') braces--;
        } else {
          text.write(s[j]);
        }
      }
      final before = s.substring(at, i).trimRight();
      if (depth == 0 && !before.endsWith('==') && !before.endsWith('!=')) {
        final literal = s.substring(i + 1, j);
        // what is left without the interpolations is what needs translating
        final words = text.toString().replaceAll(RegExp(r'\$\w+'), '');
        if (RegExp(r'\p{L}{2}', unicode: true).hasMatch(words)) {
          found.add(literal);
        }
      }
      i = j;
    } else if ('([{'.contains(ch)) {
      depth++;
    } else if (')]}'.contains(ch)) {
      if (depth == 0) break;
      depth--;
    } else if (ch == ',' && depth == 0) {
      break;
    }
  }
  return found;
}

final _shown = RegExp(r'(\bText\(|\bTextSpan\(\s*text:|\btooltip:)');

List<String> shownLiterals(String source) => [
  for (final m in _shown.allMatches(source)) ...literals(source, m.end),
];

void main() {
  test('the check sees what it should', () {
    expect(shownLiterals("Text('hello there')"), ['hello there']);
    expect(shownLiterals("tooltip: on ? 'show' : tr.hide,"), ['show']);
    expect(shownLiterals("const Text(\n  'a ' 'word',\n)"), ['word']);
    expect(shownLiterals(r"Text('${a ? 'yes' : 'no'} · $count')"), isEmpty);
    expect(shownLiterals("Text(tr.x('yes'), key: const Key('some'))"), isEmpty);
  });

  test('no text is shown that is not in the interface\'s language', () {
    final problems = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final path = f.path.replaceAll(r'\', '/').substring('lib/'.length);
      if (path.startsWith('l10n/') || elsewhere.contains(path)) continue;
      for (final l in shownLiterals(f.readAsStringSync())) {
        if (!(allowed[path]?.contains(l) ?? false)) {
          problems.add("$path: '$l'");
        }
      }
    }
    expect(problems, isEmpty);
  });
}
