// The packed form of a word list (assets/words/<code>.txt): what the app is
// built with, so that it does not split 100,000 lines and parse as many
// numbers when a language is opened. The .txt files stay the source, for the
// tools, the tests and the docs that read them.
//
// A .txt line is "word<TAB>weight", or "word<TAB>weight<TAB>spelling". Packed:
//
//   lexodle-words 1
//   <length><TAB><how many><TAB><weights>     one pair of lines per length,
//   <the words of that length, end to end>    in the order the lengths come up
//   =
//   <word><TAB><spelling>                     in the order of the .txt file
//
// The words of a length keep the order they have in the .txt file (the
// dailies draw by place). The weights are runs: "7" is one word of weight 7,
// "7*3" three in a row.
import 'dart:convert';

const packedWordsHeader = 'lexodle-words 1';

/// What a word list holds: the words and their weights by length (of the word,
/// in UTF-16 units), and how some words are spelled.
typedef WordLists = ({
  Map<int, List<String>> words,
  Map<int, List<int>> weights,
  Map<String, String> spellings,
});

/// Reads the .txt form: each line as the app read it before the lists were
/// packed.
WordLists parseWordList(String raw) {
  final words = <int, List<String>>{};
  final weights = <int, List<int>>{};
  final spellings = <String, String>{};
  for (final line in const LineSplitter().convert(raw)) {
    final tab = line.indexOf('\t');
    if (tab < 0) continue;
    final w = line.substring(0, tab);
    // the weight, then for some words how it is spelled
    final next = line.indexOf('\t', tab + 1);
    if (next > 0) spellings[w] = line.substring(next + 1);
    (words[w.length] ??= []).add(w);
    (weights[w.length] ??= []).add(
      int.parse(line.substring(tab + 1, next < 0 ? null : next)),
    );
  }
  return (words: words, weights: weights, spellings: spellings);
}

/// The packed form of the .txt word list [raw]. Throws when the list has
/// something the packed form cannot hold.
String packWordList(String raw) {
  final lists = parseWordList(raw);
  final b = StringBuffer(packedWordsHeader)..write('\n');
  for (final length in lists.words.keys) {
    final words = lists.words[length]!;
    final weights = lists.weights[length]!;
    if (length == 0) throw const FormatException('a word of no letters');
    for (final w in words) {
      if (w.contains('\n') || w.contains('\r')) {
        throw FormatException('a line break in the word "$w"');
      }
    }
    final runs = <String>[];
    for (var i = 0; i < weights.length;) {
      var j = i + 1;
      while (j < weights.length && weights[j] == weights[i]) {
        j++;
      }
      runs.add(j - i == 1 ? '${weights[i]}' : '${weights[i]}*${j - i}');
      i = j;
    }
    b
      ..write('$length\t${words.length}\t${runs.join(' ')}\n')
      ..write(words.join())
      ..write('\n');
  }
  b.write('=\n');
  for (final e in lists.spellings.entries) {
    if (e.key.isEmpty || e.value.contains('\n') || e.value.contains('\r')) {
      throw FormatException('the spelling of "${e.key}" cannot be packed');
    }
    b.write('${e.key}\t${e.value}\n');
  }
  return b.toString();
}
