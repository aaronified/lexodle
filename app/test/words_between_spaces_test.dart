import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/words.dart';

/// [wordsBetweenSpaces] reads the words that are never the answer; it must
/// make the very set the pattern made before it.
void main() {
  Set<String> byPattern(String text) => {...text.split(RegExp(r'\s+'))};

  void same(String text, String reason) {
    final a = wordsBetweenSpaces(text), b = byPattern(text);
    expect(a.length, b.length, reason: reason);
    expect(a.containsAll(b), isTrue, reason: reason);
  }

  test('the same set as the pattern, on every shape of text', () {
    for (final text in [
      '',
      ' ',
      '\n',
      'a',
      'a\n',
      '\na',
      ' a b ',
      'a  b\t\tc\r\nd',
      'untill\nbruh\n\n\nще\n',
      'a\u00a0b\u2003c\ufeffd\u3000e\u2028f',
      '\ufeffa\nb',
      'a\u200bb c', // (a zero width space is no white space)
      'a\u0085b c', // (nor is the next line mark)
    ]) {
      same(text, text.codeUnits.toString());
    }
  });

  test('every code unit is white space to both or to neither', () {
    final text = String.fromCharCodes([
      for (var c = 0; c < 0x10000; c++)
        if (c < 0xd800 || c > 0xdfff) ...[0x61, c],
    ]);
    same(text, 'all code units');
  });

  test('and on the files themselves', () {
    final files = Directory('assets/words/undrawn')
        .listSync()
        .whereType<File>();
    expect(files, isNotEmpty);
    for (final f in files) {
      same(f.readAsStringSync(), f.path);
    }
  });
}
