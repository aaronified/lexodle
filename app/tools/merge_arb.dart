// Merges the fragments lib/l10n/src/<area>_<lang>.arb into lib/l10n/app_<lang>.arb,
// the files Flutter's gen-l10n reads, and writes the tables of plain strings
// and the class that reads them (tools/l10n_tables.dart). Run from app/:
//   dart run tools/merge_arb.dart
// test/l10n_test.dart fails when the merged files or the tables are stale or
// the fragments disagree. See docs/i18n.md.
import 'dart:convert';
import 'dart:io';

import 'l10n_tables.dart';

/// The interface languages; English is the template.
const arbLangs = [
  'en', 'es', 'fr', 'de', 'it', 'pt', 'nl', 'pl', 'sv', 'da', 'nb', 'tr',
  'ro', 'cs', 'id', 'hu', 'ca', 'ru', 'uk', //
];

const sourceDir = 'lib/l10n/src';
const mergedDir = 'lib/l10n';

/// What merging the fragments in [src] gives: the text of each merged file by
/// language, and what is wrong with the fragments (empty when nothing is).
({Map<String, String> files, List<String> problems}) mergeArb(Directory src) {
  final problems = <String>[];
  final merged = {for (final l in arbLangs) l: <String, Object?>{}};
  final fragments =
      src
          .listSync()
          .whereType<File>()
          .where((f) => f.path.endsWith('.arb'))
          .toList()
        ..sort((a, b) => a.path.compareTo(b.path));
  for (final f in fragments) {
    final name = f.uri.pathSegments.last;
    final lang = name.substring(name.lastIndexOf('_') + 1, name.length - 4);
    final into = merged[lang];
    if (into == null) {
      problems.add('$name: the name must end in _<lang>.arb');
      continue;
    }
    final text = f.readAsStringSync();
    final Map<String, dynamic> entries;
    try {
      entries = jsonDecode(text) as Map<String, dynamic>;
    } catch (e) {
      problems.add('$name: not a JSON object ($e)');
      continue;
    }
    // jsonDecode keeps the last of two equal keys in one file, silently
    for (final k in _topKeys(text).toSet()) {
      if (_topKeys(text).where((other) => other == k).length > 1) {
        problems.add('$name: duplicate key $k');
      }
    }
    for (final e in entries.entries) {
      if (into.containsKey(e.key)) {
        problems.add('$name: duplicate key ${e.key}');
      }
      into[e.key] = e.value;
    }
  }
  final en = merged['en']!;
  for (final l in arbLangs.skip(1)) {
    final other = merged[l]!;
    for (final k in en.keys.where((k) => !k.startsWith('@'))) {
      final theirs = other[k];
      if (theirs is! String) {
        problems.add('$l: missing $k');
        continue;
      }
      final want = placeholders(en[k] as String);
      final got = placeholders(theirs);
      if (want.length != got.length || !want.containsAll(got)) {
        problems.add('$l: $k has placeholders $got, English has $want');
      }
    }
    for (final k in other.keys.where((k) => !en.containsKey(k))) {
      problems.add('$l: $k is not in English');
    }
  }
  return (
    files: {
      for (final l in arbLangs)
        l: '${const JsonEncoder.withIndent('  ').convert({'@@locale': l, ...merged[l]!})}\n',
    },
    problems: problems,
  );
}

/// The names of the placeholders of an ICU message, those inside plural and
/// select branches included (the words of a branch are not placeholders).
Set<String> placeholders(String message) {
  final found = <String>{};
  // for each open brace: whether it opens an argument (not a branch of one)
  final open = <bool>[];
  for (var i = 0; i < message.length; i++) {
    if (message[i] == '}' && open.isNotEmpty) open.removeLast();
    if (message[i] != '{') continue;
    // an argument starts in plain text or in a branch; a brace straight inside
    // an argument starts a branch
    final argument = open.isEmpty || !open.last;
    open.add(argument);
    if (!argument) continue;
    final name = RegExp(r'\s*(\w+)\s*[,}]').matchAsPrefix(message, i + 1);
    if (name != null) found.add(name.group(1)!);
  }
  return found;
}

/// The keys of the outermost object of [json], repeats included.
List<String> _topKeys(String json) {
  final keys = <String>[];
  var depth = 0;
  final token = RegExp(r'("(?:[^"\\]|\\.)*")(\s*:)?|[{}\[\]]');
  for (final m in token.allMatches(json)) {
    final t = m.group(0)!;
    if (t == '{' || t == '[') {
      depth++;
    } else if (t == '}' || t == ']') {
      depth--;
    } else if (depth == 1 && m.group(2) != null) {
      keys.add(jsonDecode(m.group(1)!) as String);
    }
  }
  return keys;
}

void main() {
  try {
    final r = mergeArb(Directory(sourceDir));
    if (r.problems.isNotEmpty) {
      stderr.writeln(r.problems.join('\n'));
      exitCode = 1;
      return;
    }
    final t = l10nTables(arbLangs, r.files);
    if (t.problems.isNotEmpty) {
      stderr.writeln(t.problems.join('\n'));
      exitCode = 1;
      return;
    }
    for (final e in r.files.entries) {
      File('$mergedDir/app_${e.key}.arb').writeAsStringSync(e.value);
    }
    Directory(tablesDir).createSync(recursive: true);
    for (final e in t.files.entries) {
      File(e.key).writeAsStringSync(e.value);
    }
    stdout.writeln('merged ${r.files.length} languages');
  } catch (e) {
    stderr.writeln('could not merge: $e');
    exitCode = 1;
  }
}
