// Reading a word list. The app is built with the packed form of
// assets/words/<code>.txt, which tools/asset_pack writes as the assets are
// bundled (see its lib/words.dart for the form): the words of one length end
// to end and the weights as runs, so that a list is not split into 100,000
// lines with a number to parse on each.
import 'dart:convert';

/// The first line of a packed word list.
const packedWordsHeader = 'lexodle-words 1';

/// What a word list holds: the words and their weights by length, each length
/// in the order of the .txt file, and how some words are spelled.
typedef WordLists = ({
  Map<int, List<String>> words,
  Map<int, List<int>> weights,
  Map<String, String> spellings,
});

/// Whether [raw] is a packed word list (and not the .txt form).
bool isPackedWordList(String raw) => raw.startsWith('$packedWordsHeader\n');

/// The lists of [raw], packed or not.
WordLists readWordList(String raw) =>
    isPackedWordList(raw) ? unpackWordList(raw) : parseWordList(raw);

/// Reads the packed form.
WordLists unpackWordList(String raw) {
  final words = <int, List<String>>{};
  final weights = <int, List<int>>{};
  final spellings = <String, String>{};
  var at = packedWordsHeader.length + 1;
  while (true) {
    final end = raw.indexOf('\n', at);
    if (end < 0) throw const FormatException('a packed word list is cut short');
    final head = raw.substring(at, end);
    at = end + 1;
    if (head == '=') break;
    final parts = head.split('\t');
    final length = int.parse(parts[0]);
    final count = int.parse(parts[1]);
    final stop = at + count * length;
    if (length < 1 || stop >= raw.length || raw.codeUnitAt(stop) != 0x0a) {
      throw FormatException('the packed words of length $length do not fit');
    }
    final list = <String>[];
    for (var i = at; i < stop; i += length) {
      list.add(raw.substring(i, i + length));
    }
    final runs = <int>[];
    for (final run in parts[2].split(' ')) {
      final star = run.indexOf('*');
      if (star < 0) {
        runs.add(int.parse(run));
        continue;
      }
      final weight = int.parse(run.substring(0, star));
      for (var n = int.parse(run.substring(star + 1)); n > 0; n--) {
        runs.add(weight);
      }
    }
    if (runs.length != count) {
      throw FormatException('the packed weights of length $length do not fit');
    }
    words[length] = list;
    weights[length] = runs;
    at = stop + 1;
  }
  while (at < raw.length) {
    var end = raw.indexOf('\n', at);
    if (end < 0) end = raw.length;
    final tab = raw.indexOf('\t', at);
    if (tab > at && tab < end) {
      spellings[raw.substring(at, tab)] = raw.substring(tab + 1, end);
    }
    at = end + 1;
  }
  return (words: words, weights: weights, spellings: spellings);
}

/// Reads the .txt form: a word, a tab and its weight on each line, and for
/// some words another tab and how the word is spelled.
WordLists parseWordList(String raw) {
  final words = <int, List<String>>{};
  final weights = <int, List<int>>{};
  final spellings = <String, String>{};
  for (final line in const LineSplitter().convert(raw)) {
    final tab = line.indexOf('\t');
    if (tab < 0) continue;
    final w = line.substring(0, tab);
    // the weight, then for some words how it is spelled (see [spellings])
    final next = line.indexOf('\t', tab + 1);
    if (next > 0) spellings[w] = line.substring(next + 1);
    (words[w.length] ??= []).add(w);
    (weights[w.length] ??= []).add(
      int.parse(line.substring(tab + 1, next < 0 ? null : next)),
    );
  }
  return (words: words, weights: weights, spellings: spellings);
}
