import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/own_letters.dart';

/// [ownWordsOf] is [ownWord] made quick for a whole list: the two must say the
/// same of every word, or the day's pool would change.
void main() {
  test('the same answer as ownWord for every word of every list', () {
    var words = 0, other = 0;
    for (final code in ownLetters.keys) {
      final own = ownWordsOf(code);
      final lines = File('assets/words/$code.txt').readAsLinesSync();
      for (final line in lines) {
        final tab = line.indexOf('\t');
        if (tab < 0) continue;
        final w = line.substring(0, tab);
        final slow = ownWord(code, w);
        if (own(w) != slow) fail('$code: $w');
        words++;
        if (!slow) other++;
      }
    }
    expect(words, greaterThan(100000));
    // (some words do have a letter with no key: both answers are met)
    expect(other, greaterThan(0));
  });

  test('and for what is no word of a list', () {
    for (final code in [...ownLetters.keys, 'xx']) {
      final own = ownWordsOf(code);
      for (final w in [
        '',
        'a',
        'Crane',
        'café',
        'cafe\u0301',
        'ñu',
        'straße',
        'ещё',
        'їжак',
        'a b',
        'a-b',
        '😀',
        'a😀',
        '12',
      ]) {
        expect(own(w), ownWord(code, w), reason: '$code: $w');
      }
    }
  });
}
