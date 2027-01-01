// The word lists are packed as the app is built (tools/asset_pack, named in
// pubspec.yaml), and the app reads the packed form. For every language, the
// packed list must give the very lists the .txt file gave line by line: the
// same words in the same order within each length (the dailies draw by
// place), the same weights, the same spellings.
import 'dart:convert';
import 'dart:io';

import 'package:asset_pack/words.dart' as tool;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/word_pack.dart';

void _same(WordLists got, WordLists want, String code) {
  // the lengths in the same order too
  expect(got.words.keys.toList(), want.words.keys.toList(), reason: code);
  expect(got.weights.keys.toList(), want.weights.keys.toList(), reason: code);
  for (final length in want.words.keys) {
    expect(got.words[length], want.words[length], reason: '$code $length');
    expect(got.weights[length], want.weights[length], reason: '$code $length');
  }
  expect(
    got.spellings.entries.map((e) => '${e.key}\t${e.value}').toList(),
    want.spellings.entries.map((e) => '${e.key}\t${e.value}').toList(),
    reason: code,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final codes = [
    for (final m in jsonDecode(
      File('assets/words/languages.json').readAsStringSync(),
    ) as List)
      (m as Map)['code'] as String,
  ];

  test('there is a list for every language', () {
    expect(codes.length, greaterThanOrEqualTo(19));
  });

  for (final code in codes) {
    test('$code: the packed list is the .txt list', () async {
      final txt = File('assets/words/$code.txt').readAsStringSync();
      final want = parseWordList(txt);
      expect(want.words.values.expand((l) => l), isNotEmpty);
      final packed = tool.packWordList(txt);
      expect(isPackedWordList(packed), isTrue);
      expect(isPackedWordList(txt), isFalse);
      _same(unpackWordList(packed), want, code);
      _same(readWordList(packed), want, code);
      _same(readWordList(txt), want, code);
      // the tool reads a line as the app does
      _same(tool.parseWordList(txt), want, code);
      // as many words as the file has lines with a tab
      expect(
        want.words.values.fold<int>(0, (n, l) => n + l.length),
        const LineSplitter().convert(txt).where((l) => l.contains('\t')).length,
      );
      // and what the app is built with is the packed list
      final bundled = await rootBundle.loadString('assets/words/$code.txt');
      expect(bundled, packed, reason: '$code: the bundle is not packed');
    });
  }

  test('runs of weights, spellings and the order of the lengths', () {
    const txt =
        'abc\t5\nab\t5\nabd\t5\nabe\t7\nещe\t-2\tещё\nxy\t5\t\n\nno tab\nabf\t7\n';
    final packed = tool.packWordList(txt);
    expect(
      packed,
      'lexodle-words 1\n'
      '3\t5\t5*2 7 -2 7\nabcabdabeещeabf\n'
      '2\t2\t5*2\nabxy\n'
      '=\nещe\tещё\nxy\t\n',
    );
    final got = unpackWordList(packed);
    _same(got, parseWordList(txt), 'made up');
    expect(got.words[3], ['abc', 'abd', 'abe', 'ещe', 'abf']);
    expect(got.weights[3], [5, 5, 7, -2, 7]);
    expect(got.spellings, {'ещe': 'ещё', 'xy': ''});
    // lists that grow, as the ones read line by line did
    got.words[3]!.add('abg');
    got.weights[3]!.add(1);
  });

  test('a packed list that is cut short is not read as a shorter one', () {
    final packed = tool.packWordList('abc\t5\nabd\t6\n');
    expect(
      () => unpackWordList(packed.substring(0, packed.indexOf('abd'))),
      throwsFormatException,
    );
    expect(
      () => unpackWordList('lexodle-words 1\n3\t2\t5\nabcabd\n=\n'),
      throwsFormatException,
    );
  });
}
