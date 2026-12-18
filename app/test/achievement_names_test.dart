import 'package:flutter_test/flutter_test.dart';
import 'package:lexodle/modes.dart';
import 'package:lexodle/store.dart';

/// The achievement a ladder belongs to. The learn ladders are written once
/// and made for every mode, so `learn_words_quartet` is `learn_words`.
String familyOf(Achievement a) {
  for (final m in GameMode.values) {
    final suffix = '_${m.name}';
    if (a.id.endsWith(suffix)) {
      return a.id.substring(0, a.id.length - suffix.length);
    }
  }
  return a.id;
}

void main() {
  test('every level name belongs to one achievement only', () {
    // name -> the family it is in, and each ladder's names must not repeat
    final owner = <String, String>{};
    final clashes = <String>[];
    for (final a in achievements) {
      final names = [for (final l in a.levels) l.name];
      expect(
        names.toSet().length,
        names.length,
        reason: 'a level name repeats in ${a.id}',
      );
      final family = familyOf(a);
      for (final n in names) {
        final before = owner[n];
        if (before != null && before != family) {
          clashes.add('"$n" is in $before and $family');
        }
        owner[n] = family;
      }
    }
    expect(clashes, isEmpty, reason: 'level names must be unique');
  });
}
